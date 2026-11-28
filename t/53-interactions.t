use v6.d;
use Test;

use Dusk::Interaction::Command;
use Dusk::Interaction::Response;
use Dusk::Interaction::Router;
use Dusk::Interaction::Context;

plan 5;

class RecordingRest {
    has @.routes;

    method request($route) {
        @!routes.push($route);
        $route;
    }
}

subtest 'Router dispatches by interaction type and custom_id' => {
    my $router = Dusk::Interaction::Router.new;
    my @seen;

    $router.on-command('ping', -> $ctx { @seen.push('command ' ~ $ctx.command-path); 'pong' });
    $router.on-component('vote:yes', -> $ctx { @seen.push('component ' ~ $ctx.custom-id); 'yes' });
    $router.on-modal('feedback', -> $ctx { @seen.push('modal ' ~ $ctx.custom-id); 'modal' });
    $router.on-autocomplete('search', -> $ctx { @seen.push('autocomplete ' ~ $ctx.command-path); 'choices' });
    $router.on-command('config set', -> $ctx { @seen.push('nested ' ~ $ctx.command-path); 'nested' });
    $router.on(3, 'plain:*', -> $ctx { 'prefix' });

    is $router.dispatch({ type => 2, data => { name => 'ping' } }), 'pong',
        'application command routed by name';
    is $router.dispatch({ type => 3, data => { custom_id => 'vote:yes' } }), 'yes',
        'component routed by custom_id';
    is $router.dispatch({ type => 5, data => { custom_id => 'feedback' } }), 'modal',
        'modal submit routed by custom_id';
    is $router.dispatch({ type => 4, data => { name => 'search' } }), 'choices',
        'autocomplete routed by command name';

    my %nested = {
        type => 2,
        data => {
            name    => 'config',
            options => [
                $({
                    type    => 2,
                    name    => 'set',
                    options => [ $({ type => 3, name => 'key', value => 'x' }) ],
                }),
            ],
        },
    };
    is $router.dispatch(%nested), 'nested', 'subcommand path is part of custom_id';
    is $router.dispatch({ type => 3, data => { custom_id => 'plain:other' } }), 'prefix',
        'wildcard custom_id prefix matches';
    is-deeply @seen, [
        'command ping',
        'component vote:yes',
        'modal feedback',
        'autocomplete search',
        'nested config set',
    ], 'handlers received a context with type and custom_id';

    $router.on-component('ping', -> $ctx { 'component-ping' });
    is $router.dispatch({ type => 3, data => { custom_id => 'ping' } }), 'component-ping',
        'same custom_id in another type does not collide';
    is $router.dispatch({ type => 2, data => { name => 'ping' } }), 'pong',
        'original command handler still routed';

    nok $router.dispatch({ type => 2, data => { name => 'unknown' } }).defined,
        'unrouted interaction returns Nil by default';

    my $strict = Dusk::Interaction::Router.new(:strict);
    dies-ok { $strict.dispatch({ type => 2, data => { name => 'nope' } }) },
        'strict router dies on unrouted interaction';
};

subtest 'Autocomplete response uses the documented callback data shape' => {
    my %resp = Dusk::Interaction::Response.autocomplete(choices => [
        'plain',
        { name => 'Fancy', value => 'fancy-value' },
    ]);

    is %resp<type>, 8, 'callback type is AUTOCOMPLETE (8)';
    is %resp<data><choices>.elems, 2, 'two choices';
    is %resp<data><choices>[0]<name>, 'plain', 'string choice name';
    is %resp<data><choices>[0]<value>, 'plain', 'string choice value';
    is %resp<data><choices>[1]<name>, 'Fancy', 'hash choice name preserved';
    is %resp<data><choices>[1]<value>, 'fancy-value', 'hash choice value preserved';

    my %empty = Dusk::Interaction::Response.autocomplete;
    is-deeply %empty<data><choices>, [], 'empty choices stays an array';

    my %capped = Dusk::Interaction::Response.autocomplete(
        choices => (1..30).map({ "choice-$_" }),
    );
    is %capped<data><choices>.elems, 25, 'choices are capped at 25';
};

