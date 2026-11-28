use v6.d;
use Dusk::Util::JSONTraits;

unit class Dusk::Model::Embed is export;

has $.title;
has $.type;
has $.description;
has $.url;
has $.timestamp;
has $.color;
has %.footer;
has %.image;
has %.thumbnail;
has %.video;
has %.provider;
has %.author;
has @.fields;
has %.extra;

method new(*%args) {
    my @fields = @(%args<fields> // []).flat;

    self.bless(
        title       => %args<title> // '',
        type        => %args<type> // 'rich',
        description => %args<description> // '',
        url         => %args<url> // '',
        timestamp   => %args<timestamp> // '',
        color       => (%args<color> // 0) ~~ Str ?? :16(%args<color>) !! (%args<color> // 0).Int,
        footer      => %args<footer> // {},
        image       => %args<image> // {},
        thumbnail   => %args<thumbnail> // {},
        video       => %args<video> // {},
        provider    => %args<provider> // {},
        author      => %args<author> // {},
        fields      => @fields,
        extra       => %args<extra> // {},
    )
}

method from-json($data) { self.new(|jmap($data, :model(self))) }

submethod TWEAK(:$fields) {
    @!fields = $fields ~~ Positional ?? @($fields) !! ($fields,) if $fields.defined;
}
