=begin pod
=head1 Dusk::Gateway::ShardManager

Runs one L<Dusk::Gateway::Connection> per shard and schedules each C<IDENTIFY>
through a limiter that respects Discord's C<max_concurrency> budget.

=head2 Usage

use Dusk::Gateway::ShardManager;

my $manager = Dusk::Gateway::ShardManager.new(
    token        => %*ENV<DISCORD_BOT_TOKEN>,
    intents      => GUILDS +| GUILD_MESSAGES,
    gateway-info => %gateway-bot,  # decoded GET /gateway/bot
);

$manager.start;
say $manager.health-for(0)<state>;

=head2 Shard scheduling

Discord groups shards into buckets by C<shard_id % max_concurrency>. Shards in
the same bucket must identify sequentially, at least five seconds apart. The
manager assigns every connect (C<IDENTIFY> or C<RESUME>) to the bucket that
owns the shard id and only releases it when the bucket is free.

C<gateway-info> is the decoded body of C<GET /gateway/bot>. It may carry
C<shards>/C<shard_count>, C<session_start_limit.max_concurrency>/C<max_concurrency>,
C<url>, and an optional C<resume_url>. The same values can be applied later with
L<apply-gateway-info>.

=head2 Testing

Inject C<connection-factory>, C<scheduler> and C<clock> to run the manager
without a socket:

my $manager = Dusk::Gateway::ShardManager.new(
    token      => 'token',
    intents    => 1,
    connection-factory => -> %config { FakeConnection.new(|%config) },
    scheduler  => -> $delay, &action { &action() },
    clock      => -> { 0 },
);

=end pod

use Dusk::Gateway::Connection;

unit class Dusk::Gateway::ShardManager;

#| The identify bucket for one shard. Buckets are independent, so shards whose
#| ids differ modulo max_concurrency may identify at the same time.
class ShardLimiter {
    has Int  $.max-concurrency = 1;
    has Real $.rate-limit = 5;
    has      &.clock;

    has %!next-allowed;

    method !now() { &!clock ?? &!clock() !! now }

    method delay-for(Int $shard-id --> Real) {
        my $max = $!max-concurrency < 1 ?? 1 !! $!max-concurrency;
        my $bucket = $shard-id % $max;
        my $now = self!now;
        my $at = %!next-allowed{$bucket} // $now;
        $at = $now if $at < $now;
        %!next-allowed{$bucket} = $at + $!rate-limit;
        +($at - $now);
    }
}

#| The bot authentication token.
has Str $.token is required;

#| The numeric value representing the bitwise sum of requested Intents.
has Int $.intents is required;

#| The decoded body of C<GET /gateway/bot>, applied during construction.
has %.gateway-info;

#| The number of shards to run.
has Int $.shard-count is rw = 1;

#| The maximum number of shards that may identify at the same time.
has Int $.max-concurrency is rw = 1;

#| The gateway URL used for new connections.
has Str $.gateway-url is rw = '';

#| The URL used by reconnect attempts. Falls back to C<gateway-url>.
has Str $.resume-url is rw = '';

#| Seconds between two identifies in the same bucket.
has Real $.identify-rate-limit = 5;

#| Builds a connection from the shard configuration hash. Defaults to
#| L<Dusk::Gateway::Connection>. Injected by tests.
has &.connection-factory;

#| Runs C<($delay, &action)>. Defaults to a delayed promise. Injected by tests.
has &.scheduler;

#| Returns the current time in seconds. Defaults to C<now>. Injected by tests.
has &.clock;

has %!connections;
has %!health;
has %!taps;
has %!generation;
has %!restarts;
has $!limiter;
has Bool $!started = False;

submethod TWEAK() {
    self.apply-gateway-info(%!gateway-info) if %!gateway-info.elems;
}

#| Applies the decoded body of C<GET /gateway/bot>. Accepts C<shards> or
#| C<shard_count>, C<session_start_limit.max_concurrency> or C<max_concurrency>,
#| C<url>, and C<resume_url>. Returns self.
method apply-gateway-info(%info) {
    my $shards = %info<shards> // %info<shard_count>;
    $!shard-count = +$shards if $shards.defined;

    my $max = %info<session_start_limit><max_concurrency> // %info<max_concurrency>;
    $!max-concurrency = +$max if $max.defined;

    $!shard-count = 1 if $!shard-count < 1;
    $!max-concurrency = 1 if $!max-concurrency < 1;

    my $url = %info<url>;
    $!gateway-url = ~$url if $url.defined && ~$url ne '';

    my $resume = %info<resume_url> // %info<resume_gateway_url>;
    $!resume-url = ~$resume if $resume.defined && ~$resume ne '';
    $!resume-url = $!gateway-url if $!resume-url eq '' && $!gateway-url ne '';

    $!limiter = Nil;

    self;
}

#| Creates every missing connection and schedules its identify. Safe to call
#| more than once; the second call is a no-op. Returns self.
method start() {
    return self if $!started;
    $!started = True;

    for ^$!shard-count -> $id {
        self!ensure-connection($id);
        self!schedule-identify($id);
    }

    self;
}

#| The connection that owns C<$shard-id>, created on demand.
method shard(Int $shard-id) {
    self!ensure-connection($shard-id);
}

#| Every connection, ordered by shard id.
method connections(--> List) {
    %!connections.keys.sort({ +$^a <=> +$^b }).map({ %!connections{$_} }).List;
}

