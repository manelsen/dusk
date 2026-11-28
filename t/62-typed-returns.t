use v6.d;
use Test;
use JSON::Fast;

use Dusk::Rest::Endpoint;
use Dusk::Internal::Parser;
use Dusk::Cache;
use Dusk::Gateway::Payload;
use Dusk::Gateway::Dispatcher;
use Dusk::Model::Message;
use Dusk::Model::Member;
use Dusk::Model::Role;
use Dusk::Model::Channel;
use Dusk::Model::User;

subtest 'List routes declare the model that hydrates their items' => {
    is Dusk::Rest::Endpoint.get-channels-messages(channel-id => 'c1').target-model,
        Dusk::Model::Message,
        'messages default to the Message model';
    is Dusk::Rest::Endpoint.get-guilds-members(guild-id => 'g1').target-model,
        Dusk::Model::Member,
        'guild members default to the Member model';
    is Dusk::Rest::Endpoint.get-guilds-roles(guild-id => 'g1').target-model,
        Dusk::Model::Role,
        'guild roles default to the Role model';
    is Dusk::Rest::Endpoint.get-guilds-channels(guild-id => 'g1').target-model,
        Dusk::Model::Channel,
        'guild channels default to the Channel model';

    nok Dusk::Rest::Endpoint.get-guilds-members(guild-id => 'g1').target-model.defined,
        'the target model is a type object, not an instance';
};

subtest 'List routes accept :model to override or disable hydration' => {
    my $explicit = Dusk::Rest::Endpoint.get-guilds-members(
        guild-id => 'g1', model => Dusk::Model::Member
    );
    is $explicit.target-model, Dusk::Model::Member, ':model selects the hydrated class';

    my $plain = Dusk::Rest::Endpoint.get-guilds-roles(
        guild-id => 'g1', model => False
    );
    is $plain.target-model, Any, 'model => False leaves the response untyped';

    my $plain-messages = Dusk::Rest::Endpoint.get-channels-messages(
        channel-id => 'c1', model => False
    );
    is $plain-messages.target-model, Any, 'messages can opt out of hydration';
};

subtest 'A list response hydrates every item through target-model' => {
    my $route = Dusk::Rest::Endpoint.get-channels-messages(channel-id => 'c1');
    my $json = to-json([
        { id => 'm2', channel_id => 'c1', content => 'second',
          author => { id => 'u1', username => 'alice' } },
        { id => 'm1', channel_id => 'c1', content => 'first',
          author => { id => 'u2', username => 'bob' } },
    ]);

    my $parser = Dusk::Internal::Parser.new;
    my $items = $parser.parse($json, model => $route.target-model);

    is $items.elems, 2, 'both items come back';
    isa-ok $items[0], Dusk::Model::Message, 'first item is a Message';
    isa-ok $items[1], Dusk::Model::Message, 'second item is a Message';
    is $items[0].content, 'second', 'the first item keeps its content';

    my $typed = $route.target-model.from-json(from-json($json)[0]);
    isa-ok $typed.author, Dusk::Model::User, 'from-json on the target model types nested users';
    is $typed.author.username, 'alice', 'the nested author is preserved';

    my $members-route = Dusk::Rest::Endpoint.get-guilds-members(guild-id => 'g1');
    my $member-json = to-json([
        { user => { id => 'u1', username => 'alice' }, nick => 'Alice', roles => ['r1'] },
    ]);
    my $members = $parser.parse($member-json, model => $members-route.target-model);
    isa-ok $members[0], Dusk::Model::Member, 'member list items are Members';
};

