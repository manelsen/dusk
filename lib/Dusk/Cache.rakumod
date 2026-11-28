=begin pod
=head1 Dusk::Cache

Agressive, high-performance in-memory cache for Discord objects.
Uses native Raku C<Lock> for thread-safety on state hashes, and a bounded C<LRU Array>
for high-volume events like messages to prevent Out-Of-Memory.
Invalidates and populates automatically via Gateway dispatch events.

=head2 Usage

    use Dusk::Cache;
    use Dusk::Gateway::Dispatcher;

    # By default, caches everything with max 10,000 messages.
    # You can disable specific caches to save memory:
    my $cache = Dusk::Cache.new(
        max-messages => 5000,
        disable      => <presences typing message-content>
    );

    $cache.listen($dispatcher);

    my $guild = $cache.get-guild('123456');

    # Members and roles live under their guild, so ids only need to be unique
    # inside one guild. The -for getters return hydrated models.
    my $member  = $cache.member-for('123456', '789');
    my $role    = $cache.role-for('123456', '456');
    my $channel = $cache.channel-for('123');

=end pod

use Dusk::Model::Guild;
use Dusk::Model::Channel;
use Dusk::Model::User;
use Dusk::Model::Message;
use Dusk::Model::Member;
use Dusk::Model::Role;

unit class Dusk::Cache;

has %!guilds;
has %!channels;
has %!users;
has %!members; # %!members{$guild-id}{$user-id} = member data
has %!roles;   # %!roles{$guild-id}{$role-id} = role data
has @!messages;
has %!message-index;

has Lock $!lock .= new;

has Int $.max-messages = 10_000;
has     @.disable;
has     %!disabled-lookup;
has     @!taps;
has     &.resync-handler;
has Int $.resync-count is rw = 0;

submethod TWEAK {
    %!disabled-lookup = @!disable.map: { $_ => True };
}

# --- Internal Core Setters (Lock Protected) ---

method put-guild(Str $id, %data) {
    return if %!disabled-lookup<guilds>;
    $!lock.protect: { %!guilds{$id} = %data }
}

method put-channel(Str $id, %data) {
    return if %!disabled-lookup<channels>;
    $!lock.protect: { %!channels{$id} = %data }
}

method put-user(Str $id, %data) {
    return if %!disabled-lookup<users>;
    $!lock.protect: { %!users{$id} = %data }
}

#| Insert or merge a guild member, keyed by guild and user id.
multi method put-member(Str $guild-id, Str $user-id, %data) {
    return if %!disabled-lookup<members>;
    $!lock.protect: {
        my %merged = %!members{$guild-id}{$user-id} // %();
        %merged{$_} = %data{$_} for %data.keys;
        %!members{$guild-id}{$user-id} = %merged;
    }
}

#| Variant for member payloads that carry the user id inside them.
multi method put-member(Str $guild-id, %data) {
    my $user-id = %data<user><id> // %data<user_id> // %data<id>;
    return unless $user-id.defined;
    self.put-member($guild-id, ~$user-id, %data);
}

#| Explicit update path; an update is a merge over the stored member.
multi method update-member(Str $guild-id, Str $user-id, %data) {
    self.put-member($guild-id, $user-id, %data);
}

multi method update-member(Str $guild-id, %data) {
    my $user-id = %data<user><id> // %data<user_id> // %data<id>;
    return unless $user-id.defined;
    self.put-member($guild-id, ~$user-id, %data);
}

#| Insert or merge a guild role, keyed by guild and role id.
multi method put-role(Str $guild-id, Str $role-id, %data) {
    return if %!disabled-lookup<roles>;
    $!lock.protect: {
        my %merged = %!roles{$guild-id}{$role-id} // %();
        %merged{$_} = %data{$_} for %data.keys;
        %!roles{$guild-id}{$role-id} = %merged;
    }
}

#| Variant for role payloads that carry the role id inside them.
multi method put-role(Str $guild-id, %data) {
    my $role-id = %data<role><id> // %data<id>;
    return unless $role-id.defined;
    self.put-role($guild-id, ~$role-id, %data);
}

#| Explicit update path; an update is a merge over the stored role.
multi method update-role(Str $guild-id, Str $role-id, %data) {
    self.put-role($guild-id, $role-id, %data);
}

multi method update-role(Str $guild-id, %data) {
    my $role-id = %data<role><id> // %data<id>;
    return unless $role-id.defined;
    self.put-role($guild-id, ~$role-id, %data);
}