#| Disconnects one shard and starts a fresh connection for the same shard id.
#| The other shards keep their sockets and state. Returns the new connection.
method restart(Int $shard-id) {
    %!generation{$shard-id} = (%!generation{$shard-id} // 0) + 1;

    if %!taps{$shard-id} {
        %!taps{$shard-id}.close;
        %!taps{$shard-id}:delete;
    }

    if %!connections{$shard-id}:exists {
        my $old = %!connections{$shard-id};
        %!connections{$shard-id}:delete;
        try $old.disconnect;
    }

    %!restarts{$shard-id} = (%!restarts{$shard-id} // 0) + 1;

    my $conn = self!ensure-connection($shard-id);
    %!health{$shard-id}<restarts> = %!restarts{$shard-id};
    self!schedule-identify($shard-id);

    $conn;
}

#| Disconnects every shard and cancels pending identifies. Returns self.
method stop() {
    for %!connections.keys -> $key {
        my $id = +$key;
        %!generation{$id} = (%!generation{$id} // 0) + 1;

        if %!taps{$id} {
            %!taps{$id}.close;
            %!taps{$id}:delete;
        }

        try %!connections{$id}.disconnect;
        %!health{$id}<state> = 'stopped';
    }

    $!started = False;
    self;
}

#| The health snapshot for one shard. States are C<pending>, C<scheduled>,
#| C<identifying>, C<ready> and C<stopped>.
method health-for(Int $shard-id --> Hash) {
    my %health = %!health{$shard-id} // self!initial-health($shard-id);
    %health;
}

#| The health snapshot for every shard, keyed by shard id. Shards that have
#| not started yet report C<pending>.
method health(--> Hash) {
    my %snapshot;
    my $count = $!shard-count < 1 ?? 1 !! $!shard-count;

    for ^$count -> $id {
        my %value = %!health{$id} // self!initial-health($id);
        %snapshot{$id} = %value.clone;
    }

    for %!health.kv -> $id, %value {
        %snapshot{$id} = %value.clone unless %snapshot{$id}:exists;
    }

    %snapshot;
}

method !initial-health(Int $shard-id --> Hash) {
    {
        shard-id    => $shard-id,
        shard-count => $!shard-count,
        state       => 'pending',
        session-id  => '',
        sequence    => 0,
        restarts    => %!restarts{$shard-id} // 0,
    };
}

method !ensure-connection(Int $shard-id) {
    if %!connections{$shard-id}:exists {
        my $existing = %!connections{$shard-id};
        %!taps{$shard-id} //= $existing.events.tap(
            -> $payload { self!on-payload($shard-id, $payload) }
        );
        return $existing;
    }

    my %config =
        token           => $!token,
        intents         => $!intents,
        shard-id        => $shard-id,
        shard-count     => $!shard-count,
        max-concurrency => $!max-concurrency,
        gateway-url     => $!gateway-url,
        resume-url      => $!resume-url,
    ;

    my $conn = &!connection-factory
        ?? &!connection-factory(%config)
        !! self!build-connection(%config);

    %!connections{$shard-id} = $conn;
    %!generation{$shard-id} //= 0;
    %!health{$shard-id} = self!initial-health($shard-id);
    %!taps{$shard-id} = $conn.events.tap(
        -> $payload { self!on-payload($shard-id, $payload) }
    );

    $conn;
}

method !build-connection(%config) {
    my %args =
        token           => $!token,
        intents         => $!intents,
        shard-id        => %config<shard-id>,
        shard-count     => %config<shard-count>,
        max-concurrency => %config<max-concurrency>,
    ;
    %args<gateway-url> = %config<gateway-url> if %config<gateway-url> ne '';

    my $conn = Dusk::Gateway::Connection.new(|%args);
    $conn.resume-gateway-url = %config<resume-url> if %config<resume-url> ne '';
    $conn;
}

method !schedule-identify(Int $shard-id) {
    my $conn = %!connections{$shard-id};
    return without $conn;

    my $generation = %!generation{$shard-id} // 0;
    my $delay = self!limiter.delay-for($shard-id);

    %!health{$shard-id}<state> = 'scheduled';
    %!health{$shard-id}<identify-delay> = $delay;

    my &action = sub {
        # A restart or stop invalidates the pending action of the old connection.
        return unless (%!generation{$shard-id} // 0) == $generation;
        return unless %!connections{$shard-id}:exists;
        return unless %!connections{$shard-id} === $conn;

        %!health{$shard-id}<state> = 'identifying';
        try $conn.connect;
    };

    if &!scheduler {
        &!scheduler($delay, &action);
    } else {
        self!default-scheduler($delay, &action);
    }
}

method !default-scheduler(Real $delay, &action) {
    Promise.in($delay).then({ try &action(); Nil });
}

method !limiter() {
    $!limiter //= do {
        my %args =
            max-concurrency => $!max-concurrency,
            rate-limit      => $!identify-rate-limit,
        ;
        %args<clock> = &!clock if &!clock;
        ShardLimiter.new(|%args);
    };
}

method !on-payload(Int $shard-id, $payload) {
    my %health = %!health{$shard-id} // self!initial-health($shard-id);

    my $sequence = $payload ~~ Hash
        ?? ($payload<s> // 0)
        !! ($payload.s // 0);
    %health<sequence> = +$sequence if +$sequence > 0;

    my $type = $payload ~~ Hash ??
        ($payload<t> // '') !!
        ($payload.t // '');

    if $type eq 'READY' || $type eq 'RESUMED' {
        my %data = $payload ~~ Hash
            ?? ($payload<d> // %())
            !! ($payload.d // %());

        %health<state> = 'ready';
        %health<session-id> = ~(%data<session_id> // '')
            if $type eq 'READY';
        %health<resume-url> = ~(%data<resume_gateway_url> // '')
            if $type eq 'READY' && (%data<resume_gateway_url> // '').defined;
    }

    %!health{$shard-id} = %health;
}
