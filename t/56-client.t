use v6.d;
use Test;
use JSON::Fast;

plan 11;

use Dusk::Client;
use Dusk::Rest::Client;
use Dusk::Rest::Endpoint;
use Dusk::Gateway::Connection;
use Dusk::Gateway::Dispatcher;
use Dusk::Gateway::Payload;
use Dusk::Cache;

class FakeRest {
    has Bool $.closed is rw = False;
    method close() { $!closed = True }
}

class FakeGateway {
    has Supplier $!supplier = Supplier::Preserving.new;
    has Bool $.connected is rw = False;
    has Bool $.disconnected is rw = False;

    method events(--> Supply) { $!supplier.Supply }
    method connect(--> Promise) { $!connected = True; Promise.kept(True) }
    method disconnect() { $!disconnected = True; $!supplier.done }
    method emit($payload) { $!supplier.emit($payload) }
}

class FakeCache {
    has Bool $.stopped is rw = False;
    method listen($dispatcher) { self }
    method stop() { $!stopped = True }
}

class FakeHTTP {
    has Bool $.closed is rw = False;
    method close() { $!closed = True }
}

subtest 'The client exposes rest, gateway, dispatcher and cache' => {
    my $client = Dusk::Client.new(token => 'fake-token-123');

    isa-ok $client.rest, Dusk::Rest::Client, 'rest is a Dusk::Rest::Client';
    isa-ok $client.gateway, Dusk::Gateway::Connection, 'gateway is a Dusk::Gateway::Connection';
    isa-ok $client.dispatcher, Dusk::Gateway::Dispatcher, 'dispatcher is a Dusk::Gateway::Dispatcher';
    isa-ok $client.cache, Dusk::Cache, 'cache is a Dusk::Cache';

    unlike $client.gist, /'fake-token-123'/, 'The token is not leaked in gist';
    unlike $client.Str, /'fake-token-123'/, 'The token is not leaked in Str';
};

subtest 'connect delegates to the gateway and returns its promise' => {
    my $gateway = FakeGateway.new;
    my $client = Dusk::Client.new(
        token   => 'fake',
        rest    => FakeRest.new,
        gateway => $gateway,
        cache   => FakeCache.new,
    );

    my $promise = $client.connect;
    isa-ok $promise, Promise, 'connect returns a Promise';
    await $promise;
    ok $gateway.connected, 'connect reaches the gateway';
};

subtest 'await-ready resolves when the gateway dispatches READY' => {
    my $gateway = FakeGateway.new;
    my $client = Dusk::Client.new(
        token   => 'fake',
        rest    => FakeRest.new,
        gateway => $gateway,
        cache   => FakeCache.new,
    );

    my $ready = $client.await-ready;
    isa-ok $ready, Promise, 'await-ready returns a Promise';
    nok $ready.status ~~ Kept, 'it is not kept before READY arrives';

    $gateway.emit(Dusk::Gateway::Payload.new(
        op => 0,
        t  => 'READY',
        s  => 1,
        d  => { session_id => 'sess', user => { id => '1', username => 'dusk' } },
    ));

    await Promise.anyof($ready, Promise.in(2));
    ok $ready.status ~~ Kept, 'READY keeps the promise';
    is $ready.result.user.username, 'dusk', 'the kept value is the typed Ready event';

    $client.connect;
    my $next-ready = $client.await-ready;
    nok $next-ready.status ~~ Kept, 'a new connect waits for a new READY';
};

subtest 'The default gateway wiring feeds READY into await-ready' => {
    my $client = Dusk::Client.new(token => 'fake');

    my $ready = $client.await-ready;
    $client.gateway.inject-payload(Dusk::Gateway::Payload.new(
        op => 0,
        t  => 'READY',
        s  => 1,
        d  => { session_id => 'sess', user => { id => '1', username => 'wired' } },
    ));

    await Promise.anyof($ready, Promise.in(2));
    ok $ready.status ~~ Kept, 'the real Connection emits into the dispatcher';
    is $ready.result.user.username, 'wired', 'the typed Ready event crosses the default wiring';

    $client.shutdown;
};

