use v6.d;
use Test;
use JSON::Fast;
use Dusk::Gateway::Connection;
use Dusk::Gateway::Payload;
use Dusk::Gateway::Dispatcher;
use Dusk::Cache;

plan 6;

class TestMessage {
    has Str $.text = '';
    method body-text(--> Promise) { Promise.kept($!text) }
}

class TestSocket {
    has Supplier $!supplier = Supplier::Preserving.new;
    has Str $.url = '';
    has Bool $.closed is rw = False;
    has &.on-close;

    method messages(--> Supply) { $!supplier.Supply }

    method emit(%payload) {
        $!supplier.emit(TestMessage.new(text => to-json(%payload)));
    }

    method close() {
        $!closed = True;
        &!on-close() if &!on-close;
    }
}

subtest 'Identify payload carries shard and optional presence' => {
    my @sent;
    my $conn = Dusk::Gateway::Connection.new(
        token       => 'test-token',
        intents     => 1,
        shard-id    => 2,
        shard-count => 4,
        presence    => {
            since      => 0,
            activities => [],
            status     => 'idle',
            afk        => False,
        },
    );
    $conn.set-mock-sender(-> $raw { @sent.push(from-json($raw)) });
    $conn.inject-payload(Dusk::Gateway::Payload.new(
        op => Dusk::Gateway::Payload::OP_HELLO,
        d  => { heartbeat_interval => 60_000 },
    ));

    my $identify = @sent.first({ .<op> == Dusk::Gateway::Payload::OP_IDENTIFY });
    ok $identify.defined, 'IDENTIFY was sent';
    is-deeply $identify<d><shard>, [2, 4], 'shard is [shard_id, shard_count]';
    is $identify<d><presence><status>, 'idle', 'presence status is included';
    ok $identify<d><presence><afk> === False, 'presence afk is a JSON boolean false';

    my @plain-sent;
    my $plain = Dusk::Gateway::Connection.new(token => 'test-token', intents => 1);
    $plain.set-mock-sender(-> $raw { @plain-sent.push(from-json($raw)) });
    $plain.inject-payload(Dusk::Gateway::Payload.new(
        op => Dusk::Gateway::Payload::OP_HELLO,
        d  => { heartbeat_interval => 60_000 },
    ));
    my $plain-identify = @plain-sent.first({ .<op> == Dusk::Gateway::Payload::OP_IDENTIFY });
    nok $plain-identify<d><presence>:exists, 'presence is omitted when not configured';

    $conn.disconnect;
    $plain.disconnect;
};

subtest 'GET /gateway/bot result drives shard count and max_concurrency' => {
    my @sent;
    my $conn = Dusk::Gateway::Connection.new(token => 'test-token', intents => 1);
    $conn.apply-gateway-bot({
        url                 => 'wss://gateway.example',
        shards              => 8,
        session_start_limit => {
            total          => 1000,
            remaining      => 999,
            reset_after    => 86_400_000,
            max_concurrency => 3,
        },
    });

    is $conn.shard-count, 8, 'shard count comes from the gateway/bot shards field';
    is $conn.max-concurrency, 3, 'max_concurrency comes from session_start_limit';
    is $conn.gateway-url, 'wss://gateway.example', 'gateway URL is updated from the bot payload';

    $conn.set-mock-sender(-> $raw { @sent.push(from-json($raw)) });
    $conn.inject-payload(Dusk::Gateway::Payload.new(
        op => Dusk::Gateway::Payload::OP_HELLO,
        d  => { heartbeat_interval => 60_000 },
    ));
    my $identify = @sent.first({ .<op> == Dusk::Gateway::Payload::OP_IDENTIFY });
    is-deeply $identify<d><shard>, [0, 8], 'the default shard id identifies as 0 of 8';

    $conn.disconnect;
};

