use v6.d;
use Test;

plan 5;

use Dusk::Rest::Route;
use Dusk::Rest::Client;
use JSON::Fast;

subtest 'Route accepts and encodes query parameters' => {
    my $route = Dusk::Rest::Route.new(
        method => 'GET',
        path   => '/guilds/1/members',
        query  => {
            limit       => 100,
            after       => '0',
            with_counts => True,
            absent      => False,
            q           => 'a b&c=d/é',
        }
    );

    is $route.query-string,
       'absent=false&after=0&limit=100&q=a%20b%26c%3Dd%2F%C3%A9&with_counts=true',
       'keys and values are encoded and booleans are lowercase';

    my $plain = Dusk::Rest::Route.new(method => 'GET', path => '/test');
    is $plain.query-string, '', 'no query means an empty string';
};

subtest 'Client appends query to the request URL' => {
    my $client = Dusk::Rest::Client.new(token => 'fake');
    my $seen-url;
    $client.set-mock-dispatcher(-> $method, $url, %headers, %body {
        $seen-url = $url;
        { status => 200, body => { ok => True } }
    });

    my $route = Dusk::Rest::Route.new(
        method => 'GET',
        path   => '/channels/1/messages',
        query  => { limit => 50, before => '123' }
    );
    await $client.request($route);

    is $seen-url,
       'https://discord.com/api/v10/channels/1/messages?before=123&limit=50',
       'query string is appended to the base URL';
};

subtest 'Client sends multipart body with payload_json and files[n]' => {
    my $client = Dusk::Rest::Client.new(token => 'fake');
    my %captured;
    $client.set-mock-dispatcher(-> $method, $url, %headers, %body {
        %captured<headers> = %headers;
        %captured<body>    = %body;
        { status => 200, body => { id => '1' } }
    });

    my $route = Dusk::Rest::Route.new(
        method => 'POST',
        path   => '/channels/1/messages',
        body   => {
            content     => 'look',
            attachments => ({ id => 0, filename => 'cat.txt' },),
        },
        files  => [
            { filename => 'cat.txt', content => 'meow', content-type => 'text/plain' },
            { filename => 'dog.txt', content => 'woof'.encode('utf-8'), content-type => 'text/plain' },
        ],
    );

    await $client.request($route);

    my $content-type = %captured<headers><Content-Type>;
    like $content-type, /^'multipart/form-data; boundary='/,
        'content type declares multipart with a boundary';

    my $boundary = $content-type.split('boundary=')[1];
    is %captured<body><boundary>, $boundary, 'mock sees the boundary used in the body';

    my $encoded = %captured<body><body>;
    ok $encoded ~~ Blob, 'mock sees the encoded multipart body';

    my $text = $encoded.decode('utf-8');
    ok $text.contains("--$boundary"), 'body uses the declared boundary';
    ok $text.contains("--$boundary--"), 'body is terminated with the closing boundary';
    like $text, /'name="payload_json"'/, 'payload_json part is present';
    like $text, /'Content-Type: application/json'/, 'payload_json declares JSON';
    like $text, /'name="files[0]"; filename="cat.txt"'/, 'first file uses files[0]';
    like $text, /'name="files[1]"; filename="dog.txt"'/, 'second file uses files[1]';
    ok $text.contains('meow') && $text.contains('woof'), 'file contents are in the body';

    my $payload = from-json(%captured<body><payload_json>);
    is $payload<content>, 'look', 'payload_json carries the route body';
    is $payload<attachments>[0]<filename>, 'cat.txt', 'attachments survive payload_json';
};

subtest 'Client keeps JSON requests unchanged' => {
    my $client = Dusk::Rest::Client.new(token => 'fake');
    my %captured;
    $client.set-mock-dispatcher(-> $method, $url, %headers, %body {
        %captured<headers> = %headers;
        %captured<body>    = %body;
        { status => 200, body => { ok => True } }
    });

    my $route = Dusk::Rest::Route.new(
        method => 'POST',
        path   => '/channels/1/messages',
        body   => { content => 'plain json' },
    );
    await $client.request($route);

    is %captured<headers><Content-Type>, 'application/json',
        'JSON requests keep the application/json content type';
    is %captured<body><content>, 'plain json', 'JSON body is passed through unchanged';
    nok %captured<body><multipart>:exists, 'JSON body has no multipart payload';
};

subtest 'Route reports files and body presence' => {
    my $with-files = Dusk::Rest::Route.new(
        method => 'POST',
        path   => '/test',
        files  => [{ filename => 'a.txt', content => 'a' }],
    );
    ok $with-files.has-files, 'has-files is true when files are present';
    ok $with-files.has-body, 'a file upload counts as a body';

    my $without-files = Dusk::Rest::Route.new(
        method => 'POST',
        path   => '/test',
        body   => { a => 1 },
    );
    nok $without-files.has-files, 'has-files is false for JSON routes';
    ok $without-files.has-body, 'has-body still detects a JSON body';
};
