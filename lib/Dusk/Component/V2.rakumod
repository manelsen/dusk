=begin pod
=head1 Dusk::Component::V2

Builders for the Discord Components V2 message and modal layout: text
displays, separators, file displays, sections with an accessory, labels and
the labeled modal inputs.

Components V2 messages require the C<IS_COMPONENTS_V2> message flag
(C<1 E<lt>E<lt> 15>). The C<message> helper adds it for you. A V2 message may
only contain C<components>; C<content>, C<embeds>, C<poll> and C<sticker_ids>
must not be sent.

=head2 Usage

    use Dusk::Component::V2;

    my %message = Dusk::Component::V2.message(components => [
        Dusk::Component::V2.text-display('# Patch notes'),
        Dusk::Component::V2.separator(spacing => 2),
        Dusk::Component::V2.file(url => 'attachment://notes.zip'),
    ]);

    my %section = Dusk::Component::V2.section(
        components => [ Dusk::Component::V2.text-display('Play the new build') ],
        accessory  => Dusk::Component::V2.thumbnail(url => 'https://example.com/cover.webp'),
    );

Modal fields are wrapped in labels so the accessor text stays out of the
deprecated text input C<label> field:

    my %label = Dusk::Component::V2.label(
        label     => 'What did you like?',
        component => Dusk::Component::V2.text-input(
            custom-id => 'feedback',
            style     => INPUT_PARAGRAPH,
        ),
    );

=end pod

unit class Dusk::Component::V2;

# Component Types
our constant COMP_TEXT_INPUT      is export = 4;
our constant COMP_STRING_SELECT   is export = 3;
our constant COMP_ACTION_ROW      is export = 1;
our constant COMP_BUTTON          is export = 2;
our constant COMP_SECTION         is export = 9;
our constant COMP_TEXT_DISPLAY    is export = 10;
our constant COMP_THUMBNAIL       is export = 11;
our constant COMP_FILE            is export = 13;
our constant COMP_SEPARATOR       is export = 14;
our constant COMP_LABEL           is export = 18;

# Separator spacing
our constant SEPARATOR_SMALL is export = 1;
our constant SEPARATOR_LARGE is export = 2;

# Text Input Styles
our constant INPUT_SHORT     is export = 1;
our constant INPUT_PARAGRAPH is export = 2;

# Message flag that enables Components V2 (1 << 15)
our constant FLAG_IS_COMPONENTS_V2 is export = 32768;

my constant MAX_COMPONENTS = 40;
my constant MAX_SELECT_OPTIONS = 25;

sub check-id($id, Str $field) {
    die "$field must be an integer between 0 and 4294967295"
        unless $id ~~ Int && 0 <= $id <= 4294967295;
}

sub check-custom-id(Str $custom-id) {
    die 'custom_id must be 1 to 100 characters'
        unless 1 <= $custom-id.chars <= 100;
}

sub normalize-emoji($emoji) {
    return $emoji if $emoji ~~ Hash;
    { name => $emoji.Str };
}

method text-display(Str $content!, Int :$id --> Hash) {
    my %component = ( type => COMP_TEXT_DISPLAY, content => $content );
    if $id.defined {
        check-id($id, 'text display id');
        %component<id> = $id;
    }
    %component;
}

method separator(Bool :$divider = True, Int :$spacing = SEPARATOR_SMALL, Int :$id --> Hash) {
    die 'separator spacing is 1 (small) or 2 (large)'
        unless $spacing == SEPARATOR_SMALL || $spacing == SEPARATOR_LARGE;

    my %component = ( type => COMP_SEPARATOR, divider => ?$divider, spacing => $spacing );
    if $id.defined {
        check-id($id, 'separator id');
        %component<id> = $id;
    }
    %component;
}

method file(Str :$url!, Bool :$spoiler = False, Str :$name, Int :$size, Int :$id --> Hash) {
    die 'file media must use the attachment:// protocol'
        unless $url.starts-with('attachment://');

    my %component = ( type => COMP_FILE, file => { url => $url } );
    %component<spoiler> = True if $spoiler;
    %component<name>    = $name if $name.defined;
    %component<size>    = $size if $size.defined;
    if $id.defined {
        check-id($id, 'file id');
        %component<id> = $id;
    }
    %component;
}

method thumbnail(Str :$url!, Int :$id --> Hash) {
    my %component = ( type => COMP_THUMBNAIL, media => { url => $url } );
    if $id.defined {
        check-id($id, 'thumbnail id');
        %component<id> = $id;
    }
    %component;
}

method section(:@components!, :$accessory!, Int :$id --> Hash) {
    die 'section needs between one and three child components'
        unless 1 <= @components.elems <= 3;
    die 'section accessory must be a component hash'
        unless $accessory ~~ Hash;

    my %component = (
        type       => COMP_SECTION,
        components => @components.Array,
        accessory  => $accessory.Hash,
    );
    if $id.defined {
        check-id($id, 'section id');
        %component<id> = $id;
    }
    %component;
}

