use v6.d;
use Dusk::Util::JSONTraits;
use Dusk::Model::Member;
use Dusk::Model::InteractionData;
use Dusk::Model::User;
use Dusk::Model::Message;

unit class Dusk::Model::Interaction is export;

has Str $.id             = '';
has Str $.application-id = '';
has Int $.type           = 0;
has     $.data; # Dusk::Model::InteractionData
has Str $.guild-id       = '';
has Str $.channel-id     = '';
has     $.member; # Dusk::Model::Member
has     $.user;   # Dusk::Model::User
has Str $.token          = '';
has Int $.version        = 1;
has     $.message; # Dusk::Model::Message
has Str $.app-permissions = '';
has Str $.locale          = '';
has Str $.guild-locale    = '';
has Int $.context         = 0;
has     @.entitlements;
has     %.authorizing-integration-owners;
has     %.extra;

method new(*%args) { self.bless(|%args) }

method from-json($data) { self.new(|jmap($data, :model(self))) }

submethod TWEAK(:$data, :$member, :$user, :$message, :$entitlements) {
    @!entitlements = @($entitlements) if $entitlements.defined;

    if $data && $data ~~ Hash {
        $!data = InteractionData.from-json($data);
    }
    if $member && $member ~~ Hash {
        $!member = Member.from-json($member);
    }
    if $user && $user ~~ Hash {
        $!user = User.from-json($user);
    }
    if $message && $message ~~ Hash {
        $!message = Message.from-json($message);
    }

    if !$!user.defined && $!member.defined {
        $!user = $!member.user;
    }
}