subtest 'Cache keeps members per guild and returns typed models' => {
    my $cache = Dusk::Cache.new;

    $cache.put-member('g1', 'u1', {
        nick  => 'Alice',
        user  => { id => 'u1', username => 'alice' },
        roles => ['r1'],
    });

    is $cache.member-count('g1'), 1, 'one member in g1';

    my $member = $cache.member-for('g1', 'u1');
    isa-ok $member, Dusk::Model::Member, 'member-for returns a Member';
    isa-ok $member.user, Dusk::Model::User, 'the member user is typed';
    is $member.nick, 'Alice', 'the member nickname is kept';
    is $member.roles[0], 'r1', 'the member roles are kept';

    $cache.put-member('g1', 'u1', { nick => 'Alicia' });
    is $cache.member-for('g1', 'u1').nick, 'Alicia', 'an update replaces changed fields';
    is $cache.member-for('g1', 'u1').user.username, 'alice',
        'an update keeps fields it omits';
    is $cache.member-for('u1').nick, 'Alicia',
        'a one-argument lookup finds a member by user id';

    $cache.put-member('g2', 'u1', {
        nick => 'Bob',
        user => { id => 'u1', username => 'bob' },
    });
    is $cache.member-count('g1'), 1, 'the same user id in another guild is a separate entry';
    is $cache.member-for('g2', 'u1').nick, 'Bob', 'lookup is scoped by guild';

    ok $cache.remove-member('g1', 'u1'), 'remove-member reports a removal';
    nok $cache.member-for('g1', 'u1').defined, 'the removed member is gone';
    is $cache.member-count('g1'), 0, 'g1 has no members left';
    is $cache.member-count('g2'), 1, 'g2 is untouched';

    $cache.put-member('g3', { user => { id => 'u3', username => 'carol' } });
    is $cache.member-for('g3', 'u3').user.username, 'carol',
        'put-member can extract the user id from the payload';

    $cache.clear;
    is $cache.member-count, 0, 'clear empties every member collection';
};

subtest 'Cache keeps roles per guild and returns typed models' => {
    my $cache = Dusk::Cache.new;

    $cache.put-role('g1', 'r1', {
        id          => 'r1',
        name        => 'Admin',
        color       => 255,
        permissions => '8',
    });

    is $cache.role-count('g1'), 1, 'one role in g1';

    my $role = $cache.role-for('g1', 'r1');
    isa-ok $role, Dusk::Model::Role, 'role-for returns a Role';
    is $role.name, 'Admin', 'the role name is kept';
    is $role.color, 255, 'the role color is numeric';

    $cache.put-role('g1', 'r1', { name => 'Moderator' });
    is $cache.role-for('g1', 'r1').name, 'Moderator', 'an update replaces changed fields';
    is $cache.role-for('g1', 'r1').permissions, '8',
        'an update keeps fields it omits';

    $cache.put-role('g2', 'r1', { id => 'r1', name => 'Other' });
    is $cache.role-count('g1'), 1, 'the same role id in another guild is separate';
    is $cache.role-for('g2', 'r1').name, 'Other', 'lookup is scoped by guild';

    ok $cache.remove-role('g1', 'r1'), 'remove-role reports a removal';
    nok $cache.role-for('g1', 'r1').defined, 'the removed role is gone';
    is $cache.role-count('g1'), 0, 'g1 has no roles left';
    is $cache.role-count('g2'), 1, 'g2 is untouched';

    $cache.put-role('g3', { id => 'r3', name => 'from-payload' });
    is $cache.role-for('g3', 'r3').name, 'from-payload',
        'put-role can extract the role id from the payload';
};

subtest 'Cache returns typed channels and does not invent entries on lookup' => {
    my $cache = Dusk::Cache.new;
    $cache.put-channel('c1', {
        id       => 'c1',
        guild_id => 'g1',
        name     => 'general',
        type     => 0,
    });

    my $channel = $cache.channel-for('c1');
    isa-ok $channel, Dusk::Model::Channel, 'channel-for returns a Channel';
    is $channel.name, 'general', 'the channel name is kept';

    $cache.put-role('g1', 'r1', { id => 'r1', name => 'role' });
    $cache.put-member('g1', 'u1', { user => { id => 'u1', username => 'alice' } });

    nok $cache.channel-for('missing').defined, 'a missing channel is undefined';
    nok $cache.role-for('g1', 'missing').defined, 'a missing role is undefined';
    nok $cache.member-for('g1', 'missing').defined, 'a missing member is undefined';
    is $cache.role-count('g1'), 1, 'missing lookups do not drop or add roles';
    is $cache.member-count('g1'), 1, 'missing lookups do not drop or add members';

    my $empty = Dusk::Cache.new;
    nok $empty.role-for('g1', 'missing').defined, 'a missing role in an empty cache is undefined';
    is $empty.role-count('g1'), 0, 'missing lookups do not create guild collections';
    is $empty.member-count('g1'), 0, 'missing lookups do not create guild collections';
};

