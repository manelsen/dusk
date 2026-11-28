=begin pod
=head1 Dusk::Gateway::Connection

WebSocket connection to Discord Gateway. Manages the full lifecycle:
connect → Hello → Identify → Ready → dispatch loop.

=head2 Usage

use Dusk::Gateway::Connection;
use Dusk::Gateway::Intents;
use Dusk::Gateway::Dispatcher;

my $conn = Dusk::Gateway::Connection.new(
    token   => %*ENV<DISCORD_BOT_TOKEN>,
    intents => GUILDS +| GUILD_MESSAGES +| MESSAGE_CONTENT,
    shard-id    => 0,
    shard-count => 2,
);

my $dispatcher = Dusk::Gateway::Dispatcher.new(events => $conn.events);

start {
react {
    whenever $dispatcher.on-message-create -> $data {
        say "$data<author><username>: $data<content>";
    }
}
}

await $conn.connect;

=head2 Sharding

Call L<apply-gateway-bot> with the decoded body of C<GET /gateway/bot> to pick up
the recommended shard count and the C<max_concurrency> from
C<session_start_limit>. Each worker creates one C<Connection> with its own
C<shard-id>.

=end pod

use Cro::WebSocket::Client;
use JSON::Fast;
use Dusk::Gateway::Payload;
use Dusk::Gateway::Heartbeat;
use Dusk::Internal::Parser;
use Dusk::Observability;

unit class Dusk::Gateway::Connection;

#| The Bot authentication token.
has Str     $.token    is required;

#| The numeric value representing the bitwise sum of requested Intents.
has Int     $.intents  is required;

#| The default Gateway connection URL (version 10, JSON encoding).
has Str     $.gateway-url = 'wss://gateway.discord.gg/?v=10&encoding=json';

#| The shard id this connection owns. Defaults to the first shard.
has Int     $.shard-id = 0;

#| The total number of shards. Overwritten by L<apply-gateway-bot>.
has Int     $.shard-count = 1;

#| The maximum number of shards that may identify at the same time.
has Int     $.max-concurrency = 1;

#| Optional initial presence sent inside IDENTIFY.
has %.presence;

#| The current session ID. Automatically populated after the READY event.
has Str     $.session-id is rw = '';

#| The resume URL provided by Discord after the READY event.
has Str     $.resume-gateway-url is rw = '';

#| The current sequence number (s) used for heartbeat acks and session resuming.
has Int     $.sequence is rw = 0;

#| The URL used by the next connection attempt (gateway or resume URL).
has Str     $.connect-url is rw = '';

has         $!ws-connection;
has Dusk::Gateway::Heartbeat $!heartbeat;
has Supplier $!event-supplier = Supplier::Preserving.new;
has         &.mock-sender;     # For testing: replaces actual WS send
has         &.socket-factory;  # For testing: replaces actual WS connect
has Dusk::Internal::Parser $!parser = Dusk::Internal::Parser.new;
has Promise $!connect-promise;
has Bool $!resume-on-connect = False;

#| Returns the L<Supply> (reactive stream) of decoded L<Dusk::Gateway::Payload> events from the Gateway.
method events(--> Supply) { $!event-supplier.Supply }

#| Applies the decoded body of C<GET /gateway/bot>. The C<shards> field sets the
#| shard count, C<session_start_limit.max_concurrency> sets the identify budget,
#| and C<url> becomes the default gateway URL.
method apply-gateway-bot(%info) {
    my $shards = %info<shards> // %info<shard_count>;
    $!shard-count = +$shards if $shards.defined;

    my $max = %info<session_start_limit><max_concurrency> // %info<max_concurrency>;
    $!max-concurrency = +$max if $max.defined;

    $!gateway-url = ~%info<url> if %info<url>.defined && ~%info<url> ne '';

    self;
}

#| The IDENTIFY payload sent after HELLO. Carries shard metadata and the
#| optional presence configured on the connection.
method identify-payload(--> Hash) {
    my %data =
        token      => $!token,
        intents    => $!intents,
        properties => {
            os      => $*DISTRO.name,
            browser => 'Dusk',
            device  => 'Dusk',
        },
        shard => [$!shard-id, $!shard-count],
    ;

    %data<presence> = %!presence if %!presence.elems;

    %data;
}

#| The RESUME payload sent after HELLO when reconnecting. Keeps the session id
#| and the last sequence number observed.
method resume-payload(--> Hash) {
    {
        token      => $!token,
        session_id => $!session-id,
        seq        => $!sequence,
    };
}

#| The Gateway URL for a resume attempt, built from C<resume_gateway_url>.
method resume-connect-url(--> Str) {
    my $base = $!resume-gateway-url || $!gateway-url;
    return '' unless $base;
    return $base if $base.contains('?');
    $base ~ ($base.ends-with('/') ?? '?' !! '/?') ~ 'v=10&encoding=json';
}

