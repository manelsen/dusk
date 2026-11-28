use v6.d;
use Dusk::Util::JSONTraits;
use Dusk::Model::User;

unit class Dusk::Model::Member is export;

has $.user; # Dusk::Model::User
has Str $.nick = '';
has $.avatar;
has @.roles;
has Str $.joined-at = '';
has $.premium-since;
has Bool $.deaf = False;
has Bool $.mute = False;
has Int $.flags = 0;
has Bool $.pending = False;
has Str $.permissions = '';
has $.communication-disabled-until;
has $.banner;
has $.collectibles;
has $.display-name-styles;
has $.member-gaming-leaderboard-data;
has $.unusual-dm-activity-until;
has %.extra;

method new(*%args) { self.bless(|%args) }

method from-json($data) { self.new(|jmap($data, :model(self))) }

submethod TWEAK(:$user, :$roles) {
    @!roles = $roles.flat if $roles.defined;

    if $user && $user ~~ Hash {
        $!user = Dusk::Model::User.from-json($user);
    }
}