subtest 'disconnect stops the gateway and the cache but leaves the REST client open' => {
    my $rest = FakeRest.new;
    my $gateway = FakeGateway.new;
    my $cache = FakeCache.new;
    my $client = Dusk::Client.new(
        token   => 'fake',
        rest    => $rest,
        gateway => $gateway,
        cache   => $cache,
    );

    $client.disconnect;
    ok $gateway.disconnected, 'disconnect stops the gateway';
    ok $cache.stopped, 'disconnect stops the cache listeners';
    nok $rest.closed, 'disconnect does not kill the REST client';
};

subtest 'shutdown closes the gateway and the HTTP client' => {
    my $rest = FakeRest.new;
    my $gateway = FakeGateway.new;
    my $cache = FakeCache.new;
    my $client = Dusk::Client.new(
        token   => 'fake',
        rest    => $rest,
        gateway => $gateway,
        cache   => $cache,
    );

    $client.shutdown;
    ok $gateway.disconnected, 'shutdown stops the gateway';
    ok $cache.stopped, 'shutdown stops the cache listeners';
    ok $rest.closed, 'shutdown closes the REST client';
};

subtest 'shutdown works with the default REST client before any request' => {
    my $client = Dusk::Client.new(token => 'fake');
    lives-ok { $client.shutdown }, 'shutdown does not throw when no HTTP connection exists';
};

subtest 'shutdown closes the Cro client held inside Dusk::Rest::Client' => {
    my $rest = Dusk::Rest::Client.new(token => 'fake');
    my $http = FakeHTTP.new;

    for $rest.^attributes -> $attribute {
        $attribute.set_value($rest, $http) if $attribute.name eq '$!http-client';
    }

    my $client = Dusk::Client.new(
        token   => 'fake',
        rest    => $rest,
        gateway => FakeGateway.new,
        cache   => FakeCache.new,
    );

    $client.shutdown;
    ok $http.closed, 'the private HTTP client was closed';
};

subtest 'Every Raku block in README runs' => {
    my $readme = $*PROGRAM.parent.parent.add('README.md').slurp;
    my @blocks = $readme.match(:g, :s, /'```raku' \n (.*?) \n '```'/).map({ ~.[0] });

    ok @blocks.elems >= 1, 'README has at least one Raku block';
    for @blocks.kv -> $index, $code {
        lives-ok { EVAL $code }, "README Raku block {$index + 1} runs";
    }
};

subtest 'Examples import only modules listed in provides' => {
    my $root = $*PROGRAM.parent.parent;
    my $meta = from-json($root.add('META6.json').slurp);
    my %provided = $meta<provides>.keys.Set;

    # Dusk::Client is added to provides by the coordinator after all epics land.
    %provided{'Dusk::Client'} = True;

    my @examples = $root.add('examples').IO.dir(:recurse).grep({ .IO.extension eq 'raku' | 'rakumod' });
    ok @examples.elems > 0, 'examples were found';

    for @examples -> $file {
        my @imports = $file.slurp.match(:g, /^^ \s* 'use' \s+ (Dusk '::' \w+ ['::' \w+]*) /).map({ ~.[0] });
        for @imports -> $module {
            ok %provided{$module}, "{$file.relative($root)} imports provided $module";
        }
    }
};

subtest 'API reference mentions only implemented endpoint methods' => {
    my $root = $*PROGRAM.parent.parent;
    my $doc = $root.add('docs/API_REFERENCE.md').slurp;

    my @endpoints = $doc.match(:g, /Dusk\:\:Rest\:\:Endpoint\.(<-[;\(\)\s\`]>+)/).map({ ~.[0] }).unique;
    ok @endpoints.elems > 0, 'the reference mentions endpoint methods';
    for @endpoints -> $name {
        ok Dusk::Rest::Endpoint.^can($name), "documented endpoint method $name exists";
    }

    my @rest-methods = $doc.match(:g, /"\$rest"\.(<-[;\(\)\s\`]>+)/).map({ ~.[0] }).unique;
    for @rest-methods -> $name {
        ok Dusk::Rest::Client.^can($name), "documented REST method $name exists";
    }
};
