use v6.d;
use Dusk::Util::JSONTraits;

unit class Dusk::Model::Attachment is export;

has $.id           is required;
has $.filename     is required;
has $.title;
has $.description;
has $.content-type;
has $.size;
has $.url;
has $.proxy-url;
has $.height;
has $.width;
has $.ephemeral;
has $.duration-secs;
has $.waveform;
has $.flags;
has $.clip-created-at;
has $.clip-participants;
has %.extra;

method new(*%args) {
    self.bless(
        id           => ~(%args<id> // ''),
        filename     => ~(%args<filename> // ''),
        title        => %args<title> // '',
        description  => %args<description> // '',
        content-type => %args<content-type> // %args<content_type> // '',
        size         => (%args<size> // 0).Int,
        url          => %args<url> // '',
        proxy-url    => %args<proxy-url> // %args<proxy_url> // '',
        height       => (%args<height> // Int),
        width        => (%args<width> // Int),
        ephemeral    => ?%args<ephemeral>,
        duration-secs => %args<duration-secs> // %args<duration_secs>,
        waveform     => %args<waveform>,
        flags        => %args<flags>,
        clip-created-at => %args<clip-created-at> // %args<clip_created_at>,
        clip-participants => %args<clip-participants> // %args<clip_participants>,
        extra        => %args<extra> // {},
    )
}

method from-json($data) { self.new(|jmap($data, :model(self))) }
