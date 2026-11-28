use v6.d;
use Test;
use JSON::Fast;

use Dusk::Enum;
use Dusk::Util::JSONTraits;
use Dusk::Model::User;
use Dusk::Model::Channel;
use Dusk::Model::Message;
use Dusk::Model::Guild;
use Dusk::Model::Member ();
use Dusk::Model::Role ();
use Dusk::Model::Interaction;
use Dusk::Model::InteractionData;
use Dusk::Model::Embed;
use Dusk::Model::Attachment;
use Dusk::Model::Component;

sub official(Str $name) { from-json "t/fixtures/official/$name.json".IO.slurp }
sub live(Str $name)     { from-json "t/fixtures/live/$name.json".IO.slurp }

# --- Channel types use the names from Dusk::Enum ---------------------------

my $text = Dusk::Model::Channel.from-json(official('channel-01'));
isa-ok $text.type, ChannelType, 'an official text channel has a ChannelType';
ok $text.type == ChannelType::GuildText, 'the text channel type is named GuildText';
is $text.type, 0, 'the named channel type still compares equal to its integer';
is $text.type.gist, 'GuildText', 'the named channel type keeps its enum name';
is $text.rate-limit-per-user, 2, 'the channel keeps rate_limit_per_user';
ok $text.nsfw, 'the channel keeps nsfw';
is $text.default-auto-archive-duration, 60, 'the channel keeps its archive duration';

my $dm = Dusk::Model::Channel.from-json(official('channel-03'));
ok $dm.type == ChannelType::DM, 'a DM channel type is named DM';
isa-ok $dm.recipients[0], Dusk::Model::User, 'DM recipients hydrate into User models';

my $thread = Dusk::Model::Channel.from-json(official('channel-06'));
ok $thread.type == ChannelType::GuildPublicThread, 'a thread type is named GuildPublicThread';
is $thread.member-count, 5, 'the thread keeps member_count';
ok $thread.thread-metadata<archived> == False, 'the thread metadata is available';

my @live-channels = live('guild-channels');
my $live-voice = @live-channels.first({ .<type> == 2 });
my $live-unknown = @live-channels.first({ .<type> == 20 });
ok Dusk::Model::Channel.from-json($live-voice).type == ChannelType::GuildVoice,
    'a live voice channel type is named GuildVoice';
is Dusk::Model::Channel.from-json($live-unknown).type, 20,
    'a channel type missing from Dusk::Enum stays numeric';

# --- Message types use named values ---------------------------------------

my $message = Dusk::Model::Message.from-json(official('message-01'));
isa-ok $message.type, MessageType, 'an official message has a MessageType';
ok $message.type == MessageType::Default, 'the message type is named Default';
is $message.type, 0, 'the named message type still compares equal to its integer';

my $reply = Dusk::Model::Message.from-json(official('message-02'));
is $reply.flags, 2, 'the message keeps flags';
is $reply.mention-channels[0]<name>, 'big-news', 'the message keeps mention_channels';
is $reply.message-reference<message_id>, '306588351130107906',
    'the message keeps message_reference';

# --- Component keeps custom_id --------------------------------------------

my $rich = Dusk::Model::Message.from-json(official('message-11'));
is $rich.embeds[0].title, 'Hello, Embed!', 'an embed hydrates from the official pack';
isa-ok $rich.embeds[0], Dusk::Model::Embed, 'the embed is an Embed model';

my $component-message = Dusk::Model::Message.from-json(from-json 't/fixtures/rest_create_message.json'.IO.slurp);
my $row = $component-message.components[0];
isa-ok $row, Dusk::Model::Component, 'an action row is a Component';
my $button = $row.components[0];
isa-ok $button, Dusk::Model::Component, 'a nested button is a Component';
is $button.custom-id, 'test-btn', 'Component.from-json keeps custom_id';
is $button.label, 'Click Me', 'the nested button keeps its label';

my $direct-component = Dusk::Model::Component.from-json({ type => 2, style => 3, custom_id => 'direct-id' });
is $direct-component.custom-id, 'direct-id', 'a directly hydrated Component keeps custom_id';

# --- jmap records fields without a matching attribute ---------------------

my %mapped = jmap({ id => '1', mystery_field => 'kept', null_field => Any },
                  :model(Dusk::Model::User));
is %mapped<extra>{'mystery-field'}, 'kept', 'jmap records an unmapped field in extra';
ok %mapped<extra>{'null-field'}:exists, 'jmap records an unmapped null field in extra';
nok %mapped<mystery-field>:exists, 'the unmapped field is not handed to the model';
nok %mapped<global-name>:exists, 'a null known field is still skipped';

my %mapped-plain = jmap({ id => '1', mystery_field => 'kept' });
is %mapped-plain<mystery-field>, 'kept', 'jmap without a model keeps its old behaviour';
nok %mapped-plain<extra>:exists, 'jmap without a model does not invent an extra key';

my $unknown-user = Dusk::Model::User.from-json(
    { id => '1', username => 'mystery', totally_new_field => 42 }
);
is $unknown-user.extra<totally-new-field>, 42,
    'from-json stores fields with no attribute in extra';

# --- User, guild, role, member -------------------------------------------

