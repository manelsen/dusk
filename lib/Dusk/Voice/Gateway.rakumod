use Cro::WebSocket::Client;
use JSON::Fast;
use Dusk::Error;
use Dusk::Voice::Dave;
use Dusk::Voice::Dave::Native;

unit class Dusk::Voice::Gateway;

# Gateway Opcodes (Voice)
my constant OP_IDENTIFY            = 0;
my constant OP_SELECT_PROTOCOL     = 1;
my constant OP_READY               = 2;
my constant OP_HEARTBEAT           = 3;
my constant OP_SESSION_DESCRIPTION = 4;
my constant OP_SPEAKING            = 5;
my constant OP_HEARTBEAT_ACK       = 6;
my constant OP_RESUME              = 7;
my constant OP_HELLO               = 8;
my constant OP_RESUMED             = 9;
my constant OP_MEDIA_SINK_WANTS    = 15;

#| Encryption modes this client can actually encrypt/decrypt, best first.
my constant MODE-PREFERENCE =
    <aead_xchacha20_poly1305_rtpsize xsalsa20_poly1305_suffix xsalsa20_poly1305_lite xsalsa20_poly1305>;

#| Voice Gateway endpoint URL (from VOICE_SERVER_UPDATE event).
has Str $.endpoint   is required;

#| Voice token (from VOICE_SERVER_UPDATE event).
has Str $.token      is required;

#| Session ID (from VOICE_STATE_UPDATE event).
has Str $.session-id is required;

#| Guild ID (from VOICE_SERVER_UPDATE event).
has Int $.guild-id   is required;

#| User ID of the bot.
has Int $.user-id    is required;

#| Heartbeat interval override (for testing). Set automatically from OP 8 HELLO.
has Numeric $.heartbeat-interval is rw = 0;

# Internal state — set after OP 2 READY
has Int $.ssrc       is rw = 0;
has Str $.server-ip  is rw = '';
has Int $.server-port is rw = 0;
has     @.modes;
has Blob $.secret-key is rw = Blob.new;

#| Encryption mode negotiated from the modes advertised by OP 2 READY.
#| Defaults to the modern AEAD mode; SELECT_PROTOCOL falls back to the
#| legacy xsalsa mode when READY did not advertise any modes (old servers
#| and the existing test fixtures).
has Str $.encryption-mode is rw = 'aead_xchacha20_poly1305_rtpsize';

#| Last SPEAKING flag sent (0 = not speaking, 1 = speaking).
has Int $.speaking is rw = 0;

# Internal WS connection and heartbeat timer
has $!ws-connection;
has $!heartbeat-promise;
has $!heartbeat-active = False;
has &!mock-sender;     # For testing: replaces actual WS send
has &!speaking-handler; # Maps inbound OP 5 SPEAKING to user/SSRC
has Promise $!ready = Promise.new;
has Promise $!session-ready = Promise.new;
has Dusk::Voice::Dave::Session $!dave;
has $!dave-provider;

submethod TWEAK() {
    $!dave-provider = $!heartbeat-interval > 0
        ?? Dusk::Voice::Dave::NullProvider.new
        !! (try Dusk::Voice::Dave::NativeProvider.new(user-id => ~$!user-id));
    $!dave = Dusk::Voice::Dave::Session.new(
        provider => $!dave-provider // Dusk::Voice::Dave::NullProvider.new
    );
}

method ready(--> Promise) { $!ready }
method session-ready(--> Promise) { $!session-ready }
method dave-session(--> Dusk::Voice::Dave::Session) { $!dave }
method dave-supported(--> Bool) { $!dave.supported }

#| Replace the DAVE provider, mainly for tests and alternate libdave builds.
method set-dave-provider($provider) {
    $!dave-provider = $provider;
    $!dave = Dusk::Voice::Dave::Session.new(provider => $provider);
}

#| Inject a DAVE gateway opcode without a WebSocket (for tests).
method inject-dave-op(Int $op, $payload --> Bool) {
    self!handle-dave-binary({ op => $op, payload => $payload });
    True
}

