use v6.d;
use Dusk::Util::JSONTraits;
use Dusk::Enum;
use Dusk::Model::Overwrite;
use Dusk::Model::User;

my %CHANNEL-TYPES =
    0  => (ChannelType::GuildText but NumericEnumString),
    1  => (ChannelType::DM but NumericEnumString),
    2  => (ChannelType::GuildVoice but NumericEnumString),
    3  => (ChannelType::GroupDM but NumericEnumString),
    4  => (ChannelType::GuildCategory but NumericEnumString),
    5  => (ChannelType::GuildNews but NumericEnumString),
    10 => (ChannelType::GuildNewsThread but NumericEnumString),
    11 => (ChannelType::GuildPublicThread but NumericEnumString),
    12 => (ChannelType::GuildPrivateThread but NumericEnumString),
    13 => (ChannelType::GuildStageVoice but NumericEnumString);

unit class Dusk::Model::Channel is export;

has Str $.id                  = '';
has Str $.name                = '';
has Int $.type                = 0;
has Str $.guild-id            = '';
has Int $.position            = 0;
has     $.topic;
has Bool $.nsfw               = False;
has     $.last-message-id;
has     $.last-pin-timestamp;
has Int $.bitrate             = 0;
has Int $.user-limit          = 0;
has Int $.rate-limit-per-user = 0;
has Int $.default-thread-rate-limit-per-user = 0;
has Str $.parent-id           = '';
has Str $.rtc-region          = '';
has Int $.video-quality-mode  = 1;
has Int $.flags               = 0;
has Int $.default-auto-archive-duration = 0;
has Int $.default-forum-layout = 0;
has Int $.default-sort-order  = 0;
has     $.owner-id;
has     $.application-id;
has     $.message-count;
has     $.member-count;
has     $.total-message-sent;
has     $.default-reaction-emoji;
has     $.status;
has     $.template;
has     %.thread-metadata;
has     %.icon-emoji;
has @.recipients;
has @.available-tags;
has @.applied-tags;
has @.permission-overwrites;
has %.extra;

method new(*%args) { self.bless(|%args) }

method from-json($data) { self.new(|jmap($data, :model(self))) }

submethod TWEAK(:$permission-overwrites, :$recipients, :$available-tags, :$applied-tags) {
    unless $!type ~~ ChannelType {
        $!type = %CHANNEL-TYPES{$!type} // $!type;
    }

    @!available-tags = @($available-tags) if $available-tags.defined;
    @!applied-tags = @($applied-tags) if $applied-tags.defined;

    if $permission-overwrites && $permission-overwrites ~~ Positional {
        @!permission-overwrites = @($permission-overwrites).map({
            $_ ~~ Overwrite ?? $_ !! Overwrite.from-json($_)
        });
    }

    if $recipients && $recipients ~~ Positional {
        @!recipients = @($recipients).map({
            $_ ~~ User ?? $_ !! User.from-json($_)
        });
    }
}
