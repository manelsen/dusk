use v6.d;
use Test;
use JSON::Fast;

plan 8;

use Dusk::Observability;

my $sink = Dusk::Observability::MemorySink.new;
Dusk::Observability::set-sink($sink);

subtest 'request start and finish events have a stable shape' => {
    Dusk::Observability::request-start(
        method     => 'GET',
        path       => '/users/@me',
        request-id => 'req-1',
    );
    Dusk::Observability::request-finish(
        method      => 'GET',
        path        => '/users/@me',
        status      => 200,
        duration-ms => 12.5,
        request-id  => 'req-1',
    );

    my @events = $sink.events;
    is @events.elems, 2, 'two events were emitted';

    my %start = @events[0];
    is %start<event>, 'request.start', 'start event is named request.start';
    ok %start<timestamp>.defined, 'start event has a timestamp';
    is %start<fields><method>, 'GET', 'method is recorded';
    is %start<fields><path>, '/users/@me', 'path is recorded';
    is %start<fields><request_id>, 'req-1', 'request id is recorded';

    my %finish = @events[1];
    is %finish<event>, 'request.finish', 'finish event is named request.finish';
    is %finish<fields><status>, 200, 'status is recorded';
    is %finish<fields><duration_ms>, 12.5, 'duration is recorded in milliseconds';
    is %finish<fields><request_id>, 'req-1', 'request id correlates start and finish';

    $sink.clear;
};

subtest 'rate-limit waits are structured events' => {
    Dusk::Observability::rate-limit-wait(
        bucket     => 'POST:/channels/{id}/messages',
        wait-ms    => 1500,
        request-id => 'req-2',
        global     => True,
    );

    my %event = $sink.events[0];
    is %event<event>, 'rate_limit.wait', 'wait event name';
    is %event<fields><bucket>, 'POST:/channels/{id}/messages', 'bucket is recorded';
    is %event<fields><wait_ms>, 1500, 'wait is recorded in milliseconds';
    is %event<fields><request_id>, 'req-2', 'request id is recorded';
    ok %event<fields><global> === True, 'global flag survives as a boolean';

    $sink.clear;
};

subtest 'gateway reconnects are structured events' => {
    Dusk::Observability::gateway-reconnect(
        reason   => 'zombie',
        resume   => True,
        attempt  => 2,
        shard-id => 1,
    );

    my %event = $sink.events[0];
    is %event<event>, 'gateway.reconnect', 'reconnect event name';
    is %event<fields><reason>, 'zombie', 'reason is recorded';
    ok %event<fields><resume> === True, 'resume flag is recorded';
    is %event<fields><attempt>, 2, 'attempt is recorded';
    is %event<fields><shard_id>, 1, 'shard id is recorded';

    $sink.clear;
};

subtest 'voice state changes are structured events' => {
    Dusk::Observability::voice-state-change(
        from       => 'idle',
        to         => 'speaking',
        guild-id   => 'guild-1',
        channel-id => 'channel-1',
        user-id    => 'user-1',
    );

    my %event = $sink.events[0];
    is %event<event>, 'voice.state_change', 'voice event name';
    is %event<fields><from>, 'idle', 'previous state is recorded';
    is %event<fields><to>, 'speaking', 'new state is recorded';
    is %event<fields><guild_id>, 'guild-1', 'guild id is recorded';
    is %event<fields><channel_id>, 'channel-1', 'channel id is recorded';
    is %event<fields><user_id>, 'user-1', 'user id is recorded';

    $sink.clear;
};

subtest 'tokens, authorization headers and raw bodies never reach the sink' => {
    Dusk::Observability::request-start(
        method      => 'POST',
        path        => '/webhooks/123456789012345678/tok3n-value?token=supersecret',
        request-id  => 'req-3',
        token       => 'Bot mfa.abcdefghijklmnopqrstuvwxyz012345',
        authorization => 'Bot abcdefghijklmnopqrstuvwxyz012345',
        headers     => {
            Authorization => 'Bot abcdefghijklmnopqrstuvwxyz012345',
            'X-Api-Key'   => 'secret-api-key',
            'Content-Type' => 'application/json',
            'User-Agent'   => 'DiscordBot (Dusk)',
        },
        body        => {
            content => 'raw request body secret payload',
            token   => 'nested-token',
        },
    );

    my %event = $sink.events[0];
    nok %event<fields><token>:exists, 'token field is dropped';
    nok %event<fields><authorization>:exists, 'authorization field is dropped';
    nok %event<fields><body>:exists, 'raw body field is dropped';
    nok %event<fields><headers><Authorization>:exists, 'authorization header is dropped';
    nok %event<fields><headers><X-Api-Key>:exists, 'api key header is dropped';
    is %event<fields><headers><Content-Type>, 'application/json',
        'non-sensitive headers survive';
    is %event<fields><path>, '/webhooks/[id]/[redacted]',
        'webhook token is removed from the path';

    my $json = to-json(%event);
    unlike $json, /'abcdefghijklmnopqrstuvwxyz012345'/, 'token text is not serialized';
    unlike $json, /'secret-api-key'/, 'api key text is not serialized';
    unlike $json, /'raw request body secret payload'/, 'body text is not serialized';
    unlike $json, /'supersecret'/, 'query token is not serialized';
    unlike $json, /'nested-token'/, 'nested body token is not serialized';

    $sink.clear;
};

subtest 'token-looking values are redacted even in benign fields' => {
    Dusk::Observability::request-start(
        method     => 'GET',
        path       => '/users/@me',
        request-id => 'req-4',
        note       => 'sent with Bot MTIzNDU2Nzg5MDEyMzQ1Njc4.abcdef.ghijklmnopqrstuvwxyz012345',
    );

    my %event = $sink.events[0];
    unlike %event<fields><note>, /'MTIzNDU2Nzg5MDEyMzQ1Njc4'/, 'scheme-prefixed token is redacted';
    like %event<fields><note>, /'[redacted]'/, 'redaction marker is visible';

    $sink.clear;
};

subtest 'a null sink accepts events without side effects' => {
    my $null = Dusk::Observability::NullSink.new;
    Dusk::Observability::set-sink($null);

    lives-ok {
        Dusk::Observability::voice-state-change(from => 'idle', to => 'connected');
    }, 'the null sink accepts voice events';

    isa-ok Dusk::Observability::current-sink, Dusk::Observability::NullSink,
        'the configured sink is readable';

    Dusk::Observability::set-sink($sink);
};

subtest 'events are plain JSON-serializable hashes' => {
    Dusk::Observability::request-finish(
        method      => 'DELETE',
        path        => '/channels/1/messages/2',
        status      => 204,
        duration-ms => 4,
    );

    my %event = $sink.events[0];
    is-deeply (sort %event.keys).List, <event fields timestamp>,
        'top-level shape is event, timestamp and fields';
    my $json = to-json(%event);
    my %round-trip = from-json($json);
    is %round-trip<event>, 'request.finish', 'event name survives JSON';
    is %round-trip<fields><status>, 204, 'fields survive JSON';

    $sink.clear;
};