subtest 'Resume keeps session id and sequence and uses resume_gateway_url' => {
    my $conn = Dusk::Gateway::Connection.new(token => 'test-token', intents => 1);
    $conn.inject-payload(Dusk::Gateway::Payload.new(
        op => 0,
        t  => 'READY',
        s  => 1,
        d  => {
            session_id         => 'sess-1',
            resume_gateway_url => 'wss://resume.example',
        },
    ));
    $conn.inject-payload(Dusk::Gateway::Payload.new(
        op => 0,
        t  => 'MESSAGE_CREATE',
        s  => 42,
        d  => { id => '9' },
    ));

    is $conn.session-id, 'sess-1', 'session id retained from READY';
    is $conn.sequence, 42, 'sequence retained from the latest dispatch';

    my $resume-url = $conn.resume-connect-url;
    ok $resume-url.starts-with('wss://resume.example'), 'resume URL comes from resume_gateway_url';
    ok $resume-url.contains('v=10'), 'resume URL keeps the API version';
    ok $resume-url.contains('encoding=json'), 'resume URL keeps JSON encoding';

    my %resume = $conn.resume-payload;
    is %resume<session_id>, 'sess-1', 'resume payload carries the session id';
    is %resume<seq>, 42, 'resume payload carries the sequence';

    $conn.disconnect;
};

subtest 'Reconnect closes the old socket before opening the resume socket' => {
    my @sent;
    my @order;
    my @sockets;
    my $conn = Dusk::Gateway::Connection.new(token => 'test-token', intents => 1);
    $conn.set-mock-sender(-> $raw { @sent.push(from-json($raw)) });
    $conn.set-socket-factory(-> Str $url {
        @order.push("connect:$url");
        my $socket = TestSocket.new(
            url      => $url,
            on-close => -> { @order.push("close:$url") },
        );
        @sockets.push($socket);
        $socket;
    });

    $conn.inject-payload(Dusk::Gateway::Payload.new(
        op => 0,
        t  => 'READY',
        s  => 1,
        d  => {
            session_id         => 'sess-x',
            resume_gateway_url => 'wss://resume.example',
        },
    ));
    $conn.inject-payload(Dusk::Gateway::Payload.new(
        op => 0,
        t  => 'MESSAGE_CREATE',
        s  => 17,
        d  => { id => '10' },
    ));

    $conn.connect;
    sleep 0.1;
    is @sockets.elems, 1, 'the first socket is open';

    $conn.inject-payload(Dusk::Gateway::Payload.new(
        op => Dusk::Gateway::Payload::OP_RECONNECT,
    ));
    sleep 0.1;

    ok @sockets.elems >= 2, 'a new socket is opened on reconnect';
    ok @sockets[0].closed, 'the old socket is closed';
    ok @sockets[1].url.starts-with('wss://resume.example'), 'the new socket uses resume_gateway_url';
    ok @order[1].starts-with('close:'), 'close happens before the next connect';
    ok @order[2].contains('resume.example'), 'the next connect targets the resume URL';

    @sockets[1].emit({
        op => Dusk::Gateway::Payload::OP_HELLO,
        d  => { heartbeat_interval => 60_000 },
    });
    sleep 0.1;
    my $resume = @sent.first({ .<op> == Dusk::Gateway::Payload::OP_RESUME });
    ok $resume.defined, 'RESUME is sent after the resume HELLO';
    is $resume<d><session_id>, 'sess-x', 'RESUME keeps the session id';
    is $resume<d><seq>, 17, 'RESUME keeps the sequence';

    $conn.disconnect;
};