#| Set a mock sender callback (for tests). Receives JSON string each send.
method set-mock-sender(&cb) { &!mock-sender = &cb }

#| Set a handler for inbound OP 5 SPEAKING. Called as (&cb($user-id, $ssrc))
#| so the receiver can map SSRCs announced by other users.
method set-speaking-handler(&cb) { &!speaking-handler = &cb }

#| Inject a fake incoming OP payload (for tests, bypasses WebSocket).
method inject-op(Hash $payload) {
    self!handle-op($payload);
}

#| Handle close codes — raises typed exceptions for fatal codes.
method handle-close-code(Int $code) {
    given $code {
        when 4006 | 4009 {
            die Dusk::Error::VoiceSessionTimeout.new(code => $code);
        }
        default {
            die Dusk::Error::VoiceSessionTimeout.new(code => $code);
        }
    }
}

#| Connect to the Voice Gateway and complete the handshake.
#| Sends OP 0 IDENTIFY and waits for OP 2 READY and OP 4 SESSION_DESCRIPTION.
method connect(--> Promise) {
    start {
        if $!heartbeat-interval > 0 {
            # Test mode: heartbeat-interval provided externally, just send Identify
            self!send-identify();
            $!ready.keep(True) unless $!ready.status ~~ Kept;
        } else {
            # In real mode: negotiate WS and read OP 8 HELLO first
            my $client = Cro::WebSocket::Client.new;
            my $url = $!endpoint.starts-with('wss://') ?? $!endpoint !! "wss://$!endpoint/?v=4";
            $!ws-connection = await $client.connect($url);

            react {
                whenever $!ws-connection.messages -> $msg {
                    my $text = await $msg.body-text;
                    my $data = try from-json($text);
                    unless $data.defined {
                        my $blob = try await $msg.body;
                        if $blob ~~ Blob {
                            self!handle-dave-binary(decode-binary(Buf.new($blob.list)));
                        }
                        next;
                    }
                    self!handle-op($data);
                }
            }
            CATCH {
                default {
                    $!ready.break($_) unless $!ready.status ~~ Kept;
                }
            }
        }
    }
    return $!ready;
}

method !ws-send-binary(Buf $payload) {
    if &!mock-sender {
        &!mock-sender($payload);
    }
    elsif $!ws-connection {
        $!ws-connection.send($payload);
    }
}

method !handle-dave-binary(%message) {
    my $op = %message<op>;
    my $payload = %message<payload>;
    my $before = $!dave.events.elems;
    $!dave.handle-op($op, $payload);

    if $op == 24 && $!dave.epoch == 1 {
        self!ws-send-binary($!dave.send-key-package);
    }

    my @new = $!dave.events[$before ..^ $!dave.events.elems];
    if @new.grep({ $_<event> eq 'dave.commit' || $_<event> eq 'dave.welcome' }) {
        self!ws-send-binary($!dave.send-ready);
    }
    if @new.grep({ $_<event>.starts-with('dave.invalid') }) {
        self!ws-send-binary($!dave.send-invalid);
    }
}

method !handle-op(Hash $data) {
    given $data<op> {
        when OP_HELLO {
            $!heartbeat-interval = $data<d><heartbeat_interval> / 1000;
            self!send-identify();
            self.start-heartbeat();
        }
        when OP_READY {
            $!ssrc        = $data<d><ssrc>;
            $!server-ip   = $data<d><ip>;
            $!server-port = $data<d><port>;
            @!modes       = @($data<d><modes>);
            $!encryption-mode = self.negotiate-mode;
            $!ready.keep(True) unless $!ready.status ~~ Kept;
        }
        when OP_SESSION_DESCRIPTION {
            $!secret-key = Blob.new(@($data<d><secret_key>));
            $!session-ready.keep(True) unless $!session-ready.status ~~ Kept;
        }
        when OP_SPEAKING {
            # Inbound speaking notification (another user): map SSRC -> user.
            my $d = $data<d> // {};
            if &!speaking-handler.defined && $d<user_id>.defined && $d<ssrc>.defined {
                &!speaking-handler($d<user_id>.Str, $d<ssrc>.Int);
            }
        }
        when OP_HEARTBEAT_ACK {
            # acknowledged — no action needed
        }
    }
}

