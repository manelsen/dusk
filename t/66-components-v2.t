use v6.d;
use Test;
use JSON::Fast;

use Dusk::Component::V2;
use Dusk::Interaction::V2;

plan 7;

subtest 'Container groups children and keeps its accent and spoiler options' => {
    my %container = Dusk::Component::V2.container(
        accent-color => 703487,
        components   => [
            $(Dusk::Component::V2.text-display('# You have encountered a wild coyote!')),
            $(Dusk::Component::V2.media-gallery(
                items => [
                    Dusk::Component::V2.media-gallery-item(
                        url => 'https://example.com/coyote.webp',
                    ),
                ],
            )),
            $(Dusk::Component::V2.separator),
            $(Dusk::Component::V2.action-row(
                components => [
                    Dusk::Component::V2.button(custom-id => 'pet_coyote', label => 'Pet it!'),
                ],
            )),
        ],
    );

    is %container<type>, 17, 'container is type 17';
    is %container<accent_color>, 703487, 'container keeps accent_color';
    nok %container<spoiler>:exists, 'container omits spoiler by default';
    is %container<components>.elems, 4, 'container keeps every child';
    is %container<components>[0]<type>, 10, 'text display is allowed inside a container';
    is %container<components>[1]<type>, 12, 'media gallery is allowed inside a container';
    is %container<components>[2]<type>, 14, 'separator is allowed inside a container';
    is %container<components>[3]<type>, 1, 'action row is allowed inside a container';

    my %spoiler = Dusk::Component::V2.container(
        components => [ $(Dusk::Component::V2.text-display('Hidden')) ],
        spoiler    => True,
    );
    ok %spoiler<spoiler>, 'container can be a spoiler';
    nok %spoiler<accent_color>:exists, 'accent_color is optional';
};

subtest 'Media Gallery serializes one to ten media items' => {
    my %gallery = Dusk::Component::V2.media-gallery(
        items => [
            Dusk::Component::V2.media-gallery-item(
                url         => 'https://example.com/webcam1.webp',
                description => 'An aerial view of the industrial complex.',
            ),
            Dusk::Component::V2.media-gallery-item(
                url     => 'attachment://webcam2.webp',
                spoiler => True,
            ),
        ],
    );

    is %gallery<type>, 12, 'media gallery is type 12';
    is %gallery<items>.elems, 2, 'media gallery keeps its items';
    is %gallery<items>[0]<media><url>, 'https://example.com/webcam1.webp',
        'media gallery item uses an unfurled media item';
    is %gallery<items>[0]<description>, 'An aerial view of the industrial complex.',
        'media gallery item keeps its description';
    nok %gallery<items>[0]<spoiler>:exists, 'media gallery item omits spoiler by default';
    ok %gallery<items>[1]<spoiler>, 'media gallery item can be a spoiler';
    is %gallery<items>[1]<media><url>, 'attachment://webcam2.webp',
        'media gallery accepts attachment references';

    my %with-id = Dusk::Component::V2.media-gallery(
        id    => 9,
        items => [ $(Dusk::Component::V2.media-gallery-item(url => 'attachment://a.png')) ],
    );
    is %with-id<id>, 9, 'media gallery keeps an optional id';
};

subtest 'File Upload is built inside a Label in a V2 modal' => {
    my %modal = Dusk::Interaction::V2.modal(
        custom-id  => 'bug_submit_modal',
        title      => 'Bug Submission',
        components => [
            Dusk::Component::V2.label(
                label       => 'File Upload',
                description => 'Please upload a screenshot that shows the bug.',
                component   => Dusk::Component::V2.file-upload(
                    custom-id  => 'file_upload',
                    min-values => 1,
                    max-values => 10,
                    required   => True,
                ),
            ),
        ],
    );

    is %modal<type>, 9, 'modal callback type is 9';
    my %label = %modal<data><components>[0];
    is %label<type>, 18, 'file upload is wrapped in a label';
    is %label<label>, 'File Upload', 'label text is serialized';
    is %label<component><type>, 19, 'file upload is type 19';
    is %label<component><custom_id>, 'file_upload', 'file upload keeps custom_id';
    is %label<component><min_values>, 1, 'file upload keeps min_values';
    is %label<component><max_values>, 10, 'file upload keeps max_values';
    ok %label<component><required>, 'file upload keeps required';

    my %defaults = Dusk::Component::V2.file-upload(custom-id => 'attachment');
    is-deeply %defaults, { type => 19, custom_id => 'attachment' },
        'file upload only serializes the fields it was given';
};

