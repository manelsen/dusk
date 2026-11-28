use v6.d;
use Dusk::Util::JSONTraits;

unit class Dusk::Model::Component is export;

has $.type is required;
has $.style;
has $.label;
has %.emoji;
has $.custom-id;
has $.url;
has $.disabled;
has Dusk::Model::Component @.components;
has %.extra;

method new(*%args) {
    my @components = (%args<components> // []).map({
        $_ ~~ Dusk::Model::Component ?? $_ !! Dusk::Model::Component.from-json($_)
    });

    self.bless(
        type       => (%args<type> // 1).Int,
        style      => (%args<style> // 0).Int,
        label      => %args<label> // '',
        emoji      => %args<emoji> // {},
        custom-id  => %args<custom-id> // %args<custom_id> // '',
        url        => %args<url> // '',
        disabled   => ?%args<disabled>,
        components => @components,
        extra      => %args<extra> // {},
    )
}

method from-json($data) { self.new(|jmap($data, :model(self))) }
