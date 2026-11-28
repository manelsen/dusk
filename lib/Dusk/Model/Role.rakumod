use v6.d;
use Dusk::Util::JSONTraits;

unit class Dusk::Model::Role is export;

has Str  $.id           = '';
has Str  $.name         = '';
has Int  $.color        = 0;
has Bool $.hoist       = False;
has Str  $.icon         = '';
has Str  $.unicode-emoji = '';
has Str  $.description  = '';
has Int  $.position     = 0;
has Str  $.permissions  = '0';
has Int  $.flags        = 0;
has Bool $.managed     = False;
has Bool $.mentionable = False;
has      %.colors;
has      %.tags;
has      %.extra;

method new(*%args) { self.bless(|%args) }

method from-json($data) { self.new(|jmap($data, :model(self))) }
