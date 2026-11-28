use Test;
use JSON::Fast;
use Dusk::Model::Member;
use Dusk::Model::User;
use Dusk::Model::Application;
use Dusk::Model::Guild;
use Dusk::Model::Channel;
use Dusk::Model::Role;
use Dusk::Model::PartialGuild;

sub live(Str $name) { from-json "t/fixtures/live/$name.json".IO.slurp }

isa-ok Dusk::Model::User.from-json(live('me')),
       Dusk::Model::User, 'GET /users/@me hydrates a User';

isa-ok Dusk::Model::Application.from-json(live('application')),
       Dusk::Model::Application, 'GET /applications/@me hydrates an Application';

isa-ok Dusk::Model::Guild.from-json(live('guild')),
       Dusk::Model::Guild, 'GET /guilds/{id} hydrates a Guild';

isa-ok Dusk::Model::Channel.from-json(live('channel')),
       Dusk::Model::Channel, 'GET /channels/{id} hydrates a Channel';

isa-ok Dusk::Model::Channel.from-json(live('guild-channels')[0]),
       Dusk::Model::Channel, 'GET /guilds/{id}/channels hydrates a Channel';

isa-ok Dusk::Model::Role.from-json(live('guild-roles')[0]),
       Dusk::Model::Role, 'GET /guilds/{id}/roles hydrates a Role';

isa-ok Dusk::Model::Member.from-json(live('guild-members')[0]),
       Dusk::Model::Member, 'GET /guilds/{id}/members hydrates a Member';

isa-ok Dusk::Model::PartialGuild.from-json(live('guilds')[0]),
       Dusk::Model::PartialGuild, 'GET /users/@me/guilds hydrates a PartialGuild';

is live('messages').elems, 0, 'GET /channels/{id}/messages returns a list';

done-testing;
