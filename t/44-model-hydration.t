use Test;
use JSON::Fast;
use Dusk::Model::Message;
use Dusk::Model::Embed;
use Dusk::Model::Role;
use Dusk::Model::Guild;
use Dusk::Model::Interaction;
use Dusk::Model::Member;
use Dusk::Internal::Parser;

my $message-data = from-json 't/fixtures/rest_create_message.json'.IO.slurp;
my $message = Dusk::Model::Message.from-json($message-data);

is $message.embeds.elems, 1, 'one embed is kept as one element';
isa-ok $message.embeds[0], Dusk::Model::Embed, 'the embed is a model';
is $message.embeds[0].title, 'Test Embed', 'the embed keeps its title';
is $message.attachments.elems, 0, 'an empty attachment array stays empty';

my $role-data = from-json 't/fixtures/rest_get_roles.json'.IO.slurp;
$role-data[0]<icon> = Any;
lives-ok { Dusk::Model::Role.from-json($role-data[0]) }, 'null icon does not throw';

my $guild-data = from-json 't/fixtures/rest_get_guild.json'.IO.slurp;
$guild-data<verification_level> = Any;
lives-ok { Dusk::Model::Guild.from-json($guild-data) }, 'null verification level does not throw';

my $interaction-data = from-json 't/fixtures/rest_interaction.json'.IO.slurp;
my $interaction = Dusk::Model::Interaction.from-json($interaction-data[0]);
isa-ok $interaction.member, Dusk::Model::Member, 'member is hydrated into a Member';

my $parser = Dusk::Internal::Parser.new;
my $parsed = $parser.parse('{"id":"1","name":"Guild","verification_level":1}', :model(Dusk::Model::Guild));
isa-ok $parsed, Dusk::Model::Guild, 'the parser returns the requested model';

done-testing;
