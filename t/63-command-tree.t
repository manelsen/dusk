use v6.d;
use Test;

use Dusk::Interaction::CommandTree;
use Dusk::Interaction::Command;

# A minimal stand-in for Dusk::Rest::Client. It records every route the tree
# hands it and answers GET requests from a queue. No token and no network are
# involved.
class FakeRest {
    has @.requests;
    has @.responses;

    method request($route) {
        @!requests.push($route);
        return @!responses.elems ?? @!responses.shift !! [];
    }
}

subtest 'add registers command specs' => {
    my $tree = Dusk::Interaction::CommandTree.new(
        rest           => FakeRest.new,
        application-id => 'app-1',
    );

    is $tree.commands.elems, 0, 'tree starts empty';

    $tree.add(Dusk::Interaction::Command.new(name => 'ping', description => 'Pong'));
    $tree.add(name => 'kick', description => 'Kick a member');

    is-deeply $tree.commands.map(*<name>).List, <kick ping>,
        'commands are listed by name';
    is $tree.commands.first(*<name> eq 'ping')<description>, 'Pong',
        'a command builder is stored as its wire spec';
    is $tree.commands.first(*<name> eq 'kick')<type>, 1,
        'plain hash commands default to chat input';
};

subtest 'remove handles names, types, and builders' => {
    my $tree = Dusk::Interaction::CommandTree.new(
        rest           => FakeRest.new,
        application-id => 'app-1',
    );

    $tree.add({ name => 'ping', description => 'Pong' });
    $tree.add(Dusk::Interaction::Command.user-menu(name => 'Inspect'));

    ok $tree.remove('ping'), 'remove by command name';
    nok $tree.remove('ping'), 'removing twice reports that nothing was removed';
    nok $tree.remove('Inspect'), 'the default type does not match a user menu';
    ok $tree.remove(name => 'Inspect', type => 2), 'remove by name and explicit type';
    is $tree.commands.elems, 0, 'registry is empty again';
};

subtest 'sync fetches, diffs, and bulk overwrites globally' => {
    my $rest = FakeRest.new;
    $rest.responses.push([
        { id => '1', name => 'old', description => 'Old command', type => 1 },
    ]);
    my $tree = Dusk::Interaction::CommandTree.new(
        rest           => $rest,
        application-id => 'app-1',
    );
    $tree.add({ name => 'ping', description => 'Pong' });

    my $diff = await $tree.sync;

    is $rest.requests.elems, 2, 'sync makes one GET and one PUT';
    is $rest.requests[0].method, 'GET', 'the first request reads current commands';
    is $rest.requests[0].path, '/applications/app-1/commands',
        'the global command path is used';
    is $rest.requests[1].method, 'PUT', 'the second request bulk overwrites';
    is $rest.requests[1].path, '/applications/app-1/commands',
        'bulk overwrite uses the same scope';
    isa-ok $rest.requests[1].json-body, Array, 'the overwrite payload is an array';
    is-deeply $rest.requests[1].json-body.map(*<name>).List, ('ping',),
        'the overwrite payload carries the desired commands';
    is-deeply $diff<added>.map(*<name>).List, ('ping',), 'diff marks the new command';
    is-deeply $diff<removed>.map(*<name>).List, ('old',), 'diff marks the stale command';
    ok $diff<changed>, 'diff reports a change';
};

subtest 'sync distinguishes updated and unchanged commands' => {
    my $rest = FakeRest.new;
    $rest.responses.push([
        { id => '1', name => 'ping', description => 'Old description', type => 1 },
        { id => '2', name => 'same', description => 'Same', type => 1 },
    ]);
    my $tree = Dusk::Interaction::CommandTree.new(
        rest           => $rest,
        application-id => 'app-1',
    );
    $tree.add({ name => 'ping', description => 'New description' });
    $tree.add({ name => 'same', description => 'Same' });

    my $diff = await $tree.sync;

    is-deeply $diff<updated>.map(*<name>).List, ('ping',),
        'a changed description marks the command as updated';
    is-deeply $diff<unchanged>.map(*<name>).List, ('same',),
        'an equal command is left unchanged';
    nok $diff<added>.elems, 'no command was added';
    nok $diff<removed>.elems, 'no command was removed';
    is $rest.requests[1].json-body.first(*<name> eq 'ping')<description>,
        'New description', 'the bulk overwrite sends the updated spec';
};

subtest 'sync skips the overwrite when desired matches current' => {
    my $rest = FakeRest.new;
    $rest.responses.push([
        { id => '1', name => 'ping', description => 'Pong', type => 1,
          dm_permission => True, nsfw => False },
    ]);
    my $tree = Dusk::Interaction::CommandTree.new(
        rest           => $rest,
        application-id => 'app-1',
    );
    $tree.add({ name => 'ping', description => 'Pong' });

    my $diff = await $tree.sync;

    is $rest.requests.elems, 1, 'only the GET is sent when nothing changed';
    nok $diff<changed>, 'diff reports no change';
    is-deeply $diff<unchanged>.map(*<name>).List, ('ping',),
        'the matching command is unchanged';
};

