use Test;
use Dusk::Rest::RateLimiter;

my $limiter = Dusk::Rest::RateLimiter.new;

is $limiter.normalize-id('/channels/123456789012345678/messages'),
   '/channels/{id}/messages',
   'a channel ID is replaced by a template placeholder';

is $limiter.normalize-id('/channels/123456789012345678/messages?limit=50'),
   '/channels/{id}/messages',
   'the query string is not part of the bucket key';

is $limiter.normalize-id('/channels/111111111111111111/messages'),
   $limiter.normalize-id('/channels/222222222222222222/messages'),
   'two channels share a key';

$limiter.register-bucket('/channels/111111111111111111/messages', 'shared-bucket');

ok $limiter.bucket-for('/channels/222222222222222222/messages') ===
   $limiter.bucket-for('shared-bucket'),
   'a learned bucket hash is reused for another channel';

done-testing;