subtest 'Follow-up and edit-original helpers wrap existing webhook routes' => {
    my $rest = RecordingRest.new;
    my $ctx = Dusk::Interaction::Context.new(
        interaction => {
            id             => 'interaction-1',
            application_id => 'app-1',
            token          => 'token-1',
            type           => 2,
            data           => { name => 'echo' },
        },
        rest => $rest,
    );

    $ctx.respond(Dusk::Interaction::Response.reply('first'));
    my $callback = $rest.routes[0];
    is $callback.method, 'POST', 'respond uses POST';
    is $callback.path, '/interactions/interaction-1/token-1/callback', 'respond hits callback route';
    is $callback.body<type>, 4, 'respond sends callback type';
    is $callback.body<data><content>, 'first', 'respond sends message data';

    $ctx.follow-up(content => 'later');
    my $follow = $rest.routes[1];
    is $follow.method, 'POST', 'follow-up uses POST';
    is $follow.path, '/webhooks/app-1/token-1', 'follow-up hits webhook route';
    is $follow.body<content>, 'later', 'follow-up sends message body';

    $ctx.edit-original(content => 'edited');
    my $edit = $rest.routes[2];
    is $edit.method, 'PATCH', 'edit-original uses PATCH';
    is $edit.path, '/webhooks/app-1/token-1/messages/@original', 'edit-original targets @original';
    is $edit.body<content>, 'edited', 'edit-original sends patched body';

    $ctx.autocomplete(['alpha', 'beta']);
    my $auto = $rest.routes[3];
    is $auto.path, '/interactions/interaction-1/token-1/callback', 'autocomplete uses callback route';
    is $auto.body<type>, 8, 'autocomplete sends callback type 8';
    is $auto.body<data><choices>[1]<value>, 'beta', 'autocomplete sends choices';

    is $ctx.type, 2, 'context exposes interaction type';
    is $ctx.custom-id, 'echo', 'context exposes command name as custom_id';
    is $ctx.command-path, 'echo', 'context exposes command path';
};

subtest 'Context menus omit description' => {
    my %user = Dusk::Interaction::Command.user-menu(name => 'Inspect User').to-hash;
    is %user<type>, TYPE_USER, 'user context menu type';
    is %user<name>, 'Inspect User', 'user context menu name';
    nok %user<description>:exists, 'user context menu has no description';

    my %message = Dusk::Interaction::Command.message-menu(name => 'Quote Message').to-hash;
    is %message<type>, TYPE_MESSAGE, 'message context menu type';
    is %message<name>, 'Quote Message', 'message context menu name';
    nok %message<description>:exists, 'message context menu has no description';

    my %explicit = Dusk::Interaction::Command.new(
        name        => 'Inspect',
        description => 'invalid for context menus',
        type        => TYPE_USER,
    ).to-hash;
    nok %explicit<description>:exists, 'description is dropped for context menu types';

    my %slash = Dusk::Interaction::Command.new(
        name        => 'ping',
        description => 'Ping the bot',
    ).to-hash;
    is %slash<description>, 'Ping the bot', 'chat input command keeps description';

    dies-ok {
        Dusk::Interaction::Command.new(name => 'no-description').to-hash;
    }, 'chat input command without description dies';
};

subtest 'Command builder accepts contexts, integration types, permissions and nested groups' => {
    my %key = Dusk::Interaction::Command.option(
        name        => 'key',
        description => 'Key to set',
        required    => True,
    );
    my %value = Dusk::Interaction::Command.option(
        name         => 'value',
        description  => 'Value to set',
        autocomplete => True,
    );
    my %set = Dusk::Interaction::Command.sub-command(
        name        => 'set',
        description => 'Set a value',
        options     => [ $(%key), $(%value) ],
    );
    my %show = Dusk::Interaction::Command.sub-command(
        name        => 'show',
        description => 'Show values',
    );

    my $cmd = Dusk::Interaction::Command.new(
        name                       => 'admin',
        description                => 'Admin tools',
        contexts                   => [0, 1, 2],
        integration-types          => [0, 1],
        default-member-permissions => 8192,
    ).add-sub-command-group(
        name        => 'config',
        description => 'Configure the bot',
        options     => [ $(%set), $(%show) ],
    );

    my %h = $cmd.to-hash;
    is %h<contexts>.join(','), '0,1,2', 'contexts are serialized';
    is %h<integration_types>.join(','), '0,1', 'integration types are serialized';
    is %h<default_member_permissions>, '8192', 'default member permissions are a string';

    is %h<options>[0]<type>, OPTION_SUB_COMMAND_GROUP, 'first option is a subcommand group';
    is %h<options>[0]<options>[0]<type>, OPTION_SUB_COMMAND, 'group contains subcommands';
    is %h<options>[0]<options>[0]<options>[0]<name>, 'key', 'subcommand contains options';
    ok %h<options>[0]<options>[0]<options>[0]<required>, 'nested option keeps required';
    ok %h<options>[0]<options>[0]<options>[1]<autocomplete>, 'nested option keeps autocomplete';
    nok %h<options>[0]<options>[1]<required>:exists, 'subcommands do not carry required';
};
