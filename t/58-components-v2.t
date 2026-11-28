use v6.d;
use Test;
use JSON::Fast;

use Dusk::Enum;
use Dusk::Component::V2;
use Dusk::Interaction::V2;

plan 6;

subtest 'ChannelType includes forum and media' => {
    is ChannelType::Forum.Int, 15, 'Forum channel type is 15';
    is ChannelType::Media.Int, 16, 'Media channel type is 16';
};

subtest 'Text display, separator and file serialize like the reference' => {
    is-deeply Dusk::Component::V2.text-display('# Hello'),
        { type => 10, content => '# Hello' },
        'text display is type 10 with content';

    is-deeply Dusk::Component::V2.text-display('body', id => 7),
        { type => 10, id => 7, content => 'body' },
        'text display keeps an optional id';

    is-deeply Dusk::Component::V2.separator,
        { type => 14, divider => True, spacing => 1 },
        'separator defaults to a small divider';

    is-deeply Dusk::Component::V2.separator(divider => False, spacing => 2),
        { type => 14, divider => False, spacing => 2 },
        'separator accepts divider and spacing';

    is-deeply Dusk::Component::V2.file(url => 'attachment://game.zip'),
        { type => 13, file => { url => 'attachment://game.zip' } },
        'file is type 13 with an attachment media item';

    is-deeply Dusk::Component::V2.file(url => 'attachment://manual.pdf', spoiler => True),
        { type => 13, file => { url => 'attachment://manual.pdf' }, spoiler => True },
        'file can be a spoiler';
};

subtest 'Section, accessory and the IS_COMPONENTS_V2 flag' => {
    my %section = Dusk::Component::V2.section(
        components => [
            Dusk::Component::V2.text-display('# Real Game v7.3'),
            Dusk::Component::V2.text-display('Hope you are excited!'),
        ],
        accessory => Dusk::Component::V2.thumbnail(url => 'https://example.com/preview.webp'),
    );

    is %section<type>, 9, 'section is type 9';
    is %section<components>.elems, 2, 'section keeps its text children';
    is %section<components>[0]<type>, 10, 'section children are text displays';
    is %section<accessory><type>, 11, 'section accessory is a thumbnail';
    is %section<accessory><media><url>, 'https://example.com/preview.webp',
        'thumbnail uses the unfurled media item url';

    is FLAG_IS_COMPONENTS_V2, 32768, 'IS_COMPONENTS_V2 is 1 << 15';

    my %message = Dusk::Component::V2.message(components => [ $(%section) ]);
    is %message<flags>, 32768, 'a V2 message carries the flag';
    is %message<components>.elems, 1, 'a V2 message carries components';
};

