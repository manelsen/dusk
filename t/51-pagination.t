use v6.d;
use Test;

plan 9;

use Dusk::Rest::Endpoint;

# Decode a query string so assertions do not depend on parameter order.
sub decode-query(Str $path --> Hash) {
    my ($base, $query) = $path.split('?', 2);
    my %params;
    return %params unless $query;
    for $query.split('&') -> $pair {
        next unless $pair;
        my ($key, $value) = $pair.split('=', 2);
        %params{ uri-decode($key) } = uri-decode($value // '');
    }
    return %params;
}

sub uri-decode(Str $value --> Str) {
    return $value.subst(
        :g,
        / '%' (<[0..9A..Fa..f]> ** 2) /,
        -> $/ { chr($0.Str.parse-base(16)) }
    );
}

subtest 'Messages accept limit, before and after' => {
    my $route = Dusk::Rest::Endpoint.get-channels-messages(
        channel-id => 'c1', limit => 50, before => 'b1', after => 'a1'
    );

    is $route.method, 'GET', 'Method is GET';
    ok $route.path.starts-with('/channels/c1/messages?'), 'Query is appended to the path';
    my %query = decode-query($route.path);
    is %query<limit>, '50', 'limit is sent';
    is %query<before>, 'b1', 'before is sent';
    is %query<after>, 'a1', 'after is sent';
};

subtest 'List routes without paging keep their exact path' => {
    is Dusk::Rest::Endpoint.get-channels-messages(channel-id => 'c1').path,
        '/channels/c1/messages', 'messages path unchanged without paging';
    is Dusk::Rest::Endpoint.get-guilds-members(guild-id => 'g1').path,
        '/guilds/g1/members', 'members path unchanged without paging';
    is Dusk::Rest::Endpoint.get-guilds-bans(guild-id => 'g1').path,
        '/guilds/g1/bans', 'bans path unchanged without paging';
    is Dusk::Rest::Endpoint.get-guilds-audit-logs(guild-id => 'g1').path,
        '/guilds/g1/audit-logs', 'audit logs path unchanged without paging';
    is Dusk::Rest::Endpoint.get-channels-threads-archived-public(channel-id => 'c1').path,
        '/channels/c1/threads/archived/public', 'public archived threads path unchanged without paging';
    is Dusk::Rest::Endpoint.get-channels-threads-archived-private(channel-id => 'c1').path,
        '/channels/c1/threads/archived/private', 'private archived threads path unchanged without paging';
    is Dusk::Rest::Endpoint.get-channels-users-me-threads-archived-private(channel-id => 'c1').path,
        '/channels/c1/users/@me/threads/archived/private', 'user archived threads path unchanged without paging';
};

subtest 'Guild members accept limit, before and after' => {
    my $route = Dusk::Rest::Endpoint.get-guilds-members(
        guild-id => 'g1', limit => 100, before => 'b2', after => 'a2'
    );

    is $route.method, 'GET', 'Method is GET';
    my %query = decode-query($route.path);
    is %query<limit>, '100', 'limit is sent';
    is %query<before>, 'b2', 'before is sent';
    is %query<after>, 'a2', 'after is sent';
};

subtest 'Guild bans accept limit, before and after' => {
    my $route = Dusk::Rest::Endpoint.get-guilds-bans(
        guild-id => 'g1', limit => 25, before => 'b3', after => 'a3'
    );

    is $route.method, 'GET', 'Method is GET';
    my %query = decode-query($route.path);
    is %query<limit>, '25', 'limit is sent';
    is %query<before>, 'b3', 'before is sent';
    is %query<after>, 'a3', 'after is sent';
};

subtest 'Audit logs accept limit, before, after and filters' => {
    my $route = Dusk::Rest::Endpoint.get-guilds-audit-logs(
        guild-id      => 'g1',
        limit         => 10,
        before        => 'b4',
        after         => 'a4',
        user-id       => 'u4',
        action-type   => 72,
    );

    is $route.method, 'GET', 'Method is GET';
    my %query = decode-query($route.path);
    is %query<limit>, '10', 'limit is sent';
    is %query<before>, 'b4', 'before is sent';
    is %query<after>, 'a4', 'after is sent';
    is %query<user_id>, 'u4', 'user_id filter uses the API name';
    is %query<action_type>, '72', 'action_type filter uses the API name';
};

subtest 'Archived threads accept limit, before and after' => {
    my @routes =
        Dusk::Rest::Endpoint.get-channels-threads-archived-public(
            channel-id => 'c2', limit => 5, before => 'b5', after => 'a5'),
        Dusk::Rest::Endpoint.get-channels-threads-archived-private(
            channel-id => 'c2', limit => 5, before => 'b5', after => 'a5'),
        Dusk::Rest::Endpoint.get-channels-users-me-threads-archived-private(
            channel-id => 'c2', limit => 5, before => 'b5', after => 'a5');

    for @routes -> $route {
        my %query = decode-query($route.path);
        is %query<limit>, '5', 'limit is sent';
        is %query<before>, 'b5', 'before is sent';
        is %query<after>, 'a5', 'after is sent';
    }
};

subtest 'Query builder encodes values and renders lowercase booleans' => {
    my $query = Dusk::Rest::Endpoint.build-query({
        q    => 'a b&c=d',
        flag => False,
        on   => True,
        skip => Any,
    });

    is $query, 'flag=false&on=true&q=a%20b%26c%3Dd',
        'keys and values are encoded, booleans are lowercase, undefined is skipped';
};

subtest 'Messages iterator walks pages using the page length' => {
    my @calls;
    my @pages = (
        [{ id => 'm5' }, { id => 'm4' }, { id => 'm3' }],
        [{ id => 'm2' }, { id => 'm1' }, { id => 'm0' }],
        [{ id => 'm-1' }],
    );

    my @items = Dusk::Rest::Endpoint.messages-iterator(
        -> %query {
            @calls.push(%query);
            @pages.shift.list;
        },
        limit => 3,
    ).list;

    is @calls.elems, 3, 'one request per page plus the short final page';
    nok @calls[0]<before>.defined, 'first page has no before cursor';
    is @calls[1]<before>, 'm3', 'second page continues from the last id';
    is @calls[2]<before>, 'm0', 'third page continues from the last id';
    is @items.elems, 7, 'all items from all pages are yielded';
};

subtest 'Members iterator walks pages with the after cursor' => {
    my @calls;
    my @pages = (
        [{ id => 'u1' }, { id => 'u2' }],
        [{ id => 'u3' }, { id => 'u4' }],
        [{ id => 'u5' }],
    );

    my @items = Dusk::Rest::Endpoint.members-iterator(
        -> %query {
            @calls.push(%query);
            @pages.shift.list;
        },
        limit => 2,
    ).list;

    is @calls.elems, 3, 'one request per page plus the short final page';
    nok @calls[0]<after>.defined, 'first page has no after cursor';
    is @calls[1]<after>, 'u2', 'second page continues from the last id';
    is @calls[2]<after>, 'u4', 'third page continues from the last id';
    is @items.elems, 5, 'all items from all pages are yielded';
};
