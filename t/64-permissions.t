use v6.d;
use Test;

use Dusk::Enum;
use Dusk::Permission;

# `use` on the model modules would export Member/Role, which Dusk::Enum also
# exports as OverwriteType values. Load them without importing and resolve the
# classes at runtime so the fully-qualified names stay unambiguous.
require Dusk::Model::Member;
require Dusk::Model::User;
require Dusk::Model::Role;
require Dusk::Model::Channel;
require Dusk::Model::Guild;
require Dusk::Model::Overwrite;

my $member-class    = ::('Dusk::Model::Member');
my $user-class      = ::('Dusk::Model::User');
my $role-class      = ::('Dusk::Model::Role');
my $channel-class   = ::('Dusk::Model::Channel');
my $guild-class     = ::('Dusk::Model::Guild');
my $overwrite-class = ::('Dusk::Model::Overwrite');

plan 8;

my $everyone-bits = Permission::ViewGuild +| Permission::ReadMessages;
my $send = Permission::SendMessages.Int;
my $ban = Permission::BanMembers.Int;
my $admin = Permission::Administrator.Int;

sub make-role(Str $id, Int $permissions, Str $name = "role-$id") {
    $role-class.new(
        id          => $id,
        name        => $name,
        position    => $id eq '100' ?? 0 !! 1,
        permissions => $permissions.Int.Str,
    );
}

sub make-overwrite(Str $id, Int $type, Int $allow = 0, Int $deny = 0) {
    $overwrite-class.new(
        id    => $id,
        type  => $type,
        allow => $allow.Int.Str,
        deny  => $deny.Int.Str,
    );
}

sub make-member(Str $id, *@roles) {
    $member-class.new(
        user  => $user-class.new(id => $id),
        roles => @roles,
    );
}

sub make-guild(*%args) {
    $guild-class.new(|%args);
}

sub make-channel(*%args) {
    $channel-class.new(|%args);
}

subtest '@everyone and role grants accumulate' => {
    my $guild = make-guild(
        id    => '100',
        roles => [
            make-role('100', $everyone-bits, '@everyone'),
            make-role('200', $send),
        ],
    );
    my $member = make-member('42', '200');

    my $permissions = Dusk::Permission.resolve($member, Nil, $guild);

    ok $permissions.can(Permission::ReadMessages), 'view/read granted by @everyone';
    ok $permissions.can(Permission::SendMessages), 'send granted by the member role';
    nok $permissions.can(Permission::BanMembers), 'ungranted permission is denied';
    nok $permissions.can(Permission::Administrator), 'administrator is not implied';
};

subtest 'explicit roles replace guild roles and missing roles are empty' => {
    my $guild = make-guild(
        id    => '100',
        roles => [
            make-role('100', $everyone-bits, '@everyone'),
            make-role('200', $ban),
        ],
    );
    my $member = make-member('42', '200');

    my $roles = Dusk::Permission.resolve($member, Nil, $guild, roles => []);
    nok $roles.can(Permission::ReadMessages), 'no roles means no @everyone grant';
    nok $roles.can(Permission::BanMembers), 'no roles means no role grant';

    my $bare = make-guild(id => '100');
    my $empty = Dusk::Permission.resolve(make-member('42', '200'), Nil, $bare);
    is $empty.bits, 0, 'a guild without roles resolves to zero permissions';
    nok $empty.can(Permission::ReadMessages), 'nothing is granted by default';
};

subtest 'channel overwrites apply @everyone then roles' => {
    my $guild = make-guild(
        id    => '100',
        roles => [
            make-role('100', $everyone-bits, '@everyone'),
            make-role('200', $send),
        ],
    );
    my $member = make-member('42', '200');
    my $channel = make-channel(
        id                    => '500',
        guild-id              => '100',
        permission-overwrites => [
            make-overwrite('100', 0, 0, $send),
            make-overwrite('200', 0, $send, Permission::ViewGuild),
        ],
    );

    my $permissions = Dusk::Permission.resolve($member, $channel, $guild);

    ok $permissions.can(Permission::SendMessages),
        'a role allow restores what the @everyone overwrite denied';
    nok $permissions.can(Permission::ViewGuild),
        'a role deny removes an @everyone grant';
    ok $permissions.can(Permission::ReadMessages),
        'untouched @everyone permissions survive the overwrites';
};

