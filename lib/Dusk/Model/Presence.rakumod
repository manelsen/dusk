use Dusk::Util::JSONTraits;
use Dusk::Model::User;
use Dusk::Model::Activity;

unit class Dusk::Model::Presence is export;

has      $.user; # Dusk::Model::User
has Str  $.guild-id = '';
has Str  $.status   = 'offline';
has      @.activities; # Dusk::Model::Activity
has      %.client-status;

method new(*%args) { self.bless(|%args) }

method from-json($data) { self.new(|jmap($data)) }

submethod TWEAK(:$user, :$activities) {
    if $user && $user ~~ Hash {
        $!user = User.from-json($user);
    }
    
    if $activities && $activities ~~ Positional {
        @!activities = $activities.map({ 
            $_ ~~ Activity ?? $_ !! Activity.from-json($_)
        });
    }
}
