=begin pod
=head1 Dusk::Interaction::ViewRegistry

Keeps component handlers alive across a restart and gives a temporary
interaction an explicit lifetime.

A registry maps a C<custom_id>, or a C<custom_id> prefix, to a handler. The
handler receives the same L<Dusk::Interaction::Context> as a router handler.
Bindings can carry an expiry instant; an expired binding is ignored by
lookups and dispatch, and C<prune-expired> removes it.

The router and the message store are injected. The registry never creates or
owns either one, so a bot can share its existing
L<Dusk::Interaction::Router> and L<Dusk::Cache>.

=head2 Usage

    use Dusk::Interaction::ViewRegistry;

    my $views = Dusk::Interaction::ViewRegistry.new(
        router => $router,
        store  => $cache,
    );

    # An exact custom_id.
    $views.bind-exact('ticket:close', -> $ctx {
        $ctx.respond(Dusk::Interaction::Response.ephemeral('Closed'));
    }, handler-id => 'close-ticket');

    # Every custom_id that starts with "ticket:".
    $views.bind-prefix('ticket:', -> $ctx { ... }, handler-id => 'ticket');

    # Expire a temporary button after ten minutes.
    $views.bind-exact('wizard:next', &next-step,
        expires-at => DateTime.now.Instant + 600,
        handler-id => 'wizard-next');

=head2 Persistence

Handlers are code, so they are not serialized. C<bindings> returns plain
hashes containing C<custom_id>, C<prefix>, C<handler_id>, and C<expires_at>.
Store those hashes, then rebuild after a restart by registering the handler
functions again under their ids:

    my @stored = $views.bindings;
    # ... persist @stored, restart ...

    my $restored = Dusk::Interaction::ViewRegistry.new(router => $router);
    $restored.rebuild(@stored, handlers => {
        'close-ticket' => &close-ticket,
        'ticket'       => &ticket,
        'wizard-next'  => &next-step,
    });

A stored binding whose handler id is missing makes C<rebuild> fail loudly
instead of silently dropping a live button.

=head2 Collectors

C<collector> waits for interactions that match a custom id pattern and
optional filter. It stops when it reaches C<max>, when its expiry passes, or
when the watched message or channel is no longer in the injected store.

    my $collector = $views.collector(
        custom-id  => 'poll:*',
        message-id => $poll-message-id,
        channel-id => $channel-id,
        max        => 1,
        filter     => -> $ctx { $ctx.user.id eq $author-id },
    );

    # Feed interactions from the gateway as they arrive.
    $collector.feed($interaction);
    await $collector.promise if $collector.done;

=end pod

use v6.d;

use Dusk::Interaction::Context;

sub epoch-of($value --> Num) {
    return $value.Instant.Num if $value ~~ DateTime;
    return $value.Num         if $value ~~ Instant;
    +$value;
}

# The message store may be Dusk::Cache or any object with get-message /
# get-channel (which return an empty Hash when absent) or has-message /
# has-channel. Without a recognizable query the object is assumed alive.
sub store-object-exists($store, Str $kind, Str $id --> Bool) {
    my $getter = 'get-' ~ $kind;
    if $store.can($getter) {
        my $value = $store."$getter"($id);
        return False unless $value.defined;
        return $value.elems > 0 if $value ~~ Hash;
        return $value.Bool      if $value ~~ Bool;
        return True;
    }

    my $predicate = 'has-' ~ $kind;
    if $store.can($predicate) {
        return $store."$predicate"($id).Bool;
    }

    True;
}

class Dusk::Interaction::ViewRegistry::Collector is export {
    has $.registry;
    has $.store;
    has &.filter;

    has Str $.custom-id  = '';
    has Str $.message-id = '';
    has Str $.channel-id = '';
    has Int $.max        = 1;
    has $.expires-at;

    has &!clock;

    has @!collected;
    has Bool $!done = False;
    has Str $!stop-reason = '';
    has Promise $!promise .= new;

    submethod TWEAK(:&clock) {
        &!clock = &clock // sub { DateTime.now.Instant };
    }

    method now() { &!clock() }

    method collected(--> List) { @!collected.List }

    method done(--> Bool) { $!done }

    method stop-reason(--> Str) { $!stop-reason }

    method promise(--> Promise) { $!promise }

    # Stop once and resolve the promise. Later stops are ignored.
    method stop(Str $reason) {
        return self if $!done;

        $!done = True;
        $!stop-reason = $reason;
        $!promise.keep(self);
        self;
    }