subtest 'guild scope selects the guild command routes' => {
    my $rest = FakeRest.new;
    $rest.responses.push([]);
    my $tree = Dusk::Interaction::CommandTree.new(
        rest           => $rest,
        application-id => 'app-1',
        guild-id       => 'guild-1',
    );
    $tree.add({ name => 'ping', description => 'Pong' });

    await $tree.sync;

    is $rest.requests[0].method, 'GET', 'sync reads guild commands';
    is $rest.requests[0].path, '/applications/app-1/guilds/guild-1/commands',
        'the guild command path is used';
    is $rest.requests[1].method, 'PUT', 'sync overwrites guild commands';
    is $rest.requests[1].path, '/applications/app-1/guilds/guild-1/commands',
        'guild bulk overwrite uses the guild path';
    is $rest.requests[1].json-body[0]<name>, 'ping',
        'the guild payload carries the command';

    await $tree.clear;

    is $rest.requests[2].method, 'PUT', 'clear overwrites the guild scope';
    is $rest.requests[2].path, '/applications/app-1/guilds/guild-1/commands',
        'clear uses the guild path';
    is $rest.requests[2].json-body.elems, 0, 'clear sends an empty guild array';
};

subtest 'clear sends an empty array and empties the registry' => {
    my $rest = FakeRest.new;
    my $tree = Dusk::Interaction::CommandTree.new(
        rest           => $rest,
        application-id => 'app-1',
    );
    $tree.add({ name => 'ping', description => 'Pong' });

    await $tree.clear;

    is $rest.requests.elems, 1, 'clear sends a single request';
    is $rest.requests[0].method, 'PUT', 'clear uses bulk overwrite';
    is $rest.requests[0].path, '/applications/app-1/commands',
        'clear targets the global command path';
    isa-ok $rest.requests[0].json-body, Array, 'the clear payload is an array';
    is $rest.requests[0].json-body.elems, 0,
        'the empty array removes every command in the scope';
    is $tree.commands.elems, 0, 'the local registry is emptied too';
};

subtest 'server defaults do not cause spurious updates' => {
    my $rest = FakeRest.new;
    $rest.responses.push([
        { id => '1', name => 'ping', description => 'Pong', type => 1,
          options => [ $({ name => 'who', description => 'Who', type => 3 }) ] },
    ]);
    my $tree = Dusk::Interaction::CommandTree.new(
        rest           => $rest,
        application-id => 'app-1',
    );
    $tree.add(Dusk::Interaction::Command.new(
        name        => 'ping',
        description => 'Pong',
    ).add-option(name => 'who', description => 'Who'));

    my $diff = await $tree.sync;

    is-deeply $diff<unchanged>.map(*<name>).List, ('ping',),
        'an option missing its default required field still matches';
    is $rest.requests.elems, 1, 'no overwrite is sent for a default-only gap';
};

subtest 'a mock may answer with promises like the real client' => {
    my $rest = FakeRest.new;
    $rest.responses.push(Promise.kept([
        { id => '1', name => 'ping', description => 'Old', type => 1 },
    ]));
    my $tree = Dusk::Interaction::CommandTree.new(
        rest           => $rest,
        application-id => 'app-1',
    );
    $tree.add({ name => 'ping', description => 'Pong' });

    my $diff = await $tree.sync;

    is-deeply $diff<updated>.map(*<name>).List, ('ping',),
        'promised GET bodies are awaited before diffing';
    is $rest.requests[1].method, 'PUT', 'the promised path still overwrites';
};

subtest 'commands are keyed by name and type' => {
    my $rest = FakeRest.new;
    my $tree = Dusk::Interaction::CommandTree.new(
        rest           => $rest,
        application-id => 'app-1',
    );
    $tree.add(Dusk::Interaction::Command.new(name => 'ping', description => 'Chat'));
    $tree.add(Dusk::Interaction::Command.user-menu(name => 'ping'));

    is $tree.commands.elems, 2,
        'the same name can exist as chat input and as a user menu';
    is-deeply $tree.commands.map({ $_<type> ~ ':' ~ $_<name> }).List,
        ('1:ping', '2:ping'), 'both registrations keep their type';

    $rest.responses.push([
        { id => '1', name => 'ping', type => 1, description => 'Chat' },
        { id => '2', name => 'ping', type => 2 },
    ]);
    my $diff = await $tree.sync;

    is-deeply $diff<unchanged>.map({ $_<type> ~ ':' ~ $_<name> }).List,
        ('1:ping', '2:ping'), 'both command types compare independently';
    is $rest.requests.elems, 1, 'matching commands need no overwrite';
};

done-testing;
