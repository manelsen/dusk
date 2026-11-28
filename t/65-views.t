use v6.d;
use Test;

plan 6;

use Dusk::Interaction::ViewRegistry;
use Dusk::Interaction::Router;

sub interaction(Str $custom-id, Str $message-id = 'm1', Str $channel-id = 'c1', Int $type = 3) {
    {
        id         => 'i-' ~ $custom-id,
        type       => $type,
        channel_id => $channel-id,
        message    => { id => $message-id },
        data       => { custom_id => $custom-id },
    };
}

class FakeStore {
    has %.messages;
    has %.channels;

    method get-message(Str $id) { %!messages{$id} // %() }
    method get-channel(Str $id) { %!channels{$id} // %() }
    method put-message(Str $id, %data) { %!messages{$id} = %data }
    method put-channel(Str $id, %data) { %!channels{$id} = %data }
    method remove-message(Str $id) { %!messages{$id}:delete }
    method remove-channel(Str $id) { %!channels{$id}:delete }
}

subtest 'binds exact custom ids and prefixes, longest prefix wins' => {
    my $registry = Dusk::Interaction::ViewRegistry.new;
    my @calls;

    $registry.bind-exact('vote:yes', -> $ctx { @calls.push('exact'); 'exact' });
    $registry.bind-prefix('vote:', -> $ctx { @calls.push('short'); 'short' });
    $registry.bind-prefix('vote:y', -> $ctx { @calls.push('long'); 'long' });

    is $registry.dispatch(interaction('vote:yes')), 'exact', 'exact binding wins';
    is $registry.dispatch(interaction('vote:nope')), 'short', 'short prefix matches';
    is $registry.dispatch(interaction('vote:yep')), 'long', 'longest prefix wins';
    nok $registry.dispatch(interaction('other')).defined, 'unbound custom id returns Nil';
    is-deeply @calls, ['exact', 'short', 'long'], 'handlers received the interaction context';
};

subtest 'expired bindings are ignored and pruned' => {
    my $now = DateTime.now.Instant;
    my $registry = Dusk::Interaction::ViewRegistry.new(clock => sub { $now });
    my @calls;

    $registry.bind-exact('old', -> $ctx { @calls.push('old'); 'old' },
        expires-at => $now - 10);
    $registry.bind-exact('fresh', -> $ctx { @calls.push('fresh'); 'fresh' },
        expires-at => $now + 60);

    nok $registry.dispatch(interaction('old')).defined, 'expired exact binding is ignored';
    is $registry.dispatch(interaction('fresh')), 'fresh', 'live binding still answers';
    is $registry.prune-expired, 1, 'one expired binding pruned';
    is $registry.bindings.elems, 1, 'only the live binding remains';
    is-deeply @calls, ['fresh'], 'expired handler never ran';
};

subtest 'rebuilds from stored bindings and reattaches handlers by id' => {
    my $registry = Dusk::Interaction::ViewRegistry.new;
    $registry.bind('panel:open', -> $ctx { 'open' }, handler-id => 'open');
    $registry.bind('panel:', -> $ctx { 'panel' }, prefix => True,
        handler-id => 'panel', expires-at => DateTime.now.Instant + 100);

    my @stored = $registry.bindings;
    is @stored.elems, 2, 'two serializable bindings exported';
    my $all-named = True;
    $all-named &&= .<handler_id>.defined for @stored;
    ok $all-named, 'every stored binding names its handler';

    my $rebuilt = Dusk::Interaction::ViewRegistry.new;
    my %handlers =
        open  => -> $ctx { 'rebuilt-open' },
        panel => -> $ctx { 'rebuilt-panel' };
    $rebuilt.rebuild(@stored, handlers => %handlers);

    is $rebuilt.dispatch(interaction('panel:open')), 'rebuilt-open', 'exact binding restored';
    is $rebuilt.dispatch(interaction('panel:close')), 'rebuilt-panel', 'prefix binding restored';
    is $rebuilt.bindings.elems, 2, 'bindings survive the round trip';

    my $broken = Dusk::Interaction::ViewRegistry.new;
    dies-ok {
        $broken.rebuild(@stored, handlers => { open => -> $ctx { 'only-open' } });
    }, 'a missing handler fails loudly during rebuild';
};

subtest 'router and store are injected, not owned' => {
    my $router = Dusk::Interaction::Router.new;
    my $store  = FakeStore.new;
    my $registry = Dusk::Interaction::ViewRegistry.new(router => $router, store => $store);

    ok $registry.router === $router, 'registry keeps the injected router';
    ok $registry.store === $store, 'registry keeps the injected store';

    $registry.bind-exact('menu:ping', -> $ctx { 'pong' });
    is $router.dispatch(interaction('menu:ping')), 'pong', 'router delegates to the binding';
    nok $router.dispatch(interaction('menu:missing')).defined,
        'unknown custom id is not handled';
};

subtest 'collector filters interactions and stops when message or channel disappears' => {
    my $store = FakeStore.new;
    $store.put-message('m1', { id => 'm1' });
    $store.put-channel('c1', { id => 'c1' });

    my $registry = Dusk::Interaction::ViewRegistry.new(store => $store);
    my $collector = $registry.collector(
        custom-id  => 'poll:*',
        message-id => 'm1',
        channel-id => 'c1',
        max        => 2,
    );

    ok $collector.feed(interaction('poll:yes')), 'matching interaction collected';
    nok $collector.feed(interaction('other')), 'non-matching interaction ignored';
    ok $collector.feed(interaction('poll:no')), 'second match collected';
    ok $collector.done, 'collector stops at max';
    is $collector.collected.elems, 2, 'two interactions kept';
    is $collector.stop-reason, 'max-reached', 'reason is max';

    my $message-collector = $registry.collector(
        custom-id  => 'poll:*',
        message-id => 'm1',
        channel-id => 'c1',
        max        => 5,
    );
    $store.remove-message('m1');
    nok $message-collector.check, 'collector stops when the message disappears';
    is $message-collector.stop-reason, 'message-gone', 'message reason recorded';

    $store.put-message('m1', { id => 'm1' });
    my $channel-collector = $registry.collector(
        custom-id  => 'poll:*',
        message-id => 'm1',
        channel-id => 'c1',
        max        => 5,
    );
    $store.remove-channel('c1');
    nok $channel-collector.check, 'collector stops when the channel disappears';
    is $channel-collector.stop-reason, 'channel-gone', 'channel reason recorded';
};

subtest 'collector applies a custom filter and its own expiry' => {
    my $store = FakeStore.new;
    $store.put-message('m1', { id => 'm1' });
    $store.put-channel('c1', { id => 'c1' });

    my $registry = Dusk::Interaction::ViewRegistry.new(store => $store);
    my $collector = $registry.collector(
        custom-id  => 'poll:*',
        message-id => 'm1',
        channel-id => 'c1',
        max        => 5,
        filter     => -> $ctx { $ctx.custom-id eq 'poll:yes' },
    );

    nok $collector.feed(interaction('poll:no')), 'filter rejects an otherwise matching id';
    ok $collector.feed(interaction('poll:yes')), 'filter accepts the wanted interaction';
    is $collector.collected.elems, 1, 'only the accepted interaction was kept';

    my $expired = $registry.collector(
        custom-id => 'poll:*',
        max       => 5,
        expires-at => DateTime.now.Instant - 1,
    );
    nok $expired.check, 'expired collector stops';
    is $expired.stop-reason, 'expired', 'expiry reason recorded';
};