    # Returns True while the collector is still waiting. A disappearance
    # check does not need an interaction, so a caller can poll it.
    method check(--> Bool) {
        return False if $!done;

        self!stop-if-expired;
        self!stop-if-gone;
        !$!done;
    }

    # Returns True when the interaction matched and was collected.
    method feed($interaction --> Bool) {
        return False if $!done;

        self!stop-if-expired;
        self!stop-if-gone;
        return False if $!done;

        my $ctx = $interaction ~~ Dusk::Interaction::Context
            ?? $interaction
            !! Dusk::Interaction::Context.new(interaction => $interaction);

        return False unless self!matches($ctx);

        @!collected.push($ctx);
        self.stop('max-reached') if @!collected.elems >= $!max;
        True;
    }

    method wait() {
        await $!promise;
        self;
    }

    method !matches($ctx --> Bool) {
        my $cid = $ctx.can('custom-id') ?? $ctx.custom-id !! '';
        if $!custom-id ne '' {
            return False unless self!id-matches($cid);
        }

        my $filter = &!filter;
        return True unless $filter.defined;
        so $filter($ctx);
    }

    method !id-matches(Str $cid --> Bool) {
        if $!custom-id.ends-with('*') {
            my $prefix = $!custom-id.substr(0, $!custom-id.chars - 1);
            return $cid.starts-with($prefix);
        }
        $cid eq $!custom-id;
    }

    method !stop-if-expired() {
        return unless $!expires-at.defined;
        self.stop('expired') if self.now >= epoch-of($!expires-at);
    }

    method !stop-if-gone() {
        my $store = $!store;
        return unless $store.defined;

        if $!message-id.chars
            && !store-object-exists($store, 'message', $!message-id) {
            self.stop('message-gone');
            return;
        }

        if $!channel-id.chars
            && !store-object-exists($store, 'channel', $!channel-id) {
            self.stop('channel-gone');
        }
    }
}

class Dusk::Interaction::ViewRegistry is export {
    has $.router;
    has $.store;

    has %!bindings;
    has &!clock;

    submethod TWEAK(:&clock) {
        &!clock = &clock // sub { DateTime.now.Instant };
    }

    method now() { &!clock() }

    # Bind one exact custom_id. A custom_id ending in "*" is treated as a
    # prefix, matching the router's own wildcard convention.
    method bind(
        Str $custom-id,
        &handler,
        Bool :$prefix = False,
        :$expires-at,
        Str :$handler-id,
        --> Dusk::Interaction::ViewRegistry
    ) {
        my $cid = $custom-id;
        if $cid.ends-with('*') {
            $prefix = True;
            $cid = $cid.substr(0, $cid.chars - 1);
        }
        die 'custom_id must not be empty' unless $cid.chars;

        my $id = $handler-id // $cid;
        %!bindings{self!key($cid, $prefix)} = %(
            custom-id  => $cid,
            prefix     => so $prefix,
            handler    => &handler,
            handler-id => $id,
            expires-at => $expires-at.defined ?? epoch-of($expires-at) !! Any,
        );

        self!register($cid, $prefix);
        self;
    }

    method bind-exact(
        Str $custom-id,
        &handler,
        :$expires-at,
        Str :$handler-id,
        --> Dusk::Interaction::ViewRegistry
    ) {
        self.bind($custom-id, &handler,
            prefix     => False,
            :$expires-at,
            :$handler-id,
        );
    }

    method bind-prefix(
        Str $custom-id,
        &handler,
        :$expires-at,
        Str :$handler-id,
        --> Dusk::Interaction::ViewRegistry
    ) {
        self.bind($custom-id, &handler,
            prefix     => True,
            :$expires-at,
            :$handler-id,
        );
    }

    method unbind(Str $custom-id, Bool :$prefix = False
        --> Dusk::Interaction::ViewRegistry) {
        my $cid = $custom-id;
        $cid = $cid.substr(0, $cid.chars - 1) if $cid.ends-with('*');
        %!bindings{self!key($cid, $prefix)}:delete;
        self;
    }

    method clear(--> Dusk::Interaction::ViewRegistry) {
        %!bindings = %();
        self;
    }