subtest 'a member overwrite wins over a role overwrite' => {
    my $guild = make-guild(
        id    => '100',
        roles => [
            make-role('100', $everyone-bits, '@everyone'),
            make-role('200', $send),
        ],
    );
    my $channel = make-channel(
        id                    => '500',
        guild-id              => '100',
        permission-overwrites => [
            make-overwrite('200', 0, Permission::ReadMessages, $send),
            make-overwrite('42', 1, $send, Permission::ReadMessages),
        ],
    );

    my $permissions = Dusk::Permission.resolve(make-member('42', '200'), $channel, $guild);

    ok $permissions.can(Permission::SendMessages),
        'the member allow is applied after the role deny';
    nok $permissions.can(Permission::ReadMessages),
        'the member deny is applied after the role allow';
};

subtest 'administrator bypasses channel overwrites' => {
    my $guild = make-guild(
        id    => '100',
        roles => [
            make-role('100', $everyone-bits, '@everyone'),
            make-role('300', $admin),
        ],
    );
    my $channel = make-channel(
        id                    => '500',
        guild-id              => '100',
        permission-overwrites => [
            make-overwrite('100', 0, 0, $send +| $ban),
            make-overwrite('300', 0, 0, $send +| $ban),
        ],
    );

    my $permissions = Dusk::Permission.resolve(make-member('42', '300'), $channel, $guild);

    ok $permissions.can(Permission::SendMessages), 'administrator ignores channel denies';
    ok $permissions.can(Permission::BanMembers), 'administrator receives ungranted permissions';
    ok $permissions.administrator, 'the value reports the administrator shortcut';
};

subtest 'the guild owner receives every permission' => {
    my $guild = make-guild(
        id       => '100',
        owner-id => '999',
        roles    => [make-role('100', 0, '@everyone')],
    );
    my $channel = make-channel(
        id                    => '500',
        guild-id              => '100',
        permission-overwrites => [make-overwrite('100', 0, 0, $send +| $ban)],
    );

    my $permissions = Dusk::Permission.resolve(make-member('999'), $channel, $guild);

    ok $permissions.can(Permission::SendMessages), 'owner bypasses channel denies';
    ok $permissions.can(Permission::ManageGuild), 'owner receives ungranted permissions';
    ok $permissions.owner, 'the value reports the owner shortcut';
};

subtest 'can accepts enum values, numbers and names' => {
    my $guild = make-guild(
        id    => '100',
        roles => [
            make-role('100', $everyone-bits, '@everyone'),
            make-role('200', $send),
        ],
    );
    my $permissions = Dusk::Permission.resolve(make-member('42', '200'), Nil, $guild);

    ok $permissions.can(Permission::SendMessages), 'an enum value works';
    ok $permissions.can($send.Int), 'a raw number works';
    ok $permissions.can('SendMessages'), 'an enum name works';
    nok $permissions.can('BanMembers'), 'a missing name is denied';
    nok $permissions.can(0), 'zero is not a permission';
};

subtest 'resolve is pure and does not mutate its inputs' => {
    my $guild = make-guild(
        id    => '100',
        roles => [
            make-role('100', $everyone-bits, '@everyone'),
            make-role('200', $send),
        ],
    );
    my $member = make-member('42', '200');
    my $channel = make-channel(
        id                    => '500',
        guild-id              => '100',
        permission-overwrites => [make-overwrite('200', 0, 0, $send)],
    );

    my @roles-before = $member.roles;
    my $permissions = Dusk::Permission.resolve($member, $channel, $guild);

    isa-ok $permissions, Dusk::Permission, 'resolve returns a Dusk::Permission';
    is-deeply $member.roles, @roles-before, 'the member roles are unchanged';
    is $guild.roles[1].permissions, $send.Str, 'the guild roles are unchanged';
    is $channel.permission-overwrites.elems, 1, 'the overwrites are unchanged';
};