method put-message(%data) {
    return if %!disabled-lookup<messages>;
    $!lock.protect: {
        my $id = %data<id>.defined ?? ~%data<id> !! Nil;
        if $id.defined && (%!message-index{$id}:exists) {
            # Updates can be partial; keep fields that the update omits.
            my %merged = @!messages[%!message-index{$id}];
            %merged{$_} = %data{$_} for %data.keys;
            @!messages[%!message-index{$id}] = %merged;
        } else {
            @!messages.push(%data);
            %!message-index{$id} = @!messages.end if $id.defined;
            while @!messages.elems > $!max-messages {
                my $evicted = @!messages.shift;
                %!message-index{~$evicted<id>}:delete if $evicted<id>.defined;
                self!reindex-messages;
            }
        }
    }
}

method remove-message(Str $id --> Bool) {
    $!lock.protect: {
        if (%!message-index{$id}:exists) {
            @!messages.splice(%!message-index{$id}, 1);
            self!reindex-messages;
            True;
        } else {
            False;
        }
    }
}

method remove-messages(@ids) {
    self.remove-message(~$_) for @ids;
}

method !reindex-messages() {
    %!message-index = ();
    for @!messages.kv -> $i, %message {
        %!message-index{~%message<id>} = $i if %message<id>.defined;
    }
}

# --- Query (Lock Protected) ---

