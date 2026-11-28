=begin pod
=head1 Dusk::Interaction::CommandTree

Owns the application commands a bot wants to publish and reconciles them with
the commands Discord currently has. The tree is scoped globally by default;
pass a C<guild-id> to manage one guild's command set instead.

=head2 Usage

    use Dusk::Interaction::CommandTree;

    my $tree = Dusk::Interaction::CommandTree.new(
        rest           => $client.rest,
        application-id => $app-id,
        guild-id       => $guild-id, # optional
    );

    $tree.add(Dusk::Interaction::Command.new(
        name        => 'ping',
        description => 'Pong',
    ));
    $tree.add(name => 'kick', description => 'Kick a member');

    my $diff = await $tree.sync;   # GET current, PUT desired when needed
    await $tree.clear;             # PUT [] and empty the local registry

C<sync> fetches the commands in the selected scope, compares them to the
desired set and calls the bulk overwrite route with the full array when
something changed. C<clear> always sends the empty array so Discord removes
every command in the scope.

The REST client is injected, so a mock that records routes and payloads can
replace C<Dusk::Rest::Client> in tests. No network call happens here.

=head2 Diff shape

C<sync> returns a hash with four lists, C<added>, C<updated>, C<unchanged> and
C<removed>, plus a boolean C<changed>. Entries in the first three lists are the
desired wire specs; C<removed> entries are the normalized specs read from
Discord.

=end pod

use v6.d;
use Dusk::Rest::Endpoint;
use Dusk::Rest::Route;
use Dusk::Interaction::Command;

unit class Dusk::Interaction::CommandTree;

# Server-assigned fields never participate in a comparison or a payload.
my @SERVER-FIELDS = <id application_id guild_id version default_permission>;

# Fields Discord omits from a response when they hold their default value. A
# desired spec that states the default explicitly is still considered equal.
my %COMPARISON-DEFAULTS =
    required      => False,
    nsfw          => False,
    dm_permission => True,
    autocomplete  => False,
;

#| Parse the response of a Promise or use a plain value as-is. This keeps the
#| tree usable with both Dusk::Rest::Client and synchronous test doubles.
sub resolved($value) {
    $value ~~ Promise ?? await $value !! $value;
}

sub snake-case(Str $key --> Str) {
    $key.subst('-', '_', :g);
}

