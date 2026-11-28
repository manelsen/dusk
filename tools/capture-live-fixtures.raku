use v6.d;
use JSON::Fast;
use Dusk::Rest::Client;
use Dusk::Rest::Route;

sub load-token() {
    for '.env'.IO.lines -> $line {
        my ($k, $v) = $line.split('=', 2);
        next unless $k && $v;
        %*ENV{$k.trim} = $v.trim;
    }
    %*ENV<DISCORD_BOT_TOKEN> // die 'DISCORD_BOT_TOKEN is not set';
}

my $token = load-token();
my $client = Dusk::Rest::Client.new(token => $token);
my %snowflakes;
my $fake-id = 900000000000000000;

sub clean($value) {
    given $value {
        when Hash {
            my %out;
            for .kv -> $key, $raw {
                %out{$key} = $key eq 'email' ?? 'user@example.invalid' !! clean($raw);
            }
            %out
        }
        when Array { .map({ clean($_) }).Array }
        when Str {
            if $_ ~~ /^ \d ** 15..* $/ {
                %snowflakes{$_} //= ($fake-id++).Str;
                %snowflakes{$_}
            }
            else {
                $_
            }
        }
        default { $value }
    }
}

sub fetch(Str $name, Str $path) {
    my $route = Dusk::Rest::Route.new(method => 'GET', path => $path);
    my $data = try await $client.request($route);
    if $! {
        note "SKIP $name: {$!.^name}";
        return;
    }
    "t/fixtures/live/$name.json".IO.spurt(to-json(clean($data)) ~ "\n");
    say "CAPTURED $name";
    $data;
}

't/fixtures/live'.IO.mkdir;

fetch('me', '/users/@me');
fetch('gateway-bot', '/gateway/bot');
fetch('application', '/applications/@me');
my $guilds = fetch('guilds', '/users/@me/guilds');

my $guild-id = ($guilds // [])[0]<id> // '';
my $channel-id = '';

if $guild-id ne '' {
    my $guild = fetch('guild', "/guilds/$guild-id");
    fetch('guild-channels', "/guilds/$guild-id/channels");
    fetch('guild-roles', "/guilds/$guild-id/roles");
    fetch('guild-members', "/guilds/$guild-id/members?limit=10");
    my $channels = fetch('channels', "/guilds/$guild-id/channels");
    $channel-id = ($channels // [])[0]<id> // '';
}

if $channel-id ne '' {
    fetch('channel', "/channels/$channel-id");
    fetch('messages', "/channels/$channel-id/messages?limit=10");
}

"t/fixtures/live/_manifest.json".IO.spurt(to-json({
    captured_at => DateTime.now.utc.Str,
    source      => 'live Discord API v10 via Dusk::Rest::Client',
    sanitized   => 'snowflake IDs replaced with deterministic placeholders; email redacted',
    files       => 't/fixtures/live/*.json',
}) ~ "\n");
