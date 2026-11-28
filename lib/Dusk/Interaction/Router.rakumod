=begin pod
=head1 Dusk::Interaction::Router

Dispatches gateway interactions to handlers by interaction type and
C<custom_id> (or command name). Handlers receive a
L<Dusk::Interaction::Context> and may answer directly.

=head2 Usage

    use Dusk::Interaction::Router;

    my $router = Dusk::Interaction::Router.new(rest => $client.rest);

    $router.on-command('ping', -> $ctx {
        $ctx.respond(Dusk::Interaction::Response.reply('pong'));
    });

    $router.on-component('vote:yes', -> $ctx {
        $ctx.respond(Dusk::Interaction::Response.ephemeral('Recorded'));
    });

    $router.on-autocomplete('search', -> $ctx {
        $ctx.autocomplete(choices => ['one', 'two']);
    });

    # In the gateway dispatcher
    $router.dispatch($interaction-payload);

Handlers are keyed by type plus custom id. For application commands the
custom id is the fully qualified command path (C<config set>). A pattern that
ends with C<*> matches every custom id with that prefix; the longest matching
prefix wins, so C<vote:*> can cover C<vote:yes> and C<vote:no>. C<on-type>
registers a callback for every interaction of one type. An unrouted
interaction returns C<Nil> unless the router was created with C<:strict>, in
which case it dies.

=end pod

unit class Dusk::Interaction::Router is export;

use Dusk::Interaction::Context;

# Interaction types, as sent by the gateway.
our constant INTERACTION_PING          is export = 1;
our constant INTERACTION_COMMAND       is export = 2;
our constant INTERACTION_COMPONENT     is export = 3;
our constant INTERACTION_AUTOCOMPLETE  is export = 4;
our constant INTERACTION_MODAL_SUBMIT  is export = 5;

has %.handlers;
has %!type-handlers;
has $!fallback;
has $.rest;
has Bool $.strict = False;

submethod TWEAK(:&fallback) {
    $!fallback = &fallback if &fallback.defined;
}

method set-fallback(&handler --> Dusk::Interaction::Router) {
    $!fallback = &handler;
    self;
}

method on(Int $type, Str $custom-id, &handler --> Dusk::Interaction::Router) {
    %!handlers{"$type\0$custom-id"} = &handler;
    self;
}

method on-type(Int $type, &handler --> Dusk::Interaction::Router) {
    %!type-handlers{$type} = &handler;
    self;
}

method on-command(Str $name, &handler --> Dusk::Interaction::Router) {
    self.on(INTERACTION_COMMAND, $name, &handler);
}

method on-component(Str $custom-id, &handler --> Dusk::Interaction::Router) {
    self.on(INTERACTION_COMPONENT, $custom-id, &handler);
}

method on-autocomplete(Str $name, &handler --> Dusk::Interaction::Router) {
    self.on(INTERACTION_AUTOCOMPLETE, $name, &handler);
}

method on-modal(Str $custom-id, &handler --> Dusk::Interaction::Router) {
    self.on(INTERACTION_MODAL_SUBMIT, $custom-id, &handler);
}

method dispatch($interaction) {
    my $context = Dusk::Interaction::Context.new(
        interaction => $interaction,
        rest        => $!rest,
    );

    my $handler = self!lookup($context.type, $context.custom-id);

    if $handler.defined {
        return $handler($context);
    }

    die "No handler for interaction type { $context.type } custom_id '{ $context.custom-id }'"
        if $!strict;
    Nil;
}

method !lookup(Int $type, Str $custom-id) {
    my $exact = %!handlers{"$type\0$custom-id"};
    return $exact if $exact.defined;

    my $best;
    my $best-length = -1;
    for %!handlers.kv -> $key, $handler {
        my ($key-type, $pattern) = $key.split("\0", 2);
        next unless $key-type eq $type.Str;
        next unless $pattern.ends-with('*');

        my $prefix = $pattern.substr(0, $pattern.chars - 1);
        next unless $custom-id.starts-with($prefix);
        next unless $prefix.chars > $best-length;

        $best = $handler;
        $best-length = $prefix.chars;
    }
    return $best if $best.defined;

    %!type-handlers{$type} // $!fallback;
}
