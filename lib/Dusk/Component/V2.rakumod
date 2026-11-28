=begin pod
=head1 Dusk::Component::V2

Builders for the Discord Components V2 message and modal layout: text
displays, separators, file displays, media galleries, containers, sections
with an accessory, labels, and the labeled modal inputs (text, select, file
upload, radio, and checkbox controls).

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
our constant COMP_MEDIA_GALLERY   is export = 12;
our constant COMP_FILE            is export = 13;
our constant COMP_SEPARATOR       is export = 14;
our constant COMP_CONTAINER       is export = 17;
our constant COMP_LABEL           is export = 18;
our constant COMP_FILE_UPLOAD     is export = 19;
our constant COMP_RADIO_GROUP     is export = 21;
our constant COMP_CHECKBOX_GROUP  is export = 22;
our constant COMP_CHECKBOX        is export = 23;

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
my constant MAX_MEDIA_ITEMS = 10;
my constant MAX_CHOICE_OPTIONS = 10;
my constant MAX_ACCENT_COLOR = 0xFFFFFF;

my constant CONTAINER_CHILD_TYPES = set(
    COMP_ACTION_ROW, COMP_TEXT_DISPLAY, COMP_SECTION,
    COMP_MEDIA_GALLERY, COMP_SEPARATOR, COMP_FILE,
);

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

sub check-choice-options(@options, Str $kind) {
    die "$kind options must be hashes"
        unless @options.all ~~ Hash;

    for @options -> $option {
        die "$kind option requires a label"
            unless $option<label> ~~ Str;
        die "$kind option requires a value"
            unless $option<value> ~~ Str;
        die "$kind option label is capped at 100 characters"
            if $option<label>.chars > 100;
        die "$kind option value is capped at 100 characters"
            if $option<value>.chars > 100;
        if $option<description>.defined {
            die "$kind option description must be a string"
                unless $option<description> ~~ Str;
            die "$kind option description is capped at 100 characters"
                if $option<description>.chars > 100;
        }
    }
}