subtest 'Radio Group uses the documented type and option shape' => {
    my %radio = Dusk::Component::V2.radio-group(
        custom-id => 'class_radio',
        required  => True,
        options   => [
            Dusk::Component::V2.radio-option(
                value       => 'warrior',
                label       => 'Warrior',
                description => 'Strong and brave',
                default     => True,
            ),
            Dusk::Component::V2.radio-option(value => 'rogue', label => 'Rogue'),
        ],
    );

    is %radio<type>, 21, 'radio group is type 21';
    is %radio<custom_id>, 'class_radio', 'radio group keeps custom_id';
    is %radio<options>.elems, 2, 'radio group keeps its options';
    is %radio<options>[0]<value>, 'warrior', 'radio option keeps value';
    is %radio<options>[0]<label>, 'Warrior', 'radio option keeps label';
    is %radio<options>[0]<description>, 'Strong and brave',
        'radio option keeps description';
    ok %radio<options>[0]<default>, 'radio option can be selected by default';
    ok %radio<required>, 'radio group keeps required';

    my %optional = Dusk::Component::V2.radio-group(
        custom-id => 'optional_radio',
        options   => [
            Dusk::Component::V2.radio-option(value => 'a', label => 'A'),
            Dusk::Component::V2.radio-option(value => 'b', label => 'B'),
        ],
    );
    nok %optional<required>:exists, 'radio group leaves the default to the API';
};

subtest 'Checkbox Group and Checkbox use the documented types' => {
    my %group = Dusk::Component::V2.checkbox-group(
        custom-id  => 'event_checkbox',
        min-values => 0,
        max-values => 2,
        required   => False,
        options    => [
            Dusk::Component::V2.checkbox-option(value => 'march-4', label => 'March 4th'),
            Dusk::Component::V2.checkbox-option(
                value       => 'march-7',
                label       => 'March 7th',
                description => 'I know this is a Saturday.',
                default     => True,
            ),
        ],
    );

    is %group<type>, 22, 'checkbox group is type 22';
    is %group<custom_id>, 'event_checkbox', 'checkbox group keeps custom_id';
    is %group<min_values>, 0, 'checkbox group keeps min_values';
    is %group<max_values>, 2, 'checkbox group keeps max_values';
    ok %group<required>:exists, 'checkbox group serializes an explicit required';
    nok %group<required>, 'checkbox group can be optional';
    is %group<options>[1]<description>, 'I know this is a Saturday.',
        'checkbox option keeps description';
    ok %group<options>[1]<default>, 'checkbox option can be selected by default';

    my %checkbox = Dusk::Component::V2.checkbox(custom-id => 'like_checkbox', default => True);
    is %checkbox<type>, 23, 'checkbox is type 23';
    is %checkbox<custom_id>, 'like_checkbox', 'checkbox keeps custom_id';
    ok %checkbox<default>, 'checkbox can be checked by default';

    my %plain = Dusk::Component::V2.checkbox(custom-id => 'plain_checkbox');
    is-deeply %plain, { type => 23, custom_id => 'plain_checkbox' },
        'checkbox only serializes the fields it was given';
};

