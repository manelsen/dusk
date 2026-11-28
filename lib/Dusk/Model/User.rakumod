use v6.d;
use Dusk::Util::JSONTraits;

unit class Dusk::Model::User is export;

has Str  $.id            = '';
has Str  $.username      = '';
has Str  $.discriminator = '';
has      $.global-name;
has      $.avatar;
has      $.banner;
has      $.accent-color;
has      $.avatar-decoration-data;
has      $.collectibles;
has      $.primary-guild;
has      $.clan;
has      $.display-name-styles;
has      $.email;
has Str  $.locale        = '';
has Str  $.bio           = '';
has Int  $.flags         = 0;
has Int  $.public-flags  = 0;
has Int  $.premium-type  = 0;
has Bool $.bot           = False;
has Bool $.system        = False;
has Bool $.verified      = False;
has Bool $.mfa-enabled   = False;
has      %.extra;

method new(*%args) { self.bless(|%args) }

method from-json($data) { self.new(|jmap($data, :model(self))) }