    # Live handler for a custom_id. Exact wins, then the longest live prefix.
    method lookup(Str $custom-id --> Any) {
        my $now = self.now;

        my $exact = %!bindings{self!key($custom-id, False)};
        if $exact.defined && !self!expired($exact, $now) {
            return $exact<handler>;
        }

        my $best;
        my $best-length = -1;
        for %!bindings.values -> %binding {
            next unless %binding<prefix>;
            next if self!expired(%binding, $now);

            my $prefix = %binding<custom-id>;
            next unless $custom-id.starts-with($prefix);
            next unless $prefix.chars > $best-length;

            $best = %binding;
            $best-length = $prefix.chars;
        }

        $best.defined ?? $best<handler> !! Any;
    }

    # Invoke the live handler for an existing context.
    method handle($ctx --> Any) {
        return Nil unless $ctx.defined;

        my $custom-id = $ctx.can('custom-id') ?? $ctx.custom-id !! '';
        my $handler = self.lookup($custom-id);
        return Nil unless $handler.defined;

        $handler($ctx);
    }

    # Build a context for a raw interaction and invoke the live handler.
    method dispatch($interaction --> Any) {
        my $ctx = $interaction ~~ Dusk::Interaction::Context
            ?? $interaction
            !! Dusk::Interaction::Context.new(
                interaction => $interaction,
                rest => $!router.defined && $!router.can('rest')
                    ?? $!router.rest
                    !! Any,
            );

        self.handle($ctx);
    }

    # Serialisable view of the bindings. Handlers stay in code.
    method bindings(--> List) {
        %!bindings.values.map(-> %binding {
            {
                custom_id  => %binding<custom-id>,
                prefix     => so %binding<prefix>,
                handler_id => %binding<handler-id>,
                expires_at => %binding<expires-at>.defined
                    ?? %binding<expires-at>.Num
                    !! Nil,
            }
        }).List;
    }

    # Repopulate from bindings produced by C<bindings>, reattaching code by
    # handler id. Fails when a named handler is missing.
    method rebuild(@stored, :%handlers! --> Dusk::Interaction::ViewRegistry) {
        # Resolve everything first so a bad stored binding cannot leave a
        # half-restored registry.
        my @resolved;
        for @stored -> $stored {
            die 'stored binding must be a hash' unless $stored ~~ Hash;
            my %binding = $stored;

            my $cid = ~(%binding<custom_id> // %binding<custom-id> // '');
            die 'stored binding has no custom_id' unless $cid.chars;

            my $handler-id = ~(%binding<handler_id> // %binding<handler-id> // $cid);
            my $handler = %handlers{$handler-id} // %handlers{$cid};
            die "No handler registered for handler-id '$handler-id'"
                unless $handler.defined && $handler ~~ Callable;

            @resolved.push: %(
                custom-id  => $cid,
                handler    => $handler,
                prefix     => so (%binding<prefix> // False),
                handler-id => $handler-id,
                expires-at => (%binding<expires_at> // %binding<expires-at>),
            );
        }

        self.clear;
        for @resolved -> %binding {
            self.bind(
                %binding<custom-id>,
                %binding<handler>,
                prefix     => %binding<prefix>,
                handler-id => %binding<handler-id>,
                expires-at => %binding<expires-at>,
            );
        }

        self;
    }

    method prune-expired(--> Int) {
        my $now = self.now;
        my @expired = %!bindings.keys.grep({
            self!expired(%!bindings{$_}, $now)
        });

        %!bindings{$_}:delete for @expired;
        @expired.elems;
    }

    method collector(
        Str :$custom-id = '',
        Str :$message-id = '',
        Str :$channel-id = '',
        :&filter,
        Int :$max = 1,
        :$expires-at,
        --> Dusk::Interaction::ViewRegistry::Collector
    ) {
        my %args =
            registry   => self,
            store      => $!store,
            custom-id  => $custom-id,
            message-id => $message-id,
            channel-id => $channel-id,
            max        => $max,
            clock      => &!clock;

        %args<filter> = &filter if &filter.defined;
        %args<expires-at> = $expires-at if $expires-at.defined;

        Dusk::Interaction::ViewRegistry::Collector.new(|%args);
    }

    method !key(Str $custom-id, Bool $prefix --> Str) {
        ($prefix ?? 'prefix' !! 'exact') ~ "\0" ~ $custom-id;
    }

    method !expired(%binding, $now --> Bool) {
        my $expires = %binding<expires-at>;
        $expires.defined && $now >= $expires;
    }

    method !register(Str $custom-id, Bool $prefix) {
        return unless $!router.defined;
        return unless $!router.can('on-component');

        my $pattern = $prefix ?? $custom-id ~ '*' !! $custom-id;
        $!router.on-component($pattern, -> $ctx { self.handle($ctx) });
    }
}