subtest 'V2 messages keep the IS_COMPONENTS_V2 flag with the new builders' => {
    my %message = Dusk::Component::V2.message(
        components => [
            $(Dusk::Component::V2.container(
                components => [
                    $(Dusk::Component::V2.text-display('Gallery')),
                    $(Dusk::Component::V2.media-gallery(
                        items => [ $(Dusk::Component::V2.media-gallery-item(url => 'attachment://a.png')) ],
                    )),
                ],
            )),
        ],
    );

    is %message<flags>, 32768, 'message keeps the IS_COMPONENTS_V2 flag';
    is %message<components>[0]<type>, 17, 'message carries the container';
    is-deeply from-json(to-json(%message)), %message,
        'new components round trip through JSON';
};

subtest 'Invalid shapes fail at build time' => {
    throws-like {
        Dusk::Component::V2.container(components => []);
    }, Exception, message => /container\s+needs\s+between\s+one\s+and\s+40/,
        'an empty container fails with a message that names the problem';

    dies-ok {
        Dusk::Component::V2.container(
            components => [
                $(Dusk::Component::V2.text-input(custom-id => 'not_message', style => INPUT_SHORT)),
            ],
        );
    }, 'container rejects components that cannot be its children';

    dies-ok {
        Dusk::Component::V2.container(
            components   => [ $(Dusk::Component::V2.text-display('x')) ],
            accent-color => 0x1000000,
        );
    }, 'accent color is limited to RGB';

    dies-ok {
        Dusk::Component::V2.media-gallery(items => []);
    }, 'media gallery needs at least one item';

    dies-ok {
        Dusk::Component::V2.media-gallery(
            items => (1..11).map({
                Dusk::Component::V2.media-gallery-item(url => "attachment://image$_.png")
            }),
        );
    }, 'media gallery accepts at most ten items';

    dies-ok {
        Dusk::Component::V2.media-gallery(items => [ $({ description => 'No media' }) ]);
    }, 'media gallery items need a media url';

    dies-ok {
        Dusk::Component::V2.media-gallery-item(url => '');
    }, 'media gallery item url cannot be empty';

    dies-ok {
        Dusk::Component::V2.file-upload(custom-id => '');
    }, 'file upload custom_id cannot be empty';

    dies-ok {
        Dusk::Component::V2.file-upload(custom-id => 'file', min-values => 11);
    }, 'file upload min_values is limited to ten';

    dies-ok {
        Dusk::Component::V2.file-upload(custom-id => 'file', min-values => 3, max-values => 2);
    }, 'file upload min_values cannot exceed max_values';

    dies-ok {
        Dusk::Component::V2.radio-group(
            custom-id => 'radio',
            options   => [ $(Dusk::Component::V2.radio-option(value => 'only', label => 'Only')) ],
        );
    }, 'radio group needs at least two options';

    dies-ok {
        Dusk::Component::V2.radio-group(
            custom-id => 'radio',
            options   => [
                Dusk::Component::V2.radio-option(value => 'a', label => 'A'),
                { label => 'Missing value' },
            ],
        );
    }, 'radio options need both a value and a label';

    dies-ok {
        Dusk::Component::V2.checkbox-group(custom-id => 'group', options => []);
    }, 'checkbox group needs at least one option';

    dies-ok {
        Dusk::Component::V2.checkbox-group(
            custom-id => 'group',
            min-values => 0,
            required   => True,
            options    => [
                $(Dusk::Component::V2.checkbox-option(value => 'a', label => 'A')),
            ],
        );
    }, 'checkbox group with min_values 0 cannot be required';

    dies-ok {
        Dusk::Component::V2.checkbox-group(
            custom-id  => 'group',
            min-values => 3,
            max-values => 2,
            options    => [
                $(Dusk::Component::V2.checkbox-option(value => 'a', label => 'A')),
            ],
        );
    }, 'checkbox group min_values cannot exceed max_values';

    dies-ok {
        Dusk::Component::V2.checkbox(custom-id => '');
    }, 'checkbox custom_id cannot be empty';
};
