use v6.d;
use Test;
use Dusk::Gateway::ShardManager;
use Dusk::Gateway::Connection;

plan 6;

# A minimal stand-in for Dusk::Gateway::Connection. The manager only needs
# connect, disconnect and events, so the fake keeps the test free of sockets.
class FakeConnection {
    has Int  $.shard-id = 0;
    has Int  $.shard-count = 1;
    has Int  $.max-concurrency = 1;
    has Str  $.gateway-url = '';
    has Str  $.resume-url = '';
    has Str  $.token = '';
    has Int  $.intents = 0;
    has Int  $.connect-count is rw = 0;
    has Bool $.disconnected is rw = False;

    has Supplier $!event-supplier = Supplier::Preserving.new;

    method events(--> Supply) { $!event-supplier.Supply }
    method connect() { $!connect-count++; self }
    method disconnect() {
        $!disconnected = True;
        $!event-supplier.done;
    }
    method emit(%payload) { $!event-supplier.emit(%payload) }
}

sub fake-factory(@created) {
    -> %config {
        my $conn = FakeConnection.new(|%config);
        @created.push($conn);
        $conn;
    }
}

subtest 'Gateway info drives shard count, max_concurrency and resume URL' => {
    my @created;
    my @delays;
    my $manager = Dusk::Gateway::ShardManager.new(
        token      => 'test-token',
        intents    => 1,
        gateway-info => {
            url                 => 'wss://gateway.example',
            shards              => 4,
            resume_url          => 'wss://resume.example',
            session_start_limit => {
                max_concurrency => 2,
            },
        },
        connection-factory => fake-factory(@created),
        identify-rate-limit => 5,
        clock      => -> { 0 },
        scheduler  => -> $delay, &action { @delays.push(+$delay); &action() },
    );

    is $manager.shard-count, 4, 'shard count comes from the injected gateway info';
    is $manager.max-concurrency, 2, 'max_concurrency comes from session_start_limit';
    is $manager.gateway-url, 'wss://gateway.example', 'gateway URL comes from the injected info';
    is $manager.resume-url, 'wss://resume.example', 'resume URL comes from the injected info';

    $manager.start;

    is @created.elems, 4, 'one connection is created per shard';
    is-deeply @created.map(*.shard-id).List, (0, 1, 2, 3), 'shard ids are 0..count-1';
    is-deeply @delays.List, (0, 0, 5, 5), 'identifies are spaced per shard bucket';
    is @delays.grep(* == 0).elems, 2, 'only max_concurrency shards identify at once';
    ok all(@created.map({ .connect-count == 1 })), 'every shard connected exactly once';
    ok all(@created.map({
        .shard-count == 4
            && .max-concurrency == 2
            && .gateway-url eq 'wss://gateway.example'
            && .resume-url eq 'wss://resume.example'
    })), 'each connection receives the shared shard configuration';

    $manager.stop;
};

subtest 'Restarting one shard leaves the others running' => {
    my @created;
    my $manager = Dusk::Gateway::ShardManager.new(
        token      => 'test-token',
        intents    => 1,
        shard-count => 3,
        max-concurrency => 1,
        connection-factory => fake-factory(@created),
        identify-rate-limit => 0,
        clock      => -> { 0 },
        scheduler  => -> $delay, &action { &action() },
    );

    $manager.start;
    my $c0 = $manager.shard(0);
    my $c1 = $manager.shard(1);
    my $c2 = $manager.shard(2);

    my $fresh = $manager.restart(1);

    ok $c1.disconnected, 'the restarted shard is disconnected';
    nok $c0.disconnected, 'shard 0 keeps running';
    nok $c2.disconnected, 'shard 2 keeps running';
    ok $manager.shard(0) === $c0, 'shard 0 connection is untouched';
    ok $manager.shard(2) === $c2, 'shard 2 connection is untouched';
    ok $manager.shard(1) === $fresh, 'the restarted shard has a new connection';
    isnt $fresh, $c1, 'the restarted shard is a different object';
    is $fresh.connect-count, 1, 'the restarted shard connects once';
    is $fresh.shard-id, 1, 'the restarted connection keeps its shard id';
    is $manager.health-for(1)<restarts>, 1, 'the restart is recorded in health';

    $manager.stop;
};