#| Starts the asynchronous connection to the Gateway, negotiating OP_HELLO and sending IDENTIFY/RESUME.
#| This method runs in a C<start react> block that perpetuates the lifecycle.
method connect() {
    my $p = Promise.new;
    $!connect-promise = $p;
    start {
        try {
            my $url = $!connect-url || $!gateway-url;
            my $socket;
            if &!socket-factory {
                $socket = &!socket-factory($url);
            } else {
                my $client = Cro::WebSocket::Client.new;
                $socket = await $client.connect($url);
            }
            $!ws-connection = $socket;
            $p.keep(True);

            react {
                whenever $socket.messages -> $msg {
                    my $text = await $msg.body-text;
                    my $data = $!parser.parse($text);
                    note "DEBUG: Received raw payload: $text" if %*ENV<DUSK_DEBUG>;
                    my $payload = Dusk::Gateway::Payload.from-json($data);
                    note "DEBUG: Parsed payload: op={$payload.op} t={$payload.t // 'N/A'}" if %*ENV<DUSK_DEBUG>;
                    self!handle-payload($payload);
                }
            }
            CATCH {
                default {
                    # Only tear down shared state if this attempt still owns the
                    # active socket. An old attempt must not close a reconnect.
                    if $!ws-connection === $socket {
                        self!close-socket;
                        $p.break($_) unless $p.status ~~ Kept;
                        $!event-supplier.done;
                    }
                }
            }
        }
    }
    return $p;
}

#| Processes a decoded payload. Exposed so lifecycle paths can be exercised
#| without a live WebSocket.
method inject-payload($payload) {
    $payload = Dusk::Gateway::Payload.from-json($payload) if $payload ~~ Hash;
    self!handle-payload($payload);
}

method !handle-payload(Dusk::Gateway::Payload $payload) {
    $!sequence = $payload.s if $payload.s > 0;
    $!heartbeat.sequence = $!sequence if $!heartbeat && $payload.s > 0;

    given $payload.op {
        when Dusk::Gateway::Payload::OP_HELLO {
            self!start-heartbeat($payload.heartbeat-interval);
            if $!resume-on-connect {
                $!resume-on-connect = False;
                self!send-resume();
            } else {
                self!send-identify();
            }
        }
        when Dusk::Gateway::Payload::OP_HEARTBEAT_ACK {
            $!heartbeat.ack if $!heartbeat;
        }
        when Dusk::Gateway::Payload::OP_DISPATCH {
            if $payload.t eq 'READY' {
                $!session-id = $payload.d<session_id> // '';
                $!resume-gateway-url = $payload.d<resume_gateway_url> // '';
            }
            $!event-supplier.emit($payload);
        }
        when Dusk::Gateway::Payload::OP_RECONNECT {
            self!reconnect(:resume);
        }
        when Dusk::Gateway::Payload::OP_INVALID_SESSION {
            self!reconnect(:resume => ?$payload.d);
        }
    }
}

#| Stops the heartbeat, safely closes the WebSocket connection, and completes the event Supplier.
method disconnect() {
    $!heartbeat.stop if $!heartbeat;
    self!close-socket;
    $!event-supplier.done;
}

#| Requests to join (or leave) a Voice Channel by sending an OP 4 Voice State Update.
#| To leave a channel, pass a falsey value (like an empty string or Any) to $channel-id.
method join-voice-channel(Str $guild-id, Str $channel-id, Bool :$mute = False, Bool :$deaf = False) {
    my $payload = to-json({
            op => Dusk::Gateway::Payload::OP_VOICE_STATE,
            d  => {
                guild_id   => $guild-id,
                channel_id => $channel-id ?? $channel-id !! Any,
                self_mute  => !!$mute,
                self_deaf  => !!$deaf,
            }
    });
    self!ws-send($payload);
}

method !start-heartbeat(Numeric $interval) {
    $!heartbeat = Dusk::Gateway::Heartbeat.new(
        interval      => $interval,
        send-callback => -> $payload {
            self!ws-send($payload);
        },
        on-zombie     => -> { self.handle-zombie() }
    );
    $!heartbeat.sequence = $!sequence;
    $!heartbeat.start;
}

method !send-identify() {
    self!ws-send(to-json({
        op => Dusk::Gateway::Payload::OP_IDENTIFY,
        d  => self.identify-payload,
    }));
}

#| A missed heartbeat ACK means the connection is a zombie. Close it first, then
#| resume on a fresh socket.
method handle-zombie() {
    self!close-socket;
    my Bool $resume = $!session-id ne '';
    self!reconnect(:$resume);
}

method !reconnect(Bool :$resume = True) {
    gateway-reconnect(reason => 'requested', resume => $resume, shard-id => $!shard-id);
    $!heartbeat.stop if $!heartbeat;
    self!close-socket;

    unless $resume {
        # Fresh identify: the previous session cannot be resumed.
        $!session-id = '';
        $!sequence = 0;
        $!resume-gateway-url = '';
    }

    $!resume-on-connect = $resume;
    $!connect-url = $resume && $!resume-gateway-url
        ?? self.resume-connect-url
        !! $!gateway-url;
    self.connect();
}

method !send-resume() {
    self!ws-send(to-json({
        op => Dusk::Gateway::Payload::OP_RESUME,
        d  => self.resume-payload,
    }));
}

method !close-socket() {
    if $!ws-connection {
        try { $!ws-connection.close }
        $!ws-connection = Nil;
    }
}

method !ws-send(Str $payload) {
    if &!mock-sender {
        &!mock-sender($payload);
    } else {
        $!ws-connection.send($payload) if $!ws-connection;
    }
}

#| Used internally for testing: replaces direct WebSocket sending with an injected mock.
method set-mock-sender(&callback) {
    &!mock-sender = &callback;
}

#| Used internally for testing: replaces the WebSocket connect step with an
#| injected factory that receives the target URL.
method set-socket-factory(&factory) {
    &!socket-factory = &factory;
}
