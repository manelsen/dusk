=begin pod

=head1 Dusk::Observability

Structured, redacted events for the parts of a bot that are hard to see from
the terminal: HTTP request boundaries, rate-limit waits, gateway reconnects
and voice state changes.

=head2 Usage

    use Dusk::Observability;

    my $sink = Dusk::Observability::MemorySink.new;
    Dusk::Observability::set-sink($sink);

    Dusk::Observability::request-start(method => 'GET', path => '/users/@me');
    Dusk::Observability::request-finish(
        method      => 'GET',
        path        => '/users/@me',
        status      => 200,
        duration-ms => 12,
    );

A sink only needs an C<emit(%event)> method. Events are plain hashes shaped
as C«{ event => Str, timestamp => Str, fields => Hash }» so they can be
serialized with any JSON encoder.

=head2 Redaction

Every field is sanitized before it reaches a sink. Keys named C<token>,
C<authorization>, C<body> (and similar credential names) are dropped,
authorization and API-key headers are dropped from nested header hashes,
webhook tokens are removed from paths, query strings are discarded, and
token-shaped values are replaced with C<[redacted]>. A sink therefore never
receives a bot token, an authorization header, or a raw request body.

=end pod

use v6.d;

unit module Dusk::Observability;

#| Keys whose values must never be emitted. Matching is case-insensitive.
my %SENSITIVE-KEY =
    <token authorization auth body payload payload-json payload_json raw-body
     raw_body request-body request_body secret password passwd cookie set-cookie
     api-key api_key apikey x-api-key content>.map({ .lc => True });

#| Anything shaped like a Discord bot token, or a scheme-prefixed credential.
my $TOKEN-SHAPE = rx/
    <[A..Za..z0..9_-]> ** 20..* \. <[A..Za..z0..9_-]> ** 4..* \. <[A..Za..z0..9_-]> ** 20..*
/;
my $CREDENTIAL-SCHEME = rx/:i << [ bot | bearer ] \s+ \S+ >>/;

sub sensitive-key(Str $key --> Bool) {
    my $name = $key.trim.lc;
    %SENSITIVE-KEY{$name}:exists
        || $name.ends-with('-token')
        || $name.ends-with('_token')
        || $name.contains('authorization');
}

sub redact-text(Str $text --> Str) {
    my $redacted = $text.subst($CREDENTIAL-SCHEME, '[redacted]', :g);
    $redacted.subst($TOKEN-SHAPE, '[redacted]', :g);
}

#| Strip the query string, which may carry a webhook or OAuth token, and
#| redact the two path segments after C</webhooks/>.
sub sanitize-path(Str $path --> Str) {
    my $clean = $path.split('?', 2)[0];
    my @parts = $clean.split('/');

    for @parts.kv -> $index, $part {
        if $part eq 'webhooks' && @parts[$index + 2].defined {
            @parts[$index + 1] = '[id]';
            @parts[$index + 2] = '[redacted]';
        }
    }

    @parts.join('/');
}

sub sanitize-value($value) {
    given $value {
        when Associative { sanitize-hash($value) }
        when Positional  { $value.map({ sanitize-value($_) }).List }
        when Str         { redact-text($_) }
        when Blob        { '[redacted]' }
        when Buf         { '[redacted]' }
        default          { $value }
    }
}

sub sanitize-hash($hash --> Hash) {
    my %clean;
    for $hash.kv -> $key, $value {
        next unless $value.defined;
        next if sensitive-key($key.Str);
        %clean{$key.Str} = sanitize-value($value);
    }
    %clean;
}

#| A destination for structured events.
role Sink {
    method emit(%event) { ... }
}

#| Accepts events and discards them. This is the default when no sink is set.
class NullSink does Sink {
    method emit(%event) { }
}

#| Keeps events in memory for tests, local debugging and custom forwarders.
class MemorySink does Sink {
    has @!events;
    has Lock $!lock = Lock.new;

    method emit(%event) {
        $!lock.protect: { @!events.push(%event) }
    }

    method events(--> List) {
        $!lock.protect: { @!events.List }
    }

    method clear() {
        $!lock.protect: { @!events = () }
    }
}

my Sink $configured-sink = NullSink.new;
my Lock $sink-lock = Lock.new;

#| Replace the process-wide sink. Returns the new sink.
our sub set-sink(Sink $sink!) is export {
    $sink-lock.protect: { $configured-sink = $sink }
}

#| The sink currently receiving events.
our sub current-sink(--> Sink) is export {
    $sink-lock.protect: { $configured-sink }
}

#| Emit an already-named event with sanitized fields.
our sub emit-event(Str:D $name, *%fields --> Hash) is export {
    my %event =
        event     => $name,
        timestamp => DateTime.now.utc.Str,
        fields    => sanitize-hash(%fields);

    my $sink = current-sink;
    $sink.emit(%event);
    %event;
}

our sub request-start(
    Str:D :$method!,
    Str:D :$path!,
    Str   :$request-id,
    *%extra,
    --> Hash
) is export {
    my %fields = method => $method, path => sanitize-path($path);
    %fields<request_id> = $request-id if $request-id.defined;
    emit-event('request.start', |%extra, |%fields);
}

our sub request-finish(
    Str:D   :$method!,
    Str:D   :$path!,
    Int:D   :$status!,
    Numeric :$duration-ms!,
    Str     :$request-id,
    Bool    :$rate-limited,
    *%extra,
    --> Hash
) is export {
    my %fields =
        method      => $method,
        path        => sanitize-path($path),
        status      => $status,
        duration_ms => $duration-ms;
    %fields<request_id> = $request-id if $request-id.defined;
    %fields<rate_limited> = $rate-limited if $rate-limited.defined;
    emit-event('request.finish', |%extra, |%fields);
}

our sub rate-limit-wait(
    Str:D   :$bucket!,
    Numeric :$wait-ms!,
    Str     :$request-id,
    Bool    :$global,
    *%extra,
    --> Hash
) is export {
    my %fields = bucket => $bucket, wait_ms => $wait-ms;
    %fields<request_id> = $request-id if $request-id.defined;
    %fields<global> = $global if $global.defined;
    emit-event('rate_limit.wait', |%extra, |%fields);
}

our sub gateway-reconnect(
    Str:D :$reason!,
    Bool  :$resume,
    Int   :$attempt,
    Int   :$shard-id,
    *%extra,
    --> Hash
) is export {
    my %fields = reason => $reason;
    %fields<resume> = $resume if $resume.defined;
    %fields<attempt> = $attempt if $attempt.defined;
    %fields<shard_id> = $shard-id if $shard-id.defined;
    emit-event('gateway.reconnect', |%extra, |%fields);
}

our sub voice-state-change(
    Str:D :$from!,
    Str:D :$to!,
    Str   :$guild-id,
    Str   :$channel-id,
    Str   :$user-id,
    *%extra,
    --> Hash
) is export {
    my %fields = from => $from, to => $to;
    %fields<guild_id> = $guild-id if $guild-id.defined;
    %fields<channel_id> = $channel-id if $channel-id.defined;
    %fields<user_id> = $user-id if $user-id.defined;
    emit-event('voice.state_change', |%extra, |%fields);
}