subtest 'Health is reported per shard' => {
    my @created;
    my $manager = Dusk::Gateway::ShardManager.new(
        token      => 'test-token',
        intents    => 1,
        shard-count => 2,
        max-concurrency => 2,
        connection-factory => fake-factory(@created),
        identify-rate-limit => 0,
        clock      => -> { 0 },
        scheduler  => -> $delay, &action { &action() },
    );

    is $manager.health-for(0)<state>, 'pending', 'a shard starts pending';

    $manager.start;
    is $manager.health-for(0)<state>, 'identifying', 'the shard starts identifying after connect';
    is $manager.health-for(1)<state>, 'identifying', 'shard 1 identifies independently';

    my $c0 = $manager.shard(0);
    $c0.emit({ op => 0, t => 'READY', s => 1, d => { session_id => 'sess-0' } });
    $c0.emit({ op => 0, t => 'MESSAGE_CREATE', s => 9, d => {} });

    is $manager.health-for(0)<state>, 'ready', 'READY marks shard 0 healthy';
    is $manager.health-for(0)<session-id>, 'sess-0', 'the session id is exposed per shard';
    is $manager.health-for(0)<sequence>, 9, 'the sequence is exposed per shard';
    is $manager.health-for(1)<state>, 'identifying', 'shard 1 is not affected by shard 0 READY';
    is $manager.health-for(1)<sequence>, 0, 'shard 1 keeps its own sequence';

    my %health = $manager.health;
    is-deeply %health.keys.map(*.Int).sort.List, (0, 1), 'health reports every shard';

    $manager.stop;
    is $manager.health-for(0)<state>, 'stopped', 'shard 0 is stopped';
    is $manager.health-for(1)<state>, 'stopped', 'shard 1 is stopped';
};

subtest 'Default factory composes Dusk::Gateway::Connection' => {
    my @actions;
    my $manager = Dusk::Gateway::ShardManager.new(
        token      => 'test-token',
        intents    => 2,
        shard-count => 2,
        max-concurrency => 2,
        identify-rate-limit => 5,
        clock      => -> { 0 },
        scheduler  => -> $delay, &action { @actions.push(&action) },
    );

    $manager.start;

    my $c0 = $manager.shard(0);
    isa-ok $c0, Dusk::Gateway::Connection, 'the default factory builds a real Connection';
    is $c0.shard-id, 0, 'the real connection gets the shard id';
    is $c0.shard-count, 2, 'the real connection gets the shard count';
    is $c0.max-concurrency, 2, 'the real connection gets max_concurrency';
    is $c0.gateway-url, 'wss://gateway.discord.gg/?v=10&encoding=json',
        'the default gateway URL is preserved';
    is @actions.elems, 2, 'no socket is opened until the limiter releases the action';

    $manager.stop;
};

subtest 'apply-gateway-info updates an existing manager' => {
    my $manager = Dusk::Gateway::ShardManager.new(
        token   => 'test-token',
        intents => 1,
    );

    is $manager.shard-count, 1, 'a new manager defaults to one shard';
    is $manager.max-concurrency, 1, 'a new manager defaults to one identify at a time';

    $manager.apply-gateway-info({
        shards      => 6,
        max_concurrency => 3,
        url         => 'wss://gateway.example',
    });

    is $manager.shard-count, 6, 'shard count is updated';
    is $manager.max-concurrency, 3, 'max_concurrency is updated';
    is $manager.gateway-url, 'wss://gateway.example', 'gateway URL is updated';
    is $manager.resume-url, 'wss://gateway.example', 'resume URL falls back to the gateway URL';

    $manager.apply-gateway-info({
        shard_count => 2,
        session_start_limit => { max_concurrency => 1 },
        resume_url => 'wss://resume.example',
    });
    is $manager.shard-count, 2, 'shard_count is accepted as an alias';
    is $manager.max-concurrency, 1, 'session_start_limit is accepted again';
    is $manager.resume-url, 'wss://resume.example', 'an explicit resume URL wins';
};

subtest 'Limiter buckets restarts without touching other shards' => {
    my @created;
    my @delays;
    my $manager = Dusk::Gateway::ShardManager.new(
        token      => 'test-token',
        intents    => 1,
        shard-count => 4,
        max-concurrency => 2,
        connection-factory => fake-factory(@created),
        identify-rate-limit => 5,
        clock      => -> { 0 },
        scheduler  => -> $delay, &action { @delays.push(+$delay); &action() },
    );

    $manager.start;
    @delays = ();
    $manager.restart(3);

    is-deeply @delays.List, (10,), 'a restarted shard waits for its bucket';
    is @created.elems, 5, 'restart creates exactly one new connection';
    is @created[4].shard-id, 3, 'the new connection owns the restarted shard';
    is $manager.health-for(3)<state>, 'identifying', 'the restarted shard identifies again';

    $manager.stop;
};