#| Normalize a command spec so builder output, snake_case hashes and
#| kebab-case hashes all compare the same way.
sub normalize-spec(%spec --> Hash) {
    my %out;
    for %spec.kv -> $key, $value {
        my $name = snake-case($key.Str);
        next if $name (elem) @SERVER-FIELDS;
        %out{$name} = $value;
    }

    %out<name> = %out<name>.Str if %out<name>:exists;
    %out<type> = (%out<type> // TYPE_CHAT_INPUT).Int;
    %out;
}

#| Discord identifies a command by name and type, not by name alone.
sub command-key(%spec --> Str) {
    (%spec<type> // TYPE_CHAT_INPUT).Int ~ ':' ~ %spec<name>.Str;
}

#| True when every field declared in C<$desired> matches C<$current>. Fields
#| Discord fills in by default (dm_permission, nsfw, context defaults) are
#| ignored unless the caller declared them, so a sync does not fight the API.
sub desired-subset-matches($current, $desired, Str $key = '' --> Bool) {
    return True unless $desired.defined;

    if $desired ~~ Associative {
        return False unless $current ~~ Associative;
        for $desired.keys -> $k {
            my $value = $desired{$k};
            next unless $value.defined;

            next if %COMPARISON-DEFAULTS{$k}:exists
                && %COMPARISON-DEFAULTS{$k} eqv $value
                && !($current{$k}:exists);

            return False unless desired-subset-matches($current{$k}, $value, $k.Str);
        }
        return True;
    }

    if $desired ~~ Positional {
        my @wanted = $desired.list;
        return True if !@wanted.elems
            && (!($current ~~ Positional) || !$current.elems);
        return False unless $current ~~ Positional;
        return False unless $current.elems == @wanted.elems;
        for ^@wanted.elems -> $index {
            return False unless desired-subset-matches($current[$index], @wanted[$index], $key);
        }
        return True;
    }

    return False unless $current.defined;
    return $current.Str eq $desired.Str if $key eq 'default_member_permissions';
    return so $current == so $desired
        if $desired ~~ Bool || $current ~~ Bool;
    return $current eq $desired if $desired ~~ Str && $current ~~ Str;
    return $current == $desired if $desired ~~ Numeric && $current ~~ Numeric;
    $current eq $desired;
}

#| The REST client (injected). Anything that answers C<request($route)> works.
has $.rest is required;

#| Application whose commands are managed.
has $.application-id is required;

#| When set, the tree manages this guild's commands instead of the global set.
has $.guild-id;

has $!endpoint = Dusk::Rest::Endpoint.new;
has %!commands;

#| Register or replace a command. Accepts a Dusk::Interaction::Command, a hash
#| spec, or named command attributes.
method add($command?, *%spec --> Dusk::Interaction::CommandTree) {
    my %raw;
    if $command.defined {
        %raw = $command ~~ Associative ?? $command.Hash !! self!command-hash($command);
    } elsif %spec.elems {
        %raw = %spec;
    } else {
        die 'add requires a command object or named command attributes';
    }

    my %normalized = normalize-spec(%raw);
    die 'a command requires a non-empty name'
        unless %normalized<name>:exists && %normalized<name>.Str.chars;

    %!commands{command-key(%normalized)} = %normalized;
    self;
}

#| Remove a command by object, hash, positional name or C<:name> and C<:type>.
#| Returns True when a command was removed.
method remove($command?, Str :$name, Int :$type = TYPE_CHAT_INPUT --> Bool) {
    my %raw;
    if $command ~~ Str {
        %raw = name => $command.Str, type => $type;
    } elsif $command.defined {
        %raw = $command ~~ Associative ?? $command.Hash !! self!command-hash($command);
    } elsif $name.defined {
        %raw = name => $name, type => $type;
    } else {
        die 'remove requires a command object, a positional name or :name';
    }

    my $key = command-key(normalize-spec(%raw));
    %!commands{$key}:delete.defined;
}

#| Desired commands as wire specs, ordered by type then name for stable
#| payloads.
method commands(--> List) {
    %!commands.keys.sort.map({ %!commands{$_}.clone }).List;
}

#| Fetch the commands currently registered in the selected scope. Returns a
#| Promise kept with the list of specs.
method current(--> Promise) {
    start {
        my $body = resolved($!rest.request(self!current-route));
        ($body ~~ Positional ?? $body.list !! ()).List;
    }
}

#| Compare a list of current command specs with the desired set. Returns the
#| C<added>, C<updated>, C<unchanged>, C<removed> and C<changed> keys described
#| in the module documentation.
method diff(@current --> Hash) {
    my %desired = %!commands;
    my %current;

    for @current -> $raw {
        my %spec = $raw ~~ Associative
            ?? normalize-spec($raw)
            !! normalize-spec(self!command-hash($raw));
        %current{command-key(%spec)} = %spec;
    }

    my (@added, @updated, @unchanged, @removed);

    for %desired.keys.sort -> $key {
        my %wanted = %desired{$key};
        if %current{$key}:exists {
            if desired-subset-matches(%current{$key}, %wanted) {
                @unchanged.push(%wanted);
            } else {
                @updated.push(%wanted);
            }
        } else {
            @added.push(%wanted);
        }
    }

    for %current.keys.sort -> $key {
        @removed.push(%current{$key}) unless %desired{$key}:exists;
    }

    my %diff =
        added     => @added.List,
        updated   => @updated.List,
        unchanged => @unchanged.List,
        removed   => @removed.List,
    ;
    %diff<changed> = so @added || @updated || @removed;
    %diff;
}

#| Fetch the current commands, compute the difference and bulk overwrite the
#| selected scope with the full desired array. The overwrite is skipped when
#| the diff reports no change. Returns a Promise kept with the diff.
method sync(--> Promise) {
    start {
        my @current = await self.current;
        my %diff = self.diff(@current);

        if %diff<changed> {
            resolved($!rest.request(self!bulk-route(self.commands)));
        }

        %diff;
    }
}

#| Remove every command from the selected scope by sending an empty array.
#| The local registry is emptied as well. Returns a Promise kept with the
#| response body.
method clear(--> Promise) {
    start {
        my $result = resolved($!rest.request(self!bulk-route(())));
        %!commands = %();
        $result;
    }
}

method !command-hash($command --> Hash) {
    return $command.to-hash.Hash if $command.can('to-hash');
    die "Unsupported command type: {$command.^name}";
}

method !current-route(--> Dusk::Rest::Route) {
    return $!endpoint.get-applications-guilds-commands(
        application-id => $!application-id.Str,
        guild-id       => $!guild-id.Str,
    ) if $!guild-id.defined;

    $!endpoint.get-applications-commands(
        application-id => $!application-id.Str,
    );
}

method !bulk-route(@commands --> Dusk::Rest::Route) {
    return $!endpoint.put-applications-guilds-commands-bulk(
        application-id => $!application-id.Str,
        guild-id       => $!guild-id.Str,
        commands       => @commands,
    ) if $!guild-id.defined;

    $!endpoint.put-applications-commands-bulk(
        application-id => $!application-id.Str,
        commands       => @commands,
    );
}
