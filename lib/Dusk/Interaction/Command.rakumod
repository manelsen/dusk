=begin pod
=head1 Dusk::Interaction::Command

Builder for Discord Application Commands (slash commands, user context menus
and message context menus).

=head2 Usage

    use Dusk::Interaction::Command;

    my $cmd = Dusk::Interaction::Command.new(
        name        => 'greet',
        description => 'Say hello to someone',
        contexts    => [0, 1],
    ).add-option(
        name        => 'user',
        description => 'Who to greet',
        type        => OPTION_USER,
        required    => True,
    ).add-option(
        name        => 'message',
        description => 'Custom greeting',
        type        => OPTION_STRING,
    );

    # Register via REST
    my $route = Dusk::Rest::Endpoint.post-applications-commands(
        application-id => $app-id,
        body => $cmd.to-hash,
    );

Context menu commands must not carry a C<description>; use C<user-menu> or
C<message-menu>, or pass C<type> explicitly.

    my $menu = Dusk::Interaction::Command.user-menu(name => 'Inspect User');

Subcommand groups support arbitrary nesting through the C<sub-command>,
C<sub-command-group> and C<option> helpers:

    my $admin = Dusk::Interaction::Command.new(
        name        => 'admin',
        description => 'Admin tools',
    ).add-sub-command-group(
        name        => 'config',
        description => 'Configure the bot',
        options     => [
            Dusk::Interaction::Command.sub-command(
                name        => 'set',
                description => 'Set a value',
                options     => [
                    Dusk::Interaction::Command.option(
                        name        => 'key',
                        description => 'Key to set',
                        required    => True,
                    ),
                ],
            ),
        ],
    );

Raku flattens hashes used directly inside array literals. Itemize generated
specs with C<$()> when storing them in a variable array, for example
C<options =E<gt> [ $(%set), $(%show) ]>.

=end pod

unit class Dusk::Interaction::Command;

# Application Command Types
our constant TYPE_CHAT_INPUT is export = 1;
our constant TYPE_USER       is export = 2;
our constant TYPE_MESSAGE    is export = 3;

# Option Types
our constant OPTION_SUB_COMMAND       is export = 1;
our constant OPTION_SUB_COMMAND_GROUP is export = 2;
our constant OPTION_STRING            is export = 3;
our constant OPTION_INTEGER           is export = 4;
our constant OPTION_BOOLEAN           is export = 5;
our constant OPTION_USER              is export = 6;
our constant OPTION_CHANNEL           is export = 7;
our constant OPTION_ROLE              is export = 8;
our constant OPTION_MENTIONABLE       is export = 9;
our constant OPTION_NUMBER            is export = 10;
our constant OPTION_ATTACHMENT        is export = 11;

has Str $.name        is required;
has Str $.description;
has Int $.type = TYPE_CHAT_INPUT;
has     @.options;
has     @.contexts;
has     @.integration-types;
has     $.default-member-permissions;

method add-option(Str :$name!, Str :$description = '', Int :$type = OPTION_STRING,
                  Bool :$required = False, :@choices, :@options,
                  Bool :$autocomplete = False --> Dusk::Interaction::Command) {
    my %opt = (
        name        => $name,
        description => $description,
        type        => $type,
        required    => $required,
    );
    %opt<choices>      = @choices.Array      if @choices;
    %opt<options>      = @options.Array      if @options;
    %opt<autocomplete> = True                if $autocomplete;
    @!options.push(%opt);
    self;
}

method add-sub-command(Str :$name!, Str :$description = '', :@options
                       --> Dusk::Interaction::Command) {
    @!options.push(self.sub-command(:$name, :$description, :@options));
    self;
}

method add-sub-command-group(Str :$name!, Str :$description = '', :@options
                             --> Dusk::Interaction::Command) {
    @!options.push(self.sub-command-group(:$name, :$description, :@options));
    self;
}

# Standalone option specs, usable inside subcommand groups and options.
method option(Str :$name!, Str :$description = '', Int :$type = OPTION_STRING,
              Bool :$required, :@choices, :@options,
              Bool :$autocomplete = False --> Hash) {
    my %opt = (
        name        => $name,
        description => $description,
        type        => $type,
    );
    %opt<required>     = $required           if $required.defined;
    %opt<choices>      = @choices.Array      if @choices;
    %opt<options>      = @options.Array      if @options;
    %opt<autocomplete> = True                if $autocomplete;
    %opt;
}

method sub-command(Str :$name!, Str :$description = '', :@options --> Hash) {
    my %opt = (
        name        => $name,
        description => $description,
        type        => OPTION_SUB_COMMAND,
    );
    %opt<options> = @options.Array if @options;
    %opt;
}

method sub-command-group(Str :$name!, Str :$description = '', :@options --> Hash) {
    my %opt = (
        name        => $name,
        description => $description,
        type        => OPTION_SUB_COMMAND_GROUP,
    );
    %opt<options> = @options.Array if @options;
    %opt;
}

# Context menus never carry a description.
method user-menu(Str :$name!, :@contexts, :@integration-types,
                 :$default-member-permissions --> Dusk::Interaction::Command) {
    self.new(
        :$name,
        :type(TYPE_USER),
        :@contexts,
        :@integration-types,
        :$default-member-permissions,
    );
}

method message-menu(Str :$name!, :@contexts, :@integration-types,
                    :$default-member-permissions --> Dusk::Interaction::Command) {
    self.new(
        :$name,
        :type(TYPE_MESSAGE),
        :@contexts,
        :@integration-types,
        :$default-member-permissions,
    );
}

method to-hash(--> Hash) {
    die "Chat input command '$!name' requires a description"
        if $!type == TYPE_CHAT_INPUT && !$!description.defined;

    my %h = (
        name => $!name,
        type => $!type,
    );
    %h<description> = $!description if $!type == TYPE_CHAT_INPUT;
    %h<options>     = @!options.Array if @!options;
    %h<contexts>    = @!contexts.Array if @!contexts;
    %h<integration_types> = @!integration-types.Array if @!integration-types;
    %h<default_member_permissions> = $!default-member-permissions.Str
        if $!default-member-permissions.defined;
    %h;
}
