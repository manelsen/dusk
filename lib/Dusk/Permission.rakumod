use v6.d;
use Dusk::Enum;

# Effective permissions for a guild member.
#
# The resolver is pure: it only reads the models it receives. It never calls
# the REST client or the gateway.
#
# Deliberately not exported: callers need Dusk::Enum's Permission enum at the
# same time, and exporting this class would redeclare that enum name.
unit class Dusk::Permission;

has Int  $.bits          = 0;
has Bool $.owner         = False;
has Bool $.administrator = False;

my constant ALL-PERMISSIONS = [+|] Permission.enums.values;

# Discord serializes permission sets as decimal strings, but models may also
# carry numbers. Anything missing or malformed counts as "no bits".
sub bits-of($value --> Int) {
    return 0 without $value;
    return $value.Int if $value ~~ Numeric;

    my $text = $value.Str.trim;
    return 0 if $text eq '';
    my $parsed = try { $text.Int };
    return $parsed.defined ?? $parsed.Int !! 0;
}

sub id-of($object --> Str) {
    return '' without $object;
    return $object.Str if $object ~~ Str;
    return $object.Str if $object ~~ Numeric;

    my $id = $object.?id;
    return $id.defined ?? $id.Str !! '';
}

sub member-id($member --> Str) {
    return '' without $member;

    if $member ~~ Associative {
        my $user = $member<user>;
        return id-of($user) if $user.defined;
        my $id = $member<id>;
        return $id.defined ?? $id.Str !! '';
    }

    my $user = $member.?user;
    return id-of($user) if $user.defined;

    my $id = $member.?id;
    return $id.defined ?? $id.Str !! '';
}

sub kebap-to-camel(Str $text --> Str) {
    return $text unless $text ~~ /'-'/;
    $text.split('-').map({ .tc }).join;
}

sub permission-bit($permission --> Int) {
    return 0 without $permission;

    given $permission {
        when Str {
            my $text = $permission.trim;
            return 0 if $text eq '';
            return $text.Int if $text ~~ /^ '-'? \d+ $/;

            my $value = Permission.enums{$text};
            $value = Permission.enums{kebap-to-camel($text)} unless $value.defined;
            return $value.defined ?? $value.Int !! 0;
        }
        default {
            my $value = $permission.?Int;
            return $value.defined ?? $value.Int !! 0;
        }
    }
}

#| Resolve the effective permissions for C<$member> in C<$channel> of
#| C<$guild>. Pass C<:roles> to use an explicit guild role list instead of
#| C<$guild.roles>. A missing role list or overwrite list is empty.
method resolve($member, $channel, $guild, :$roles --> Dusk::Permission) {
    my $guild-id = id-of($guild);

    my @guild-roles = do {
        if $roles.defined {
            $roles ~~ Associative ?? $roles.values !! @($roles);
        } else {
            my $from-guild = $guild.?roles;
            $from-guild.defined && $from-guild ~~ Positional ?? @($from-guild) !! ();
        }
    };

    my $everyone = @guild-roles.first({
        ($guild-id ne '' && id-of($_) eq $guild-id)
            || (($_.?name // '') eq '@everyone')
    });
    my $everyone-id = $everyone.defined ?? id-of($everyone) !! $guild-id;

    my $member-roles = do {
        my $list = $member.?roles;
        $list.defined && $list ~~ Positional
            ?? @($list).map({ id-of($_) }).grep({ $_ ne '' }).Set
            !! Set.new;
    };

    # Recompute from @everyone and roles. The member's cached `permissions`
    # snapshot is intentionally ignored so the answer reflects the models given.
    my Int $bits = $everyone.defined ?? bits-of($everyone.?permissions) !! 0;

    for @guild-roles -> $role {
        my $role-id = id-of($role);
        next if $role-id eq '' || !$member-roles{$role-id};
        $bits +|= bits-of($role.?permissions);
    }

    my $member-id = member-id($member);
    my $owner-id  = $guild.?owner-id // '';
    my $is-owner  = $owner-id ne '' && $member-id ne '' && $owner-id eq $member-id;

    # Administrator and the guild owner bypass every overwrite.
    if $is-owner || ($bits +& Permission::Administrator) != 0 {
        return self.new(
            bits          => ALL-PERMISSIONS,
            owner         => $is-owner,
            administrator => True,
        );
    }

    my @overwrites = do {
        my $list = $channel.?permission-overwrites;
        $list.defined && $list ~~ Positional ?? @($list) !! ();
    };

    my Int $role-allow = 0;
    my Int $role-deny  = 0;
    my $member-overwrite;

    for @overwrites -> $overwrite {
        my $type = $overwrite.?type // -1;
        my $id   = id-of($overwrite);

        if $type == 0 {
            if $everyone-id ne '' && $id eq $everyone-id {
                # @everyone overwrites apply to the base permission set.
                $bits = ($bits +& +^bits-of($overwrite.?deny))
                      +| bits-of($overwrite.?allow);
            } elsif $member-roles{$id} {
                # Role overwrites are merged, then applied together.
                $role-allow +|= bits-of($overwrite.?allow);
                $role-deny  +|= bits-of($overwrite.?deny);
            }
        } elsif $type == 1 && $member-id ne '' && $id eq $member-id {
            # The member overwrite always applies last.
            $member-overwrite = $overwrite;
        }
    }

    $bits = ($bits +& +^$role-deny) +| $role-allow;

    if $member-overwrite.defined {
        $bits = ($bits +& +^bits-of($member-overwrite.?deny))
              +| bits-of($member-overwrite.?allow);
    }

    self.new(bits => $bits.Int);
}

#| Whether the resolved set includes a named permission from C<Dusk::Enum>.
#| Enum values, raw bit numbers and enum names are all accepted.
method can($permission --> Bool) {
    my Int $bit = permission-bit($permission);
    return False unless $bit > 0;
    return True if $!owner || $!administrator;
    ($!bits +& $bit) == $bit;
}

method Bool(--> Bool) {
    $!bits != 0;
}
