use v6.d;
use Dusk::Util::JSONTraits;
use Dusk::Model::User;
use Dusk::Model::Embed;
use Dusk::Model::Component;
use Dusk::Model::Attachment;

enum MessageType is export (
    Default                       => 0,
    RecipientAdd                  => 1,
    RecipientRemove               => 2,
    Call                          => 3,
    ChannelNameChange             => 4,
    ChannelIconChange             => 5,
    ChannelPinnedMessage          => 6,
    UserJoin                      => 7,
    GuildBoost                    => 8,
    GuildBoostTier1               => 9,
    GuildBoostTier2               => 10,
    GuildBoostTier3               => 11,
    ChannelFollowAdd              => 12,
    GuildDiscoveryDisqualified    => 14,
    GuildDiscoveryRequalified     => 15,
    GuildDiscoveryGracePeriodInitialWarning => 16,
    GuildDiscoveryGracePeriodFinalWarning   => 17,
    ThreadCreated                 => 18,
    Reply                         => 19,
    ChatInputCommand              => 20,
    ThreadStarterMessage          => 21,
    GuildInviteReminder           => 22,
    ContextMenuCommand            => 23,
    AutoModerationAction          => 24,
    RoleSubscriptionPurchase      => 25,
    InteractionPremiumUpsell      => 26,
    StageStart                    => 27,
    StageEnd                      => 28,
    StageSpeaker                  => 29,
    StageTopic                    => 30,
    StagePrivacyLevel             => 31,
    GuildApplicationPremiumSubscription => 32,
    PollResult                    => 46,
);

my %MESSAGE-TYPES = MessageType.enums.values.map({ $_ => (MessageType($_) but NumericEnumString) });

unit class Dusk::Model::Message is export;

has Str $.id               = '';
has Str $.channel-id       = '';
has Str $.guild-id         = '';
has Str $.content          = '';
has     $.author; # Dusk::Model::User
has     @.embeds;
has     @.components;
has     @.attachments;
has     @.mentions;
has     @.mention-roles;
has     @.mention-channels;
has     @.reactions;
has     @.sticker-items;
has     @.stickers;
has     %.message-reference;
has     %.thread;
has     %.interaction;
has     $.referenced-message; # Dusk::Model::Message
has     $.application-id;
has     $.webhook-id;
has     $.nonce;
has     $.position;
has     $.poll;
has     $.call;
has Bool $.tts             = False;
has Bool $.pinned          = False;
has Bool $.mention-everyone = False;
has Str $.timestamp        = '';
has     $.edited-timestamp;
has Int $.type             = 0;
has Int $.flags            = 0;
has %.extra;

method new(*%args) { self.bless(|%args) }

method from-json($data) { self.new(|jmap($data, :model(self))) }

submethod TWEAK(:$author, :$embeds, :$components, :$attachments, :$mentions,
                :$mention-roles, :$mention-channels, :$reactions, :$sticker-items,
                :$stickers, :$referenced-message) {
    unless $!type ~~ MessageType {
        $!type = %MESSAGE-TYPES{$!type} // $!type;
    }

    @!mention-roles = @($mention-roles) if $mention-roles.defined;
    @!mention-channels = @($mention-channels) if $mention-channels.defined;
    @!reactions = @($reactions) if $reactions.defined;
    @!sticker-items = @($sticker-items) if $sticker-items.defined;
    @!stickers = @($stickers) if $stickers.defined;

    if $author && $author ~~ Hash {
        $!author = User.from-json($author);
    }

    if $embeds && $embeds ~~ Positional {
        @!embeds = @($embeds).map({ $_ ~~ Embed ?? $_ !! Embed.from-json($_) });
    }
    if $components && $components ~~ Positional {
        @!components = @($components).map({ $_ ~~ Component ?? $_ !! Component.from-json($_) });
    }
    if $attachments && $attachments ~~ Positional {
        @!attachments = @($attachments).map({ $_ ~~ Attachment ?? $_ !! Attachment.from-json($_) });
    }
    if $mentions && $mentions ~~ Positional {
        @!mentions = @($mentions).map({ $_ ~~ User ?? $_ !! User.from-json($_) });
    }
    if $referenced-message && $referenced-message ~~ Hash {
        $!referenced-message = Dusk::Model::Message.from-json($referenced-message);
    }
}