subtest 'Gateway events fill and update the member and role collections' => {
    my $supplier = Supplier::Preserving.new;
    my $dispatcher = Dusk::Gateway::Dispatcher.new(events => $supplier.Supply);
    my $cache = Dusk::Cache.new;
    $cache.listen($dispatcher);

    $supplier.emit(Dusk::Gateway::Payload.new(op => 0, t => 'GUILD_CREATE', s => 1,
        d => {
            id       => 'g1',
            name     => 'Guild',
            channels => [{ id => 'c1', guild_id => 'g1', name => 'general', type => 0 },],
            roles    => [{ id => 'r1', name => 'everyone' },],
            members  => [{
                user  => { id => 'u1', username => 'alice' },
                nick  => 'Alice',
                roles => ['r1'],
            },],
        }));

    sleep 0.1;
    isa-ok $cache.member-for('g1', 'u1'), Dusk::Model::Member,
        'GUILD_CREATE stores a typed member';
    isa-ok $cache.role-for('g1', 'r1'), Dusk::Model::Role,
        'GUILD_CREATE stores a typed role';
    isa-ok $cache.channel-for('c1'), Dusk::Model::Channel,
        'GUILD_CREATE stores a typed channel';

    $supplier.emit(Dusk::Gateway::Payload.new(op => 0, t => 'GUILD_ROLE_UPDATE', s => 2,
        d => { guild_id => 'g1', role => { id => 'r1', name => 'renamed' } }));
    $supplier.emit(Dusk::Gateway::Payload.new(op => 0, t => 'GUILD_MEMBER_UPDATE', s => 3,
        d => {
            guild_id => 'g1',
            nick     => 'Alicia',
            user     => { id => 'u1', username => 'alice' },
            roles    => ['r1'],
        }));

    sleep 0.1;
    is $cache.role-for('g1', 'r1').name, 'renamed', 'GUILD_ROLE_UPDATE updates the role';
    is $cache.member-for('g1', 'u1').nick, 'Alicia', 'GUILD_MEMBER_UPDATE updates the member';

    $supplier.emit(Dusk::Gateway::Payload.new(op => 0, t => 'GUILD_ROLE_DELETE', s => 4,
        d => { guild_id => 'g1', role_id => 'r1' }));
    $supplier.emit(Dusk::Gateway::Payload.new(op => 0, t => 'GUILD_MEMBER_REMOVE', s => 5,
        d => { guild_id => 'g1', user => { id => 'u1', username => 'alice' } }));

    sleep 0.1;
    nok $cache.role-for('g1', 'r1').defined, 'GUILD_ROLE_DELETE removes the role';
    nok $cache.member-for('g1', 'u1').defined, 'GUILD_MEMBER_REMOVE removes the member';

    $supplier.emit(Dusk::Gateway::Payload.new(op => 0, t => 'GUILD_CREATE', s => 6,
        d => {
            id      => 'g2',
            name    => 'Other',
            roles   => [{ id => 'r2', name => 'role' },],
            members => [{ user => { id => 'u2', username => 'bob' } },],
        }));

    sleep 0.1;
    $supplier.emit(Dusk::Gateway::Payload.new(op => 0, t => 'GUILD_DELETE', s => 7,
        d => { id => 'g2' }));

    sleep 0.1;
    nok $cache.role-for('g2', 'r2').defined, 'GUILD_DELETE drops the guild roles';
    nok $cache.member-for('g2', 'u2').defined, 'GUILD_DELETE drops the guild members';

    $cache.stop;
};

done-testing;
