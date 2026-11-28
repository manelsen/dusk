=begin pod
=head1 Dusk::Interaction::V2

Builders for the Components V2 interaction callbacks. Modals use the same
label and input components as Components V2 messages, but the callback type
is C<MODAL> (9) and the payload lives under C<data>.

=head2 Usage

    use Dusk::Interaction::V2;
    use Dusk::Component::V2;

    my %modal = Dusk::Interaction::V2.modal(
        custom-id => 'feedback_modal',
        title     => 'Feedback',
        components => [
            Dusk::Component::V2.label(
                label     => 'What did you think?',
                component => Dusk::Component::V2.text-input(
                    custom-id => 'thoughts',
                    style     => INPUT_PARAGRAPH,
                ),
            ),
        ],
    );

A V2 modal carries between one and five top-level components. Select
components belong inside a label in the same way.

=end pod

unit class Dusk::Interaction::V2;

# Interaction callback types
our constant CALLBACK_MODAL is export = 9;

my constant MAX_MODAL_COMPONENTS = 5;

method modal(Str :$custom-id!, Str :$title!, :@components! --> Hash) {
    die 'modal custom_id must be 1 to 100 characters'
        unless 1 <= $custom-id.chars <= 100;
    die 'modal title is capped at 45 characters'
        unless 1 <= $title.chars <= 45;
    die 'a modal needs between one and five components'
        unless 1 <= @components.elems <= MAX_MODAL_COMPONENTS;
    die 'modal components must be hashes'
        unless @components.all ~~ Hash;

    {
        type => CALLBACK_MODAL,
        data => {
            custom_id  => $custom-id,
            title      => $title,
            components => @components.Array,
        },
    };
}