my $user = Dusk::Model::User.from-json(official('user-01'));
is $user.global-name.defined, False, 'a null global_name stays undefined';
is $user.flags, 64, 'the user keeps flags';
is $user.primary-guild<tag>, 'DISC', 'the user keeps primary_guild';
isa-ok $user.public-flags, Int, 'public_flags is numeric';

my $me = Dusk::Model::User.from-json(live('me'));
is $me.username, 'Ostervalt', 'a live user hydrates';
is $me.locale, 'en-US', 'the live user keeps locale';
ok $me.bot, 'the live user keeps bot';
ok $me.mfa-enabled, 'the live user keeps mfa_enabled';
is $me.bio, '', 'the live user keeps bio';

my $guild = Dusk::Model::Guild.from-json(official('guild-01'));
is $guild.verification-level, 3, 'the guild keeps verification_level';
is $guild.owner-id, '73193882359173120', 'the guild keeps owner_id';
is $guild.icon, 'f64c482b807da4f539cff778d174971c', 'the guild keeps icon';
is $guild.features[0], 'ANIMATED_ICON', 'the guild keeps features';

my $live-guild = Dusk::Model::Guild.from-json(live('guild'));
is $live-guild.name, 'BH Nerd', 'a live guild hydrates';
ok $live-guild.roles.elems > 10, 'the live guild keeps its roles';
isa-ok $live-guild.roles[0], Dusk::Model::Role, 'guild roles hydrate into Role models';
isa-ok $live-guild.roles[0].colors, Hash, 'a role keeps its colors object';
ok $live-guild.extra.elems > 0, 'the live guild records fields the model does not know';
ok $live-guild.extra{'home-header'}:exists,
    'a null field with no attribute is recorded instead of dropped';

my $live-role = Dusk::Model::Role.from-json(live('guild-roles')[0]);
is $live-role.name, '@everyone', 'a live role hydrates';
is $live-role.flags, 0, 'the live role keeps flags';
isa-ok $live-role.colors, Hash, 'the live role keeps colors';

my $live-member = Dusk::Model::Member.from-json(live('guild-members')[0]);
isa-ok $live-member.user, Dusk::Model::User, 'a live member hydrates its user';
is $live-member.user.clan<tag>, 'STAR', 'the member user keeps clan';
is $live-member.nick, '', 'a null member nick defaults to an empty string';

# --- Interaction, attachment, embed --------------------------------------

my $interaction = Dusk::Model::Interaction.from-json((from-json 't/fixtures/rest_interaction.json'.IO.slurp)[0]);
isa-ok $interaction.data, Dusk::Model::InteractionData, 'interaction data hydrates';
isa-ok $interaction.member, Dusk::Model::Member, 'interaction member hydrates';
is $interaction.member.user.username, 'micelio', 'the interaction member user is typed';
is $interaction.guild-locale, 'en-US', 'the interaction keeps guild_locale';

my $attachment = Dusk::Model::Attachment.from-json((from-json 't/fixtures/rest_attachment.json'.IO.slurp)[0]);
is $attachment.filename, 'test.png', 'an attachment hydrates';
is $attachment.content-type, 'image/png', 'the attachment keeps content_type';
is $attachment.height, 100, 'the attachment keeps height';

# --- Every relevant official and live fixture hydrates --------------------

my @official-users = <user-01 user-02>;
my @official-channels = <channel-01 channel-02 channel-03 channel-04 channel-05 channel-06>;
my @official-messages = <message-01 message-02 message-03 message-04 message-05
                         message-06 message-07 message-08 message-09 message-10 message-11>;
my @official-guilds = <guild-01 guild-02 guild-03 guild-04 guild-05 guild-06
                       guild-07 guild-08 guild-09 guild-10 guild-11 guild-12 guild-13>;

for @official-users -> $name {
    isa-ok Dusk::Model::User.from-json(official($name)),
        Dusk::Model::User, "official $name hydrates into a User";
}
for @official-channels -> $name {
    isa-ok Dusk::Model::Channel.from-json(official($name)),
        Dusk::Model::Channel, "official $name hydrates into a Channel";
}
for @official-messages -> $name {
    isa-ok Dusk::Model::Message.from-json(official($name)),
        Dusk::Model::Message, "official $name hydrates into a Message";
}
for @official-guilds -> $name {
    isa-ok Dusk::Model::Guild.from-json(official($name)),
        Dusk::Model::Guild, "official $name hydrates into a Guild";
}
for <me> -> $name {
    isa-ok Dusk::Model::User.from-json(live($name)),
        Dusk::Model::User, "live $name hydrates into a User";
}
for <channel> -> $name {
    isa-ok Dusk::Model::Channel.from-json(live($name)),
        Dusk::Model::Channel, "live $name hydrates into a Channel";
}
for <guild-channels> -> $name {
    isa-ok Dusk::Model::Channel.from-json(live($name)[0]),
        Dusk::Model::Channel, "live $name hydrates into a Channel";
}
for <guild-roles> -> $name {
    isa-ok Dusk::Model::Role.from-json(live($name)[0]),
        Dusk::Model::Role, "live $name hydrates into a Role";
}
for <guild-members> -> $name {
    isa-ok Dusk::Model::Member.from-json(live($name)[0]),
        Dusk::Model::Member, "live $name hydrates into a Member";
}

done-testing;
