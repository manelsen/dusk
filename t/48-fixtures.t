use Test;
use JSON::Fast;
use Dusk::Model::User;

my @files = 't/fixtures/official'.IO.dir.grep({
    .extension eq 'json' && .basename ne '_manifest.json'
}).sort;

ok @files.elems >= 50, 'the official fixture pack has at least 50 files';

my $invalid = 0;
for @files -> $file {
    $invalid++ unless (try from-json($file.slurp)).defined;
}
is $invalid, 0, 'every official fixture is valid JSON';

my $manifest = from-json 't/fixtures/official/_manifest.json'.IO.slurp;
is $manifest.elems, @files.elems, 'the manifest covers every fixture';

my $gateway = from-json 't/fixtures/gateway_guild_create.json'.IO.slurp;
is $gateway[0]<t>, 'GUILD_CREATE', 'the local gateway fixture is a GUILD_CREATE dispatch';
ok $gateway[0]<d><id>:exists, 'the guild payload has an id';

my $user-data = from-json 't/fixtures/official/user-01.json'.IO.slurp;
isa-ok Dusk::Model::User.from-json($user-data), Dusk::Model::User,
    'an official example hydrates into a typed model';

done-testing;
