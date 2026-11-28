use Test;
use JSON::Fast;
use Dusk::Rest::Client;
use Dusk::Rest::Endpoint;

my %global-headers = retry-after => '0.25';
my %info = rate-limit-info(%global-headers, '{"global":true,"message":"You are being rate limited."}');
is %info<global>, True, 'a 429 body with global true is a global rate limit';
is %info<retry-after>, 0.25, 'retry-after comes from the response header';

my %scoped = rate-limit-info(%global-headers, '{"global":false,"message":"slow down"}');
is %scoped<global>, False, 'a 429 body without global is bucket scoped';

my %fallback = rate-limit-info({}, 'not json');
is %fallback<retry-after>, 1, 'missing retry-after falls back to one second';
is %fallback<global>, False, 'an unreadable body is not treated as global';

my $global-route = Dusk::Rest::Endpoint.put-applications-commands-bulk(
    application-id => '123',
    commands       => ({ name => 'ticket' },),
);
isa-ok $global-route.json-body, Array, 'bulk overwrite sends a JSON array';
is $global-route.json-body[0]<name>, 'ticket', 'the command survives serialization';
is $global-route.path, '/applications/123/commands', 'bulk overwrite uses the documented path';

my $empty-route = Dusk::Rest::Endpoint.put-applications-commands-bulk(application-id => '123');
is $empty-route.json-body.elems, 0, 'an empty array can clear all commands';
ok $empty-route.has-body, 'an empty array still counts as a body';

my $guild-route = Dusk::Rest::Endpoint.put-applications-guilds-commands-bulk(
    application-id => '123',
    guild-id       => '456',
    commands       => ({ name => 'ticket' },),
);
is $guild-route.path, '/applications/123/guilds/456/commands', 'guild bulk overwrite path';
isa-ok $guild-route.json-body, Array, 'guild bulk overwrite sends an array';

my $meta = from-json 'META6.json'.IO.slurp;
ok $meta<test-depends>.grep({ /TAP/ }).elems == 0, 'test dependencies no longer pin the wrong TAP identity';

done-testing;
