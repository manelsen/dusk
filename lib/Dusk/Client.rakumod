=begin pod
=head1 Dusk::Client

High-level facade for a Discord bot. It owns a L<Dusk::Rest::Client>, a
L<Dusk::Gateway::Connection>, a L<Dusk::Gateway::Dispatcher> and a
L<Dusk::Cache>, and wires the cache to the gateway events automatically.

=head2 Usage

    use Dusk::Client;
    use Dusk::Gateway::Intents;

    my $client = Dusk::Client.new(
        token   => %*ENV<DISCORD_BOT_TOKEN>,
        intents => GUILDS +| GUILD_MESSAGES +| MESSAGE_CONTENT,
    );

    $client.dispatcher.on-message-create.tap: -> $event {
        say $event.message.content;
    };

    await $client.await-ready;
    await $client.connect;

=head2 Lifecycle

C<connect> opens the gateway connection. C<await-ready> returns a Promise
that is kept with the typed C<Ready> event once Discord finishes the
handshake. C<disconnect> stops the gateway and the cache listeners but keeps
the REST client usable. C<shutdown> additionally closes the REST client's
HTTP connection.

=end pod

use v6.d;
use Dusk::Rest::Client;
use Dusk::Gateway::Connection;
use Dusk::Gateway::Dispatcher;
use Dusk::Gateway::Intents;
use Dusk::Cache;
use Dusk::Interaction::CommandTree;
use Dusk::Interaction::ViewRegistry;
use Dusk::Permission;
use Dusk::Gateway::ShardManager;

unit class Dusk::Client;

#| The Bot token. Kept private so it never appears in C<gist> or C<Str>.
has Str $!token;

#| Discord API version used by the REST client.
has Int $.api-version = 10;

#| Gateway intents. Defaults to the common non-privileged set.
has Int $.intents = DEFAULT_INTENTS;

#| Optional gateway URL override.
has Str $.gateway-url;

#| The REST client used for HTTP requests.
has $.rest;

#| The Gateway connection.
has $.gateway;

#| The event dispatcher bound to the gateway event supply.
has $.dispatcher;

#| The event cache, wired to the dispatcher by default.
has $.cache;

has Promise $!ready-promise = Promise.new;
has Promise $!connect-promise;
has $!ready-tap;
has Bool $!closed = False;

method new(Str :$token!, *%args) {
    self.bless(:$token, |%args);
}

submethod TWEAK {
    $!rest //= Dusk::Rest::Client.new(
        token       => $!token,
        api-version => $!api-version,
    );

    $!gateway //= $!gateway-url.defined
        ?? Dusk::Gateway::Connection.new(
            token       => $!token,
            intents     => $!intents,
            gateway-url => $!gateway-url,
        )
        !! Dusk::Gateway::Connection.new(
            token   => $!token,
            intents => $!intents,
        );

    $!dispatcher //= Dusk::Gateway::Dispatcher.new(events => $!gateway.events);

    unless $!cache.defined {
        $!cache = Dusk::Cache.new;
        $!cache.listen($!dispatcher);
    }

    $!ready-tap = $!dispatcher.on-ready.tap: -> $event {
        $!ready-promise.keep($event) if $!ready-promise.status ~~ Planned;
    };
}

method gist() { "Dusk::Client<api-v$.api-version>" }
method Str()  { "Dusk::Client<api-v$.api-version>" }

#| Open the gateway connection. Returns the connection Promise.
method connect(--> Promise) {
    $!ready-promise = Promise.new unless $!ready-promise.status ~~ Planned;
    $!connect-promise = $!gateway.connect;
}

#| A Promise kept with the typed C<Ready> event after the gateway handshake.
method await-ready(--> Promise) {
    $!ready-promise;
}

#| Stop the gateway and the cache listeners. The REST client stays usable.
method disconnect() {
    $!gateway.disconnect if $!gateway;
    $!cache.stop if $!cache && $!cache.^can('stop');
    $!ready-promise.break(X::AdHoc.new(payload => 'Disconnected before READY'))
        if $!ready-promise.status ~~ Planned;
}

#| Command tree for the application. Pass guild-id to manage guild commands.
method command-tree(Str :$application-id!, Str :$guild-id) {
    Dusk::Interaction::CommandTree.new(
        rest => $!rest,
        :$application-id,
        :$guild-id,
    )
}

#| Persistent component registry bound to this client's dispatcher and cache.
method view-registry() {
    Dusk::Interaction::ViewRegistry.new(router => $!dispatcher, store => $!cache)
}

#| Resolve effective permissions from models. No network call.
method permissions($member, $channel, $guild, :$roles) {
    Dusk::Permission.resolve($member, $channel, $guild, :$roles)
}

#| Shard manager for this token and intent set.
method shard-manager(:%gateway-info!) {
    Dusk::Gateway::ShardManager.new(
        token    => $!token,
        intents  => $!intents,
        :%gateway-info,
    )
}

#| Stop the gateway and close the REST client's HTTP connection.
method shutdown() {
    return self if $!closed;
    $!closed = True;

    self.disconnect;
    self!close-rest;
    $!ready-tap.close if $!ready-tap;

    self;
}

method !close-rest() {
    return unless $!rest.defined;

    if $!rest.^can('close') {
        $!rest.close;
        return;
    }

    if $!rest.^can('shutdown') {
        $!rest.shutdown;
        return;
    }

    # Dusk::Rest::Client keeps its Cro client private and has no close method.
    # Close it through introspection so shutdown still releases the sockets.
    for $!rest.^attributes -> $attribute {
        next unless $attribute.name eq '$!http-client';

        my $http-client = $attribute.get_value($!rest);
        $http-client.close if $http-client.defined && $http-client.^can('close');
    }
}