method get-guild(Str $id --> Hash) {
    $!lock.protect: { %!guilds{$id} // %() }
}

method get-channel(Str $id --> Hash) {
    $!lock.protect: { %!channels{$id} // %() }
}

method get-user(Str $id --> Hash) {
    $!lock.protect: { %!users{$id} // %() }
}

method get-member(Str $guild-id, Str $user-id --> Hash) {
    $!lock.protect: {
        %!members{$guild-id}:exists
            ?? (%!members{$guild-id}{$user-id} // %())
            !! %()
    }
}

method get-role(Str $guild-id, Str $role-id --> Hash) {
    $!lock.protect: {
        %!roles{$guild-id}:exists
            ?? (%!roles{$guild-id}{$role-id} // %())
            !! %()
    }
}

method get-message(Str $id --> Hash) {
    $!lock.protect: {
        with %!message-index{$id} -> $index {
            @!messages[$index] // %()
        } else {
            %()
        }
    }
}

method guild-count(--> Int)   { $!lock.protect: { %!guilds.elems } }
method channel-count(--> Int) { $!lock.protect: { %!channels.elems } }
method user-count(--> Int)    { $!lock.protect: { %!users.elems } }
method message-count(--> Int) { $!lock.protect: { @!messages.elems } }

#| Count members in one guild, or in every guild when no id is given.
method member-count(Str $guild-id? --> Int) {
    $!lock.protect: {
        if $guild-id.defined {
            %!members{$guild-id}:exists ?? %!members{$guild-id}.elems !! 0
        } else {
            %!members.values.map(*.elems).sum
        }
    }
}

#| Count roles in one guild, or in every guild when no id is given.
method role-count(Str $guild-id? --> Int) {
    $!lock.protect: {
        if $guild-id.defined {
            %!roles{$guild-id}:exists ?? %!roles{$guild-id}.elems !! 0
        } else {
            %!roles.values.map(*.elems).sum
        }
    }
}

method all-guilds()   { $!lock.protect: { %!guilds.values.List } }
method all-channels() { $!lock.protect: { %!channels.values.List } }
method all-messages() { $!lock.protect: { @!messages.List } }

#| Raw member hashes for one guild, or for every guild when no id is given.
method all-members(Str $guild-id? --> List) {
    $!lock.protect: {
        if $guild-id.defined {
            %!members{$guild-id}:exists
                ?? %!members{$guild-id}.values.List
                !! ().List
        } else {
            %!members.values.map(*.values).flat.List
        }
    }
}

#| Raw role hashes for one guild, or for every guild when no id is given.
method all-roles(Str $guild-id? --> List) {
    $!lock.protect: {
        if $guild-id.defined {
            %!roles{$guild-id}:exists
                ?? %!roles{$guild-id}.values.List
                !! ().List
        } else {
            %!roles.values.map(*.values).flat.List
        }
    }
}

# --- Typed getters ---

method guild-for(Str $id --> Dusk::Model::Guild) {
    my %data = self.get-guild($id);
    return Nil unless %data.elems;
    Dusk::Model::Guild.from-json(%data);
}

multi method channel-for(Str $channel-id --> Dusk::Model::Channel) {
    my %data = self.get-channel($channel-id);
    return Nil unless %data.elems;
    Dusk::Model::Channel.from-json(%data);
}

#| Look up a channel inside a guild. A channel cached under another guild does
#| not match.
multi method channel-for(Str $guild-id, Str $channel-id --> Dusk::Model::Channel) {
    my %data = self.get-channel($channel-id);
    return Nil unless %data.elems;
    return Nil if %data<guild_id>.defined && ~%data<guild_id> ne $guild-id;
    Dusk::Model::Channel.from-json(%data);
}

method user-for(Str $id --> Dusk::Model::User) {
    my %data = self.get-user($id);
    return Nil unless %data.elems;
    Dusk::Model::User.from-json(%data);
}

method message-for(Str $id --> Dusk::Model::Message) {
    my %data = self.get-message($id);
    return Nil unless %data.elems;
    Dusk::Model::Message.from-json(%data);
}

multi method member-for(Str $guild-id, Str $user-id --> Dusk::Model::Member) {
    my %data = self.get-member($guild-id, $user-id);
    return Nil unless %data.elems;
    Dusk::Model::Member.from-json(%data);
}

#| Search every guild when only the user id is known.
multi method member-for(Str $user-id --> Dusk::Model::Member) {
    my %data;
    $!lock.protect: {
        for %!members.values -> %guild {
            if %guild{$user-id}:exists {
                %data = %guild{$user-id};
                last;
            }
        }
    }
    return Nil unless %data.elems;
    Dusk::Model::Member.from-json(%data);
}

multi method role-for(Str $guild-id, Str $role-id --> Dusk::Model::Role) {
    my %data = self.get-role($guild-id, $role-id);
    return Nil unless %data.elems;
    Dusk::Model::Role.from-json(%data);
}

#| Search every guild when only the role id is known.
multi method role-for(Str $role-id --> Dusk::Model::Role) {
    my %data;
    $!lock.protect: {
        for %!roles.values -> %guild {
            if %guild{$role-id}:exists {
                %data = %guild{$role-id};
                last;
            }
        }
    }
    return Nil unless %data.elems;
    Dusk::Model::Role.from-json(%data);
}

# --- Remove (Lock Protected) ---

method remove-guild(Str $id) {
    $!lock.protect: {
        %!members.DELETE-KEY($id);
        %!roles.DELETE-KEY($id);
        %!guilds.DELETE-KEY($id);
    }
}
method remove-channel(Str $id) { $!lock.protect: { %!channels.DELETE-KEY($id) } }
method remove-user(Str $id)    { $!lock.protect: { %!users.DELETE-KEY($id) } }

method remove-member(Str $guild-id, Str $user-id --> Bool) {
    $!lock.protect: {
        if (%!members{$guild-id}:exists) && (%!members{$guild-id}{$user-id}:exists) {
            %!members{$guild-id}.DELETE-KEY($user-id);
            %!members.DELETE-KEY($guild-id) unless %!members{$guild-id}.elems;
            True;
        } else {
            False;
        }
    }
}

method remove-role(Str $guild-id, Str $role-id --> Bool) {
    $!lock.protect: {
        if (%!roles{$guild-id}:exists) && (%!roles{$guild-id}{$role-id}:exists) {
            %!roles{$guild-id}.DELETE-KEY($role-id);
            %!roles.DELETE-KEY($guild-id) unless %!roles{$guild-id}.elems;
            True;
        } else {
            False;
        }
    }
}

# --- Gateway Integration ---

method listen($dispatcher) {
    @!taps.push: $dispatcher.on-guild-create.tap: -> $ev {
        my $raw = $ev.raw;
        self.put-guild(~$raw<id>, $raw);
        if $raw<channels> {
            self.put-channel(~$_<id>, $_) for $raw<channels>.list;
        }
        if $raw<members> {
            for $raw<members>.list.grep({ $_<user> }) -> %member {
                self.put-user(~%member<user><id>, %member<user>);
                self.put-member(~$raw<id>, ~%member<user><id>, %member);
            }
        }
        if $raw<roles> {
            for $raw<roles>.list.grep({ $_<id> }) -> %role {
                self.put-role(~$raw<id>, ~%role<id>, %role);
            }
        }
    };

    @!taps.push: $dispatcher.on-guild-delete.tap: -> $ev { self.remove-guild(~$ev.id) };
    @!taps.push: $dispatcher.on-guild-update.tap: -> $ev {
        my $raw = $ev.raw;
        self.put-guild(~$raw<id>, $raw);
    };
    
    @!taps.push: $dispatcher.on-channel-create.tap: -> $ev { self.put-channel(~$ev.channel.id, $ev.raw) };
    @!taps.push: $dispatcher.on-channel-update.tap: -> $ev { self.put-channel(~$ev.channel.id, $ev.raw) };
    @!taps.push: $dispatcher.on-channel-delete.tap: -> $ev { self.remove-channel(~$ev.channel.id) };

    # Threads are channels in the Gateway payload.
    @!taps.push: $dispatcher.on-thread-create.tap: -> $ev { self.put-channel(~$ev.raw<id>, $ev.raw) };
    @!taps.push: $dispatcher.on-thread-update.tap: -> $ev { self.put-channel(~$ev.raw<id>, $ev.raw) };
    @!taps.push: $dispatcher.on-thread-delete.tap: -> $ev { self.remove-channel(~$ev.id) };
    
    @!taps.push: $dispatcher.on-message-create.tap: -> $ev {
        self.put-message($ev.raw);
        my $a = $ev.raw<author>;
        self.put-user(~$a<id>, $a) if $a;
    };
    @!taps.push: $dispatcher.on-message-update.tap: -> $ev { self.put-message($ev.raw) };
    @!taps.push: $dispatcher.on-message-delete.tap: -> $ev { self.remove-message(~$ev.id) };
    @!taps.push: $dispatcher.on-message-delete-bulk.tap: -> $ev {
        self.remove-messages($ev.raw<ids>.list);
    };
    
    @!taps.push: $dispatcher.on-guild-member-add.tap: -> $ev {
        my $u = $ev.raw<user>;
        my $guild-id = $ev.raw<guild_id> // $ev.guild-id;
        if $u {
            self.put-user(~$u<id>, $u);
            self.put-member(~$guild-id, ~$u<id>, $ev.raw) if $guild-id.defined;
        }
    };
    @!taps.push: $dispatcher.on-guild-member-update.tap: -> $ev {
        my $u = $ev.raw<user>;
        my $guild-id = $ev.raw<guild_id> // $ev.guild-id;
        if $u {
            self.put-user(~$u<id>, $u);
            self.put-member(~$guild-id, ~$u<id>, $ev.raw) if $guild-id.defined;
        }
    };
    @!taps.push: $dispatcher.on-guild-member-remove.tap: -> $ev {
        my $u = $ev.raw<user>;
        my $guild-id = $ev.raw<guild_id> // $ev.guild-id;
        if $u {
            self.remove-member(~$guild-id, ~$u<id>) if $guild-id.defined;
            self.remove-user(~$u<id>);
        }
    };

    @!taps.push: $dispatcher.on-guild-role-create.tap: -> $ev {
        my $role = $ev.raw<role>;
        my $guild-id = $ev.raw<guild_id> // $ev.guild-id;
        self.put-role(~$guild-id, ~$role<id>, $role) if $role && $guild-id.defined;
    };
    @!taps.push: $dispatcher.on-guild-role-update.tap: -> $ev {
        my $role = $ev.raw<role>;
        my $guild-id = $ev.raw<guild_id> // $ev.guild-id;
        self.put-role(~$guild-id, ~$role<id>, $role) if $role && $guild-id.defined;
    };
    @!taps.push: $dispatcher.on-guild-role-delete.tap: -> $ev {
        my $guild-id = $ev.raw<guild_id> // $ev.guild-id;
        self.remove-role(~$guild-id, ~$ev.raw<role_id>) if $guild-id.defined;
    };

    # RESUME replays missed dispatches, but a long disconnect can still leave
    # stale state. Give callers a hook to reconcile through REST.
    @!taps.push: $dispatcher.on-resumed.tap: -> $ev { self.resync };
}

#| Registers a callback invoked after RESUMED so the owner can reconcile the
#| cache with REST or another source of truth.
method on-resync(&callback) {
    &!resync-handler = &callback;
}

#| Runs the resync hook. Called automatically when RESUMED arrives.
method resync() {
    $!resync-count++;
    &!resync-handler(self) if &!resync-handler;
    self;
}

method stop() {
    .close for @!taps;
    @!taps = [];
}

method clear() {
    $!lock.protect: {
        %!guilds   = ();
        %!channels = ();
        %!users    = ();
        %!members  = ();
        %!roles    = ();
        @!messages = [];
        %!message-index = ();
    }
}