method !send-identify() {
    self!ws-send(to-json({
                op => OP_IDENTIFY,
                d  => {
                    server_id  => ~$!guild-id,
                    user_id    => ~$!user-id,
                    session_id => $!session-id,
                    token      => $!token,
                    |$!dave.identify-fields,
                }
    }));
}

#| Choose an encryption mode from the modes advertised by OP 2 READY.
#| Prefers aead_xchacha20_poly1305_rtpsize (mandatory since Nov 2024) and
#| falls back to the legacy XSalsa modes only when the server has nothing
#| newer. If READY carried no modes at all, keeps the legacy default that
#| SELECT_PROTOCOL uses for compatibility.
method negotiate-mode(--> Str) {
    my %offered = @!modes.map({ .Str => True });
    return 'xsalsa20_poly1305' unless %offered.elems;
    for MODE-PREFERENCE -> $mode {
        return $mode if %offered{$mode};
    }
    # Server offered only modes we cannot handle locally; report the first
    # one so the failure is explicit rather than silently downgrading.
    @!modes[0].Str;
}

#| Send OP 5 SPEAKING. Discord requires speaking=1 before the first frame
#| and speaking=0 when playback ends.
method send-speaking(Int :$speaking!, Int :$ssrc = $!ssrc, Str :$user-id) {
    my %d = speaking => $speaking, ssrc => $ssrc;
    %d<delay>   = 0         if $speaking != 0;
    %d<user_id> = $user-id  if $user-id.defined;
    $!speaking = $speaking;
    self!ws-send(to-json({ op => OP_SPEAKING, d => %d }));
}

#| Send OP 15 MEDIA_SINK_WANTS to filter which users/SSRCs are received.
method send-media-sink-wants(
    :@want, :$any, :@ssrc,
    :$max-bitrate, :$max-framerate, :$max-framesize,
    :$max-height, :$max-width,
) {
    my %d;
    %d<want>          = @want          if @want.elems;
    %d<any>           = $any           if $any.defined;
    %d<ssrc>          = @ssrc          if @ssrc.elems;
    %d<max_bitrate>   = $max-bitrate   if $max-bitrate.defined;
    %d<max_framerate> = $max-framerate if $max-framerate.defined;
    %d<max_framesize> = $max-framesize if $max-framesize.defined;
    %d<max_height>    = $max-height    if $max-height.defined;
    %d<max_width>     = $max-width     if $max-width.defined;
    self!ws-send(to-json({ op => OP_MEDIA_SINK_WANTS, d => %d }));
}

#| Send OP 1 SELECT_PROTOCOL with the discovered public IP and port.
method send-select-protocol(Str :$ip!, Int :$port!) {
    my $mode = @!modes.elems ?? $!encryption-mode !! 'xsalsa20_poly1305';
    $!encryption-mode = $mode;
    self!ws-send(to-json({
                op => OP_SELECT_PROTOCOL,
                d  => {
                    protocol => 'udp',
                    data     => {
                        address => $ip,
                        port    => $port,
                        mode    => $mode,
                    }
                }
    }));
}

#| Start the Voice Gateway heartbeat timer.
method start-heartbeat() {
    $!heartbeat-active = True;
    $!heartbeat-promise = start {
        while $!heartbeat-active {
            sleep $!heartbeat-interval;
            last unless $!heartbeat-active;
            self!send-heartbeat();
        }
    }
}

#| Stop the Voice Gateway heartbeat timer.
method stop-heartbeat() {
    $!heartbeat-active = False;
}

method !send-heartbeat() {
    self!ws-send(to-json({ op => OP_HEARTBEAT, d => now.Int }));
}

method !ws-send(Str $payload) {
    if &!mock-sender {
        &!mock-sender($payload);
    } else {
        $!ws-connection.send($payload) if $!ws-connection;
    }
}

#| Close the Voice Gateway WebSocket connection.
method disconnect() {
    self.stop-heartbeat();
    $!ws-connection.close if $!ws-connection;
    $!ws-connection = Nil;
}
