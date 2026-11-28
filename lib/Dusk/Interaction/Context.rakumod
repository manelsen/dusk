=begin pod
=head1 Dusk::Interaction::Context

Wraps a received interaction and answers it through the existing REST routes.
It is what a L<Dusk::Interaction::Router> handler receives.

=head2 Usage

    $router.on-component('vote:yes', -> $ctx {
        $ctx.respond(Dusk::Interaction::Response.ephemeral('Thanks!'));
        $ctx.follow-up(content => 'Your vote was recorded');
    });

C<respond> posts to the interaction callback route, C<follow-up> creates a
webhook message with the interaction token, and C<edit-original> patches the
C<@original> webhook message. C<autocomplete> is a shortcut for an
autocomplete callback.

The context accepts either the raw gateway payload (a C<Hash>) or a
C<Dusk::Model::Interaction>.

=end pod

unit class Dusk::Interaction::Context is export;

use Dusk::Interaction::Response;
use Dusk::Rest::Endpoint::Misc;
use Dusk::Rest::Endpoint::Webhook;

has $.interaction is required;
has $.rest;

sub field($obj, Str $name) {
    return Any unless $obj.defined;

    my $dashed = $name.subst('_', '-', :g);
    if $obj ~~ Hash {
        return $obj{$name} if $obj{$name}:exists;
        return $obj{$dashed} if $obj{$dashed}:exists;
        return Any;
    }
    return $obj."$dashed"() if $obj.can($dashed);
    return $obj."$name"() if $obj.can($name);
    Any;
}

sub options-of($obj) {
    my $options = field($obj, 'options');
    return () unless $options.defined;
    return $options ~~ Positional ?? $options.list !! ($options,);
}

method type(--> Int) {
    (field($!interaction, 'type') // 0).Int;
}

method id(--> Str) {
    ~(field($!interaction, 'id') // '');
}

method token(--> Str) {
    ~(field($!interaction, 'token') // '');
}

method application-id(--> Str) {
    ~(field($!interaction, 'application_id') // '');
}

method data() {
    field($!interaction, 'data');
}

# Components and modals carry a custom_id. Application commands and their
# autocomplete variants use the command path instead.
method custom-id(--> Str) {
    my $cid = field(self.data, 'custom_id');
    return ~$cid if $cid.defined && $cid ne '';
    self.command-path;
}

# Fully qualified command path: "config set" for /config set, including
# nested subcommand groups.
method command-path(--> Str) {
    my $data = self.data;
    return '' unless $data.defined;

    my $name = field($data, 'name');
    return '' unless $name.defined;

    my @path = ~$name;
    my @options = options-of($data);
    while @options {
        my $option = @options[0];
        last unless $option.defined;

        my $type = field($option, 'type');
        last unless $type.defined && ($type == 1 || $type == 2);

        my $option-name = field($option, 'name');
        last unless $option-name.defined;
        @path.push(~$option-name);

        @options = options-of($option);
    }
    @path.join(' ');
}

# Name of the option currently being autocompleted, if any.
method focused-option(--> Str) {
    my @queue = options-of(self.data);
    while @queue {
        my $option = @queue.shift;
        next unless $option.defined;

        return ~(field($option, 'name')) if field($option, 'focused');

        @queue.append(options-of($option).list);
    }
    '';
}

method respond(%payload --> Any) {
    my $route = Dusk::Rest::Endpoint::Misc.post-interactions-callback(
        interaction-id    => self.id,
        interaction-token => self.token,
        |%payload,
    );
    self!dispatch($route);
}

multi method autocomplete(@choices --> Any) {
    self.respond(Dusk::Interaction::Response.autocomplete(choices => @choices));
}

multi method autocomplete(:@choices! --> Any) {
    self.respond(Dusk::Interaction::Response.autocomplete(:@choices));
}

method defer(Bool :$ephemeral = False --> Any) {
    self.respond(Dusk::Interaction::Response.defer(:$ephemeral));
}

method follow-up(*%body --> Any) {
    my $route = Dusk::Rest::Endpoint::Webhook.post-webhooksX2(
        webhook-id    => self.application-id,
        webhook-token => self.token,
        |%body,
    );
    self!dispatch($route);
}

method edit-original(*%body --> Any) {
    my $route = Dusk::Rest::Endpoint::Webhook.patch-webhooks-messagesX2(
        webhook-id    => self.application-id,
        webhook-token => self.token,
        message-id    => '@original',
        |%body,
    );
    self!dispatch($route);
}

method !dispatch($route) {
    die 'No REST client configured for this interaction context'
        unless $!rest.defined;
    $!rest.request($route);
}