method label(Str :$label!, Str :$description, :$component!, Int :$id --> Hash) {
    die 'label text is capped at 45 characters'
        unless 1 <= $label.chars <= 45;
    die 'label description is capped at 100 characters'
        if $description.defined && $description.chars > 100;
    die 'label requires a child component'
        unless $component.defined;

    my %component = (
        type      => COMP_LABEL,
        label     => $label,
        component => $component ~~ Hash ?? $component.Hash !! $component,
    );
    %component<description> = $description if $description.defined;
    if $id.defined {
        check-id($id, 'label id');
        %component<id> = $id;
    }
    %component;
}

method text-input(Str :$custom-id!, Int :$style = INPUT_SHORT, Str :$placeholder,
                  Bool :$required, Int :$min-length, Int :$max-length, Str :$value,
                  Int :$id --> Hash) {
    check-custom-id($custom-id);
    die 'text input style is 1 (short) or 2 (paragraph)'
        unless $style == INPUT_SHORT || $style == INPUT_PARAGRAPH;
    die 'text input min_length is 0 to 4000'
        if $min-length.defined && !(0 <= $min-length <= 4000);
    die 'text input max_length is 1 to 4000'
        if $max-length.defined && !(1 <= $max-length <= 4000);
    die 'text input placeholder is capped at 100 characters'
        if $placeholder.defined && $placeholder.chars > 100;

    my %component = (
        type      => COMP_TEXT_INPUT,
        custom_id => $custom-id,
        style     => $style,
    );
    %component<min_length>  = $min-length  if $min-length.defined;
    %component<max_length>  = $max-length  if $max-length.defined;
    %component<placeholder> = $placeholder if $placeholder.defined;
    %component<value>       = $value       if $value.defined;
    %component<required>    = ?$required   if $required.defined;
    if $id.defined {
        check-id($id, 'text input id');
        %component<id> = $id;
    }
    %component;
}

method select-option(Str :$label!, Str :$value!, Str :$description, :$emoji,
                     Bool :$default, Int :$id --> Hash) {
    die 'select option label is capped at 100 characters'
        if $label.chars > 100;
    die 'select option value is capped at 100 characters'
        if $value.chars > 100;
    die 'select option description is capped at 100 characters'
        if $description.defined && $description.chars > 100;

    my %option = ( label => $label, value => $value );
    %option<description> = $description if $description.defined;
    %option<emoji>       = normalize-emoji($emoji) if $emoji.defined;
    %option<default>     = True if $default;
    if $id.defined {
        check-id($id, 'select option id');
        %option<id> = $id;
    }
    %option;
}

method string-select(Str :$custom-id!, :@options!, Str :$placeholder,
                     Int :$min-values, Int :$max-values, Bool :$required,
                     Bool :$disabled, Int :$id --> Hash) {
    check-custom-id($custom-id);
    die 'string select accepts at most 25 options'
        if @options.elems > MAX_SELECT_OPTIONS;
    die 'string select options must be hashes'
        unless @options.all ~~ Hash;
    die 'string select min_values is 0 to 25'
        if $min-values.defined && !(0 <= $min-values <= 25);
    die 'string select max_values is 1 to 25'
        if $max-values.defined && !(1 <= $max-values <= 25);
    die 'string select min_values cannot exceed max_values'
        if $min-values.defined && $max-values.defined && $min-values > $max-values;
    die 'string select placeholder is capped at 150 characters'
        if $placeholder.defined && $placeholder.chars > 150;

    my %component = (
        type      => COMP_STRING_SELECT,
        custom_id => $custom-id,
        options   => @options.Array,
    );
    %component<placeholder> = $placeholder if $placeholder.defined;
    %component<min_values>  = $min-values  if $min-values.defined;
    %component<max_values>  = $max-values  if $max-values.defined;
    %component<required>    = ?$required   if $required.defined;
    %component<disabled>    = True         if $disabled;
    if $id.defined {
        check-id($id, 'string select id');
        %component<id> = $id;
    }
    %component;
}

method action-row(:@components! --> Hash) {
    die 'action row needs between one and five components'
        unless 1 <= @components.elems <= 5;
    { type => COMP_ACTION_ROW, components => @components.Array };
}

method button(Str :$custom-id!, Str :$label, Int :$style = 1, :$emoji,
              Bool :$disabled = False, Int :$id --> Hash) {
    check-custom-id($custom-id);
    my %button = (
        type      => COMP_BUTTON,
        style     => $style,
        custom_id => $custom-id,
    );
    %button<label>    = $label if $label.defined;
    %button<emoji>    = normalize-emoji($emoji) if $emoji.defined;
    %button<disabled> = True if $disabled;
    if $id.defined {
        check-id($id, 'button id');
        %button<id> = $id;
    }
    %button;
}

method message(:@components! --> Hash) {
    die 'a V2 message needs between one and 40 components'
        unless 1 <= @components.elems <= MAX_COMPONENTS;

    {
        flags      => FLAG_IS_COMPONENTS_V2,
        components => @components.Array,
    };
}