subtest 'Modal V2 labels inputs and select options' => {
    my %modal = Dusk::Interaction::V2.modal(
        custom-id => 'game_feedback_modal',
        title     => 'Game Feedback',
        components => [
            Dusk::Component::V2.label(
                label       => 'What did you find interesting?',
                description => 'Please give us as much detail as possible.',
                component   => Dusk::Component::V2.text-input(
                    custom-id  => 'game_feedback',
                    style      => INPUT_PARAGRAPH,
                    min-length => 100,
                    max-length => 4000,
                    placeholder => 'Write your feedback here...',
                    required    => True,
                ),
            ),
            Dusk::Component::V2.label(
                label     => 'Favorite bug?',
                component => Dusk::Component::V2.string-select(
                    custom-id   => 'favorite_bug',
                    placeholder => 'Pick one',
                    options     => [
                        Dusk::Component::V2.select-option(
                            label       => 'Ant',
                            value       => 'ant',
                            description => '(best option)',
                        ),
                        Dusk::Component::V2.select-option(
                            label => 'Butterfly',
                            value => 'butterfly',
                            emoji => { name => '🦋' },
                        ),
                    ],
                    min-values => 1,
                    max-values => 2,
                ),
            ),
        ],
    );

    is %modal<type>, 9, 'modal callback type is 9';
    is %modal<data><custom_id>, 'game_feedback_modal', 'modal keeps custom_id';
    is %modal<data><title>, 'Game Feedback', 'modal keeps its title';
    is %modal<data><components>.elems, 2, 'modal has one label per field';

    my %input-label = %modal<data><components>[0];
    is %input-label<type>, 18, 'first component is a label';
    is %input-label<label>, 'What did you find interesting?', 'label text is serialized';
    is %input-label<description>, 'Please give us as much detail as possible.',
        'label description is serialized';
    is %input-label<component><type>, 4, 'label wraps a text input';
    nok %input-label<component><label>:exists, 'V2 text input omits the deprecated label';
    is %input-label<component><style>, 2, 'text input keeps its paragraph style';
    is %input-label<component><min_length>, 100, 'text input keeps min_length';
    is %input-label<component><max_length>, 4000, 'text input keeps max_length';
    ok %input-label<component><required>, 'text input keeps required';

    my %select-label = %modal<data><components>[1];
    is %select-label<component><type>, 3, 'second label wraps a string select';
    is %select-label<component><options>.elems, 2, 'string select keeps its options';
    is %select-label<component><options>[0]<label>, 'Ant', 'select option keeps label';
    is %select-label<component><options>[0]<description>, '(best option)',
        'select option keeps description';
    is %select-label<component><options>[1]<emoji><name>, '🦋',
        'select option keeps the emoji object';
    is %select-label<component><max_values>, 2, 'string select keeps max_values';
};

subtest 'Payloads survive a JSON round trip' => {
    my @components = (
        Dusk::Component::V2.text-display('It is dangerous to go alone!'),
        Dusk::Component::V2.separator,
        Dusk::Component::V2.file(url => 'attachment://game.zip', spoiler => False),
        Dusk::Component::V2.section(
            components => [ $(Dusk::Component::V2.text-display('Take this.')) ],
            accessory  => Dusk::Component::V2.thumbnail(url => 'https://example.com/y.webp'),
        ),
    );

    my %message = Dusk::Component::V2.message(components => @components);
    is-deeply from-json(to-json(%message)), %message,
        'V2 message round trips through JSON';

    my %modal = Dusk::Interaction::V2.modal(
        custom-id  => 'round_trip',
        title      => 'Round Trip',
        components => [
            Dusk::Component::V2.label(
                label     => 'Name',
                component => Dusk::Component::V2.text-input(
                    custom-id => 'name',
                    style     => INPUT_SHORT,
                ),
            ),
        ],
    );
    is-deeply from-json(to-json(%modal)), %modal,
        'modal round trips through JSON';
};

subtest 'Builders reject documented invalid shapes' => {
    dies-ok { Dusk::Component::V2.separator(spacing => 3) },
        'separator spacing is 1 or 2';

    dies-ok { Dusk::Component::V2.file(url => 'https://example.com/file.zip') },
        'file only accepts attachment:// media';

    dies-ok {
        Dusk::Component::V2.section(
            components => [],
            accessory  => Dusk::Component::V2.thumbnail(url => 'https://example.com/x.webp'),
        );
    }, 'section needs at least one child';

    dies-ok {
        Dusk::Component::V2.section(
            components => (1..4).map({ Dusk::Component::V2.text-display("line $_") }),
            accessory  => Dusk::Component::V2.thumbnail(url => 'https://example.com/x.webp'),
        );
    }, 'section accepts at most three children';

    dies-ok { Dusk::Component::V2.label(label => 'No component') },
        'label requires a component';

    dies-ok {
        Dusk::Component::V2.label(
            label     => 'x' x 46,
            component => Dusk::Component::V2.text-input(custom-id => 'x', style => INPUT_SHORT),
        );
    }, 'label text is capped at 45 characters';

    dies-ok {
        Dusk::Interaction::V2.modal(custom-id => 'empty', title => 'Empty', components => []);
    }, 'modal needs between one and five components';
};