sub build-choice-option(Str $value, Str $label, $description, $default --> Hash) {
    die 'choice option label is capped at 100 characters'
        if $label.chars > 100;
    die 'choice option value is capped at 100 characters'
        if $value.chars > 100;
    if $description.defined {
        die 'choice option description must be a string'
            unless $description ~~ Str;
        die 'choice option description is capped at 100 characters'
            if $description.chars > 100;
    }

    my %option = ( label => $label, value => $value );
    %option<description> = $description if $description.defined;
    %option<default>     = True if $default;
    %option;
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

method media-gallery-item(Str :$url!, Str :$description, Bool :$spoiler = False --> Hash) {
    die 'media gallery item url cannot be empty'
        unless $url.chars;
    die 'media gallery item description is capped at 1024 characters'
        if $description.defined && $description.chars > 1024;

    my %item = ( media => { url => $url } );
    %item<description> = $description if $description.defined;
    %item<spoiler>     = True if $spoiler;
    %item;
}

method media-gallery(:@items!, Int :$id --> Hash) {
    die 'a media gallery needs between one and ten items'
        unless 1 <= @items.elems <= MAX_MEDIA_ITEMS;
    die 'media gallery items must be hashes'
        unless @items.all ~~ Hash;

    for @items -> $item {
        die 'media gallery item requires a media object with a url'
            unless $item<media> ~~ Hash && $item<media><url> ~~ Str;
        die 'media gallery item url cannot be empty'
            unless $item<media><url>.chars;
        if $item<description>.defined {
            die 'media gallery item description must be a string'
                unless $item<description> ~~ Str;
            die 'media gallery item description is capped at 1024 characters'
                if $item<description>.chars > 1024;
        }
    }

    my %component = ( type => COMP_MEDIA_GALLERY, items => @items.Array );
    if $id.defined {
        check-id($id, 'media gallery id');
        %component<id> = $id;
    }
    %component;
}

method container(:@components!, Int :$accent-color, Bool :$spoiler = False, Int :$id --> Hash) {
    die 'a container needs between one and 40 child components'
        unless 1 <= @components.elems <= MAX_COMPONENTS;
    die 'container components must be hashes'
        unless @components.all ~~ Hash;

    for @components -> $child {
        die 'container only accepts action row, text display, section, media gallery, separator, and file components'
            unless $child<type> ~~ Int && CONTAINER_CHILD_TYPES{$child<type>};
    }
    die 'container accent_color must be an RGB integer between 0x000000 and 0xFFFFFF'
        if $accent-color.defined && !(0 <= $accent-color <= MAX_ACCENT_COLOR);

    my %component = (
        type       => COMP_CONTAINER,
        components => @components.Array,
    );
    %component<accent_color> = $accent-color if $accent-color.defined;
    %component<spoiler>      = True         if $spoiler;
    if $id.defined {
        check-id($id, 'container id');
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

method file-upload(Str :$custom-id!, Int :$min-values, Int :$max-values,
                   Bool :$required, Int :$id --> Hash) {
    check-custom-id($custom-id);
    die 'file upload min_values is 0 to 10'
        if $min-values.defined && !(0 <= $min-values <= 10);
    die 'file upload max_values is 0 to 10'
        if $max-values.defined && !(0 <= $max-values <= 10);

    my $effective-min = $min-values // 1;
    my $effective-max = $max-values // 1;
    die 'file upload min_values cannot exceed max_values'
        if $effective-min > $effective-max;

    my %component = (
        type      => COMP_FILE_UPLOAD,
        custom_id => $custom-id,
    );
    %component<min_values> = $min-values if $min-values.defined;
    %component<max_values> = $max-values if $max-values.defined;
    %component<required>   = ?$required  if $required.defined;
    if $id.defined {
        check-id($id, 'file upload id');
        %component<id> = $id;
    }
    %component;
}

method radio-option(Str :$value!, Str :$label!, Str :$description,
                    Bool :$default --> Hash) {
    build-choice-option($value, $label, $description, $default);
}

method radio-group(Str :$custom-id!, :@options!, Bool :$required, Int :$id --> Hash) {
    check-custom-id($custom-id);
    die 'a radio group needs between two and ten options'
        unless 2 <= @options.elems <= MAX_CHOICE_OPTIONS;
    check-choice-options(@options, 'radio group');

    my %component = (
        type      => COMP_RADIO_GROUP,
        custom_id => $custom-id,
        options   => @options.Array,
    );
    %component<required> = ?$required if $required.defined;
    if $id.defined {
        check-id($id, 'radio group id');
        %component<id> = $id;
    }
    %component;
}

method checkbox-option(Str :$value!, Str :$label!, Str :$description,
                       Bool :$default --> Hash) {
    build-choice-option($value, $label, $description, $default);
}

method checkbox-group(Str :$custom-id!, :@options!, Int :$min-values,
                      Int :$max-values, Bool :$required, Int :$id --> Hash) {
    check-custom-id($custom-id);
    die 'a checkbox group needs between one and ten options'
        unless 1 <= @options.elems <= MAX_CHOICE_OPTIONS;
    check-choice-options(@options, 'checkbox group');
    die 'checkbox group min_values is 0 to 10'
        if $min-values.defined && !(0 <= $min-values <= 10);
    die 'checkbox group max_values is 1 to 10'
        if $max-values.defined && !(1 <= $max-values <= 10);

    my $effective-min = $min-values // 1;
    my $effective-max = $max-values // @options.elems;
    die 'checkbox group min_values cannot exceed max_values'
        if $effective-min > $effective-max;
    die 'checkbox group with min_values 0 requires required => False'
        if $effective-min == 0 && !($required.defined && !$required);

    my %component = (
        type      => COMP_CHECKBOX_GROUP,
        custom_id => $custom-id,
        options   => @options.Array,
    );
    %component<min_values> = $min-values if $min-values.defined;
    %component<max_values> = $max-values if $max-values.defined;
    %component<required>   = ?$required  if $required.defined;
    if $id.defined {
        check-id($id, 'checkbox group id');
        %component<id> = $id;
    }
    %component;
}

method checkbox(Str :$custom-id!, Bool :$default, Int :$id --> Hash) {
    check-custom-id($custom-id);

    my %component = (
        type      => COMP_CHECKBOX,
        custom_id => $custom-id,
    );
    %component<default> = True if $default;
    if $id.defined {
        check-id($id, 'checkbox id');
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