subtest 'Zombie closes the old socket before opening a new one' => {
    my @order;
    my @sockets;
    my $conn = Dusk::Gateway::Connection.new(token => 'test-token', intents => 1);
    $conn.set-socket-factory(-> Str $url {
        @order.push("connect:$url");
        my $socket = TestSocket.new(
            url      => $url,
            on-close => -> { @order.push("close:$url") },
        );
        @sockets.push($socket);
        $socket;
    });
    $conn.inject-payload(Dusk::Gateway::Payload.new(
        op => 0,
        t  => 'READY',
        s  => 3,
        d  => {
            session_id         => 'sess-z',
            resume_gateway_url => 'wss://resume.example',
        },
    ));

    $conn.connect;
    sleep 0.1;
    $conn.handle-zombie;
    sleep 0.1;

    ok @sockets[0].closed, 'zombie closes the old socket';
    ok @sockets.elems >= 2, 'zombie opens a replacement socket';
    ok @order[1].starts-with('close:'), 'zombie closes before reconnecting';
    ok @order[2].contains('resume.example'), 'zombie reconnects through the resume URL';

    $conn.disconnect;
};

subtest 'Cache handles create, update, delete and resyncs on RESUMED' => {
    my $supplier   = Supplier::Preserving.new;
    my $dispatcher = Dusk::Gateway::Dispatcher.new(events => $supplier.Supply);
    my $cache      = Dusk::Cache.new;
    my $resyncs    = 0;
    $cache.on-resync(-> $c { $resyncs++ });
    $cache.listen($dispatcher);

    $supplier.emit(Dusk::Gateway::Payload.new(op => 0, t => 'GUILD_CREATE', s => 1,
        d => { id => 'g1', name => 'Old Guild' }));
    $supplier.emit(Dusk::Gateway::Payload.new(op => 0, t => 'CHANNEL_CREATE', s => 2,
        d => { id => 'c1', name => 'old-channel' }));
    $supplier.emit(Dusk::Gateway::Payload.new(op => 0, t => 'MESSAGE_CREATE', s => 3,
        d => { id => 'm1', content => 'old', author => { id => 'u1', username => 'author' } }));
    sleep 0.1;

    is $cache.get-guild('g1')<name>, 'Old Guild', 'guild is cached on create';
    is $cache.get-channel('c1')<name>, 'old-channel', 'channel is cached on create';
    is $cache.get-message('m1')<content>, 'old', 'message is cached on create';

    $supplier.emit(Dusk::Gateway::Payload.new(op => 0, t => 'GUILD_UPDATE', s => 4,
        d => { id => 'g1', name => 'New Guild' }));
    $supplier.emit(Dusk::Gateway::Payload.new(op => 0, t => 'CHANNEL_UPDATE', s => 5,
        d => { id => 'c1', name => 'new-channel' }));
    $supplier.emit(Dusk::Gateway::Payload.new(op => 0, t => 'MESSAGE_UPDATE', s => 6,
        d => { id => 'm1', content => 'new' }));
    sleep 0.1;

    is $cache.get-guild('g1')<name>, 'New Guild', 'guild is replaced on update';
    is $cache.get-channel('c1')<name>, 'new-channel', 'channel is replaced on update';
    is $cache.get-message('m1')<content>, 'new', 'message is replaced on update';
    is $cache.message-count, 1, 'message update does not duplicate the entry';

    $supplier.emit(Dusk::Gateway::Payload.new(op => 0, t => 'MESSAGE_DELETE', s => 7,
        d => { id => 'm1' }));
    $supplier.emit(Dusk::Gateway::Payload.new(op => 0, t => 'CHANNEL_DELETE', s => 8,
        d => { id => 'c1' }));
    $supplier.emit(Dusk::Gateway::Payload.new(op => 0, t => 'GUILD_DELETE', s => 9,
        d => { id => 'g1' }));
    sleep 0.1;

    is $cache.message-count, 0, 'message is removed on delete';
    is $cache.channel-count, 0, 'channel is removed on delete';
    is $cache.guild-count, 0, 'guild is removed on delete';

    $supplier.emit(Dusk::Gateway::Payload.new(op => 0, t => 'RESUMED', s => 10, d => {}));
    sleep 0.1;

    is $resyncs, 1, 'RESUMED invokes the resync handler exactly once';
    is $cache.resync-count, 1, 'the cache records the resync';

    $cache.stop;
};
