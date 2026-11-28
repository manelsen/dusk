use v6.d;
use Dusk::Util::JSONTraits;
use Dusk::Model::Role;
use Dusk::Model::Channel;
use Dusk::Model::Member;
use Dusk::Model::Emoji;

unit class Dusk::Model::Guild is export;

has Str $.id = '';
has Str $.name = '';
has Str $.icon = '';
has Str $.description = '';
has Str $.splash = '';
has Str $.discovery-splash = '';
has Str $.owner-id = '';
has Str $.application-id = '';
has Str $.region = '';
has Str $.afk-channel-id = '';
has Str $.system-channel-id = '';
has Str $.widget-channel-id = '';
has Str $.vanity-url-code = '';
has Str $.preferred-locale = '';
has Str $.rules-channel-id = '';
has Str $.public-updates-channel-id = '';
has Str $.safety-alerts-channel-id = '';
has Int $.verification-level = 0;
has Int $.default-message-notifications = 0;
has Int $.mfa-level = 0;
has Int $.explicit-content-filter = 0;
has Int $.premium-tier = 0;
has Int $.premium-subscription-count = 0;
has Int $.system-channel-flags = 0;
has Int $.afk-timeout = 0;
has Int $.max-presences = 0;
has Int $.max-members = 0;
has Int $.max-video-channel-users = 0;
has Int $.max-stage-video-channel-users = 0;
has Int $.approximate-member-count = 0;
has Int $.approximate-presence-count = 0;
has Int $.nsfw-level = 0;
has Bool $.widget-enabled = False;
has Bool $.unavailable = False;
has Bool $.nsfw = False;
has Bool $.premium-progress-bar-enabled = False;
has Bool $.embed-enabled = False;
has @.features;
has @.emojis;
has @.stickers;
has @.roles;
has @.channels;
has @.members;
has @.voice-states;
has @.threads;
has @.presences;
has %.extra;

method new(*%args) { self.bless(|%args) }

method from-json($data) { self.new(|jmap($data, :model(self))) }

submethod TWEAK(:$roles, :$channels, :$members, :$emojis, :$features, :$stickers,
                :$voice-states, :$threads, :$presences) {
    @!features = @($features) if $features.defined;
    @!stickers = @($stickers) if $stickers.defined;
    @!voice-states = @($voice-states) if $voice-states.defined;
    @!threads = @($threads) if $threads.defined;
    @!presences = @($presences) if $presences.defined;

    if $roles && $roles ~~ Positional {
        @!roles = @($roles).map({ $_ ~~ Role ?? $_ !! Role.from-json($_) });
    }
    if $channels && $channels ~~ Positional {
        @!channels = @($channels).map({ $_ ~~ Channel ?? $_ !! Channel.from-json($_) });
    }
    if $members && $members ~~ Positional {
        @!members = @($members).map({ $_ ~~ Member ?? $_ !! Member.from-json($_) });
    }
    if $emojis && $emojis ~~ Positional {
        @!emojis = @($emojis).map({ $_ ~~ Emoji ?? $_ !! Emoji.from-json($_) });
    }
}
