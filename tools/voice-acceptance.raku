#!/usr/bin/env raku
use v6.d;
use JSON::Fast;
use Dusk::Client;
use Dusk::Gateway::Intents;
use Dusk::Rest::Route;
use Dusk::Voice::Client;

# E7 — live DAVE acceptance harness.
#
# This script only runs when the operator explicitly supplies a test voice
# channel and token. It never reads .env and never falls back to
# DISCORD_BOT_TOKEN.
#
# Progress goes to stderr. The final JSON report goes to stdout.

my $CHANNEL = (%*ENV<DUSK_TEST_VOICE_CHANNEL> // '').trim;
my $TOKEN   = (%*ENV<DUSK_TEST_VOICE_TOKEN>   // '').trim;

my @missing;
@missing.push('DUSK_TEST_VOICE_CHANNEL') unless $CHANNEL.chars;
@missing.push('DUSK_TEST_VOICE_TOKEN')   unless $TOKEN.chars;

if @missing.elems {
    note 'voice-acceptance: refusing to run.';
    note 'Missing explicit environment variable(s): ' ~ @missing.join(', ');
    note 'This harness never reads .env and never falls back to DISCORD_BOT_TOKEN.';
    note 'Export DUSK_TEST_VOICE_CHANNEL and DUSK_TEST_VOICE_TOKEN in this shell.';
    exit 2;
}

my $SECONDS = 30;
my $TIMEOUT = 20;

sub env-positive-int(Str $name, Int $default --> Int) {
    my $raw = %*ENV{$name};
    return $default unless $raw.defined && $raw.trim.chars;
    my $value = try $raw.trim.Int;
    return $default unless $value.defined && $value > 0;
    $value;
}

$SECONDS = env-positive-int('DUSK_TEST_VOICE_SECONDS', 30);
$TIMEOUT = env-positive-int('DUSK_TEST_VOICE_TIMEOUT', 20);
my $AUDIO = (%*ENV<DUSK_TEST_VOICE_AUDIO> // '').trim;

my %report =
    ok               => False,
    channel-id       => $CHANNEL,
    started-at       => DateTime.now.utc.Str,
    duration-seconds => $SECONDS,
    errors           => [],
;
my @errors := %report<errors>;

sub redact(Str $text --> Str) {
    my $out = $text;
    $out = $out.subst($TOKEN, '[redacted]', :g);
    $out;
}

sub add-error(Str $message) {
    @errors.push($message);
    note 'FAIL ' ~ redact($message);
}

sub await-timeout(Promise $promise, Numeric $seconds, Str $what) {
    await Promise.anyof($promise, Promise.in($seconds));
    unless $promise.status ~~ Kept {
        die "timed out after {$seconds}s waiting for $what";
    }
    await $promise;
}

sub internal-attribute($object, Str $name) {
    my $attribute = $object.^attributes.first({ .name eq $name });
    return Nil unless $attribute;
    $attribute.get_value($object);
}

sub dave-snapshot($dave --> Hash) {
    my @events = @($dave.events);
    my @execute-events = @events.grep({ ($_<event> // '') eq 'dave.execute' });
    my @versions = @execute-events.map({ ($_<version> // 0).Int });
    my @invalid-events = @events
        .grep({ ($_<event> // '').starts-with('dave.invalid') })
        .map({ ($_<event> // '').Str });

    # An initial execute-transition at version 0 is normal before the MLS
    # group upgrades. A downgrade is a transition back below a version that
    # was already reached.
    my Bool $downgraded = False;
    my Int $seen-version = 0;
    for @versions -> $version {
        $downgraded = True if $seen-version > 0 && $version < $seen-version;
        $seen-version = $version if $version > $seen-version;
    }

    %(
        supported        => ?$dave.supported,
        active           => ?$dave.active,
        protocol-version => $dave.protocol-version,
        epoch            => $dave.epoch,
        execute-versions => @versions,
        invalid-events   => @invalid-events,
        downgraded       => $downgraded,
        events           => @events.map({ ($_<event> // '').Str }),
    );
}

my $client;
my $voice;
my $guild-id = '';
my $bot-id   = '';
my %peer = joined => False, left => False, user-ids => [];
my @other-frames;
my $frames-lock = Lock.new;
my $peer-lock   = Lock.new;
my @taps;
my $saw-speaking    = False;
my $stopped-speaking = False;
my $dave-was-active = False;

sub cleanup() {
    if $voice.defined {
        try { $voice.stop; }
        try { $voice.disconnect; }
    }
    if $client.defined {
        if $guild-id.chars {
            try { $client.gateway.join-voice-channel($guild-id, ''); }
        }
        try { $client.shutdown; }
    }
    .close for @taps;
    @taps = ();
}

try {
    note 'gateway connecting';
    $client = Dusk::Client.new(
        token   => $TOKEN,
        intents => DEFAULT_INTENTS +| GUILD_VOICE_STATES,
    );
    my $connect = $client.connect;
    await-timeout($connect, $TIMEOUT, 'gateway WebSocket');
    await-timeout($client.await-ready, $TIMEOUT, 'gateway READY');
    note 'gateway READY';

    my $me = await $client.rest.bot-user();
    $bot-id = $me.id.Str;

    my $channel-data = await $client.rest.request(
        Dusk::Rest::Route.new(method => 'GET', path => "/channels/$CHANNEL")
    );
    $guild-id = ($channel-data<guild_id> // '').Str;
    die "channel $CHANNEL is not a guild channel" unless $guild-id.chars;
    my $type = ($channel-data<type> // 0).Int;
    die "channel $CHANNEL has type $type, expected 2 (guild voice)"
        unless $type == 2;

    note "test guild $guild-id, bot $bot-id";

    my $voice-state-promise = Promise.new;
    my $server-promise      = Promise.new;

    @taps.push: $client.dispatcher.on-voice-state-update.tap: -> $event {
        my $state = $event.voice-state;
        if $state.user-id eq $bot-id {
            if $state.session-id.chars
            && $state.guild-id eq $guild-id
            && $state.channel-id eq $CHANNEL
            && $voice-state-promise.status ~~ Planned {
                $voice-state-promise.keep($state);
            }
        }
        elsif $state.guild-id eq $guild-id {
            if $state.channel-id eq $CHANNEL {
                $peer-lock.protect: {
                    %peer<joined> = True;
                    unless %peer<user-ids>.first({ $_ eq $state.user-id }) {
                        %peer<user-ids>.push($state.user-id);
                    }
                }
                note "peer joined: {$state.user-id}";
            }
            else {
                my $known = $peer-lock.protect: {
                    ?%peer<user-ids>.first({ $_ eq $state.user-id })
                };
                if $known {
                    $peer-lock.protect: { %peer<left> = True };
                    note "peer left: {$state.user-id}";
                }
            }
        }
    };

    @taps.push: $client.dispatcher.on-voice-server-update.tap: -> $event {
        if ($event.guild-id // '') eq $guild-id
        && $server-promise.status ~~ Planned {
            $server-promise.keep($event);
        }
    };

    $client.gateway.join-voice-channel($guild-id, $CHANNEL);
    note 'waiting for voice state + server update';

    await Promise.anyof(
        Promise.allof($voice-state-promise, $server-promise),
        Promise.in($TIMEOUT),
    );
    unless $voice-state-promise.status ~~ Kept && $server-promise.status ~~ Kept {
        die "timed out after {$TIMEOUT}s waiting for voice state + server update";
    }

    my $state  = await $voice-state-promise;
    my $server = await $server-promise;
    note 'voice state + server update';

    $voice = Dusk::Voice::Client.new(
        guild-id   => $guild-id,
        channel-id => $CHANNEL,
        user-id    => $bot-id.Int,
        session-id => $state.session-id,
        token      => $server.token,
        endpoint   => $server.endpoint,
    );

    note 'voice connecting';
    await-timeout(
        $voice.connect,
        $TIMEOUT + 10,
        'voice gateway, UDP discovery, and session description',
    );
    die 'voice client is not connected' unless $voice.is-connected;
    note 'voice connected';

    my $gateway = internal-attribute($voice, '$!gw');
    die 'voice gateway is not available' unless $gateway.defined;
    # Dusk::Voice::Client keeps its gateway private. The harness only reads
    # the SPEAKING flag from it, so the voice modules stay untouched.

    my $dave = $voice.dave-session;
    die 'no DAVE session is attached to the voice client' unless $dave.defined;
    unless $dave.supported {
        die 'DAVE is not supported: libdave was not loaded (set DUSK_DAVE_LIB)';
    }

    note 'waiting for DAVE active';
    my $dave-deadline = now + $TIMEOUT;
    while now < $dave-deadline {
        $dave-was-active = True if $dave.active;
        last if $dave.active;
        sleep 0.1;
    }
    if $dave.active {
        note "DAVE active (version {$dave.protocol-version})";
    }
    else {
        add-error("DAVE did not become active within {$TIMEOUT}s");
    }

    my $receiver = $voice.receiver;
    die 'voice receiver is not available' unless $receiver.defined;
    $receiver.set-sink(-> %frame {
        my $user-id = (%frame<user-id> // '').Str;
        if $user-id.chars && $user-id ne $bot-id {
            $frames-lock.protect: {
                @other-frames.push(%(
                    user-id     => $user-id,
                    ssrc        => %frame<ssrc>,
                    bytes       => (%frame<opus> // Buf.new).elems,
                    decoded     => ?%frame<decoded>,
                    dave-active => ?$dave.active,
                ));
            }
        }
    });

    my $play;
    if $AUDIO.chars {
        die "audio file not found: $AUDIO" unless $AUDIO.IO.e;
        note "playing $AUDIO";
        $play = $voice.play($AUDIO);
    }
    else {
        note "playing Opus silence for {$SECONDS}s";
        $voice.set-frame-source(-> {
            supply {
                my $end = now + $SECONDS;
                while now < $end {
                    emit Buf.new(0xF8, 0xFF, 0xFE);
                    sleep 0.020;
                }
            }
        });
        $play = $voice.play();
    }

    note 'waiting for peer audio';
    my $watch-until = now + $SECONDS + 2;
    while now < $watch-until {
        $saw-speaking = True if $gateway.speaking == 1;
        $dave-was-active = True if $dave.active;
        my $frame-count = $frames-lock.protect({ @other-frames.elems });
        last if $saw-speaking && $frame-count && $dave.active;
        last if $play.status ~~ Kept && $saw-speaking && $frame-count;
        sleep 0.05;
    }

    note 'stopping playback';
    $voice.stop;
    await Promise.anyof($play, Promise.in($TIMEOUT));
    sleep 0.2;
    $stopped-speaking = $gateway.speaking == 0;
    $saw-speaking = True if $gateway.speaking == 1;

    $dave-was-active = True if $dave.active;
    my %dave = dave-snapshot($dave);
    my $downgraded = %dave<downgraded> || ($dave-was-active && !$dave.active);

    my @frames = $frames-lock.protect({ @other-frames.list });
    my %peer-snapshot = $peer-lock.protect({ %peer.clone });
    my @dave-frames = @frames.grep({ $_<dave-active> });
    my $chosen = @dave-frames.elems ?? @dave-frames[0] !! @frames[0];
    my %frame = @frames.elems
        ?? %(
            from-other-client => True,
            user-id           => $chosen<user-id>,
            ssrc              => $chosen<ssrc>,
            bytes             => $chosen<bytes>,
            decoded           => $chosen<decoded>,
            dave-active       => $chosen<dave-active>,
            dave-frames       => @dave-frames.elems,
            count             => @frames.elems,
        )
        !! %(from-other-client => False, count => 0);

    %report<guild-id>               = $guild-id;
    %report<bot-user-id>            = $bot-id;
    %report<dave-supported>         = %dave<supported>;
    %report<dave-active>            = %dave<active>;
    %report<dave-protocol-version>  = %dave<protocol-version>;
    %report<dave-epoch>             = %dave<epoch>;
    %report<dave-execute-versions>  = %dave<execute-versions>;
    %report<dave-invalid-events>    = %dave<invalid-events>;
    %report<dave-downgraded>        = $downgraded;
    %report<speaking-sent>          = $saw-speaking;
    %report<speaking-stopped>       = $stopped-speaking;
    %report<decoded-frame>          = %frame;
    %report<peer>                   = %peer-snapshot;
    %report<frames-from-other-clients> = @frames.elems;

    add-error('DAVE is not active at the end of the media window')
        unless %dave<active>;
    add-error('DAVE protocol version is below 1')
        if %dave<active> && %dave<protocol-version> < 1;
    add-error('DAVE protocol downgraded during the call') if $downgraded;
    add-error('DAVE reported invalid MLS event(s): ' ~ %dave<invalid-events>.join(', '))
        if %dave<invalid-events>.elems;
    add-error('OP 5 SPEAKING=1 was not observed') unless $saw-speaking;
    add-error('OP 5 SPEAKING=0 was not observed') unless $stopped-speaking;
    add-error('no decoded frame from the other client') unless %frame<from-other-client>;
    add-error('the other-client frame was not decrypted inside an active DAVE session')
        if %frame<from-other-client> && !%frame<dave-active>;

    cleanup();
    note 'left the voice channel';
}
CATCH {
    default {
        cleanup();
        my $message = redact(.message);
        add-error($message);
        note 'voice-acceptance failed: ' ~ $message;
    }
}

%report<finished-at> = DateTime.now.utc.Str;
%report<errors> = @errors;
%report<ok> = @errors.elems == 0;

say to-json(%report, :pretty);
exit(%report<ok> ?? 0 !! 1);
