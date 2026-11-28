use v6.d;
use Dusk::Rest::Route;
use Dusk::Rest::RateLimiter;
use Dusk::Internal::Parser;
use Dusk::Error;
use Dusk::Observability;
use JSON::Fast;
use Cro::HTTP::Client;
use JSON::Fast;

unit class Dusk::Rest::Client;

#| Turn a file payload into bytes. Strings are UTF-8, paths are read in binary,
#| and blobs are used as-is.
sub file-content-bytes($content --> Blob) {
    given $content {
        when Blob     { $_ }
        when IO::Path { $_.slurp(:bin) }
        when Str      { $_.encode('utf-8') }
        default       { $_.Str.encode('utf-8') }
    }
}

#| Serialize the Discord multipart/form-data layout: one payload_json part
#| followed by files[n] parts.
sub encode-multipart(%body, @files, Str $boundary --> Blob) {
    my @chunks;

    my $json = to-json(%body, :!pretty);
    @chunks.push: (
        "--$boundary\r\n"
        ~ "Content-Disposition: form-data; name=\"payload_json\"\r\n"
        ~ "Content-Type: application/json\r\n\r\n"
        ~ "$json\r\n"
    ).encode('utf-8');

    for @files.kv -> $index, $file {
        my %meta = $file ~~ Associative ?? $file.Hash !! { content => $file };
        my $filename = (%meta<filename> // %meta<name> // "file-$index").Str;
        $filename = $filename.subst(/<["\r\n]>/, '', :g);
        my $content-type =
            (%meta<content-type> // %meta<content_type> // 'application/octet-stream').Str;
        my $content = %meta<content> // %meta<data> // %meta<path> // '';

        @chunks.push: (
            "--$boundary\r\n"
            ~ "Content-Disposition: form-data; name=\"files[$index]\"; filename=\"$filename\"\r\n"
            ~ "Content-Type: $content-type\r\n\r\n"
        ).encode('utf-8');
        @chunks.push: file-content-bytes($content);
        @chunks.push: "\r\n".encode('utf-8');
    }

    @chunks.push: "--$boundary--\r\n".encode('utf-8');

    my $encoded = Buf.new;
    $encoded.append($_) for @chunks;
    $encoded;
}

has Str $!token;
has Int $.api-version;
has Str $.base-url;
has &!mock-dispatcher;
has Dusk::Rest::RateLimiter $!limiter = Dusk::Rest::RateLimiter.new;
has Dusk::Internal::Parser $!parser = Dusk::Internal::Parser.new;
has $!http-client;

method new(:$token!, :$api-version = 10) {
    self.bless(
        token       => $token,
        api-version => $api-version,
        base-url    => "https://discord.com/api/v$api-version"
    )
}

submethod TWEAK(:$token!) {
    $!token = $token;
}

#| Read the headers and body of a 429 response. Discord signals a global
#| rate limit in the JSON body, not in a header.
sub rate-limit-info(%headers, $body) is export {
    my $retry-after = (%headers<retry-after> // 1).Numeric;
    my $global = False;
    if $body.defined {
        my $decoded = try from-json($body);
        $global = True if $decoded ~~ Associative && $decoded<global>;
    }
    { global => $global, retry-after => $retry-after }
}

method gist() { "Dusk::Rest::Client<api-v$.api-version>" }
method Str()  { "Dusk::Rest::Client<api-v$.api-version>" }

method set-mock-dispatcher(&dispatcher) {
    &!mock-dispatcher = &dispatcher;
}

method request(Dusk::Rest::Route $route) {
    start {
        my $started = now;
        request-start(method => $route.method, path => $route.path);
        my $query = $route.query-string;
        my $url = $.base-url ~ $route.path;
        if $query {
            $url ~= ($url.contains('?') ?? '&' !! '?') ~ $query;
        }

        my $content-type = 'application/json';
        my $boundary;
        my $encoded-body;
        my $multipart;

        if $route.has-files {
            $boundary = '----DuskBoundary' ~ (^0x100000000).pick.fmt('%08x');
            $content-type = "multipart/form-data; boundary=$boundary";
            $encoded-body = encode-multipart($route.json-body, $route.files, $boundary);
            $multipart = {
                payload_json => to-json($route.json-body, :!pretty),
                files        => $route.files,
                boundary     => $boundary,
                body         => $encoded-body,
                content-type => $content-type,
            };
        }

        my %headers = (
            'Authorization' => "Bot " ~ $!token,
            'Content-Type'  => $content-type,
            'User-Agent'    => 'DiscordBot (https://github.com/micelio/Dusk, 0.3.0)'
        );

        # Proactive Rate Limiting
        # Initial bucket ID is the path if we don't know the real bucket yet
        my $bucket-id = $route.path;

        my $res;
        if &!mock-dispatcher {
            my $retries_left = 3;
            my $done = False;
            while $retries_left > 0 && !$done {
                await $!limiter.acquire($bucket-id);
                $res = &!mock-dispatcher(
                    $route.method,
                    $url,
                    %headers,
                    $multipart // ($route.has-body ?? $route.body !! Hash)
                );
                
                # Update limiter state from mock headers if they exist
                if $res<headers> {
                    $!limiter.update($bucket-id, $res<headers>);
                    with $res<headers><x-ratelimit-bucket> -> $hash {
                        $!limiter.register-bucket($route.path, $hash);
                        $bucket-id = $hash;
                    }
                }

                if $res<status> == 429 {
                    my $retry-after = $res<body><retry_after> // 1;
                    if $res<body><global> {
                        await $!limiter.global-wait($retry-after.Numeric);
                    } else {
                        # Should not happen often with proactive limiting, but handle it
                        await Promise.in($retry-after.Numeric);
                    }
                    $retries_left--;
                } else {
                    $done = True;
                }
            }
        } else {
            $!http-client //= Cro::HTTP::Client.new(
                :http<1.1>,
                :timeout(30),
                headers => [
                    User-Agent    => %headers<User-Agent>,
                    Authorization => %headers<Authorization>
                ]
            );

            my $response;
            my $retries_left = 3;
            my $success = False;

            while $retries_left > 0 && !$success {
                my $error;
                try {
                    await $!limiter.acquire($bucket-id);

                    if $route.has-files {
                        $response = await $!http-client.request(
                            $route.method,
                            $url,
                            body         => $encoded-body,
                            content-type => $content-type
                        );
                    } elsif $route.has-body {
                        $response = await $!http-client.request(
                            $route.method,
                            $url,
                            body         => $route.json-body,
                            content-type => 'application/json'
                        );
                    } else {
                        $response = await $!http-client.request($route.method, $url);
                    }
                    $success = True;

                    my %resp-headers = $response.headers.map({ .name.lc => .value.Str }).Hash;
                    $!limiter.update($bucket-id, %resp-headers);
                    with %resp-headers<x-ratelimit-bucket> -> $hash {
                        $!limiter.register-bucket($route.path, $hash);
                        $bucket-id = $hash;
                    }
                    CATCH { default { $error = $_ } }
                }

                if $error ~~ X::Cro::HTTP::Error {
                    $response = $error.response;
                    my %resp-headers = $response.headers.map({ .name.lc => .value.Str }).Hash;
                    $!limiter.update($bucket-id, %resp-headers);
                    with %resp-headers<x-ratelimit-bucket> -> $hash {
                        $!limiter.register-bucket($route.path, $hash);
                        $bucket-id = $hash;
                    }

                    if $response.status == 429 {
                        my $error-body = try await $response.body-text();
                        my %info = rate-limit-info(%resp-headers, $error-body);
                        my $retry-after = %info<retry-after>;
                        my $is-global = %info<global>;

                        if $is-global {
                            $!limiter.global-wait($retry-after.Rat);
                        }
                        else {
                            await Promise.in($retry-after);
                        }
                        rate-limit-wait(
                            bucket  => $is-global ?? 'global' !! $bucket-id,
                            wait-ms => ($retry-after * 1000).Int,
                            global  => $is-global,
                        );
                        $retries_left--;
                    } else {
                        $success = True;
                    }
                }
                elsif $error.defined {
                    die $error;
                }
            }
            
            my $body-text = await $response.body-text();
            $res = {
                status => $response.status,
                body   => $!parser.parse($body-text, model => $route.target-model)
            };
        }

        if $route.target-model !=== Any && $route.target-model !=== Nil && $res<body> ~~ Hash {
            $res<body> = $route.target-model.from-json($res<body>);
        }

        request-finish(
            method      => $route.method,
            path        => $route.path,
            status      => $res<status>,
            duration-ms => ((now - $started) * 1000).Int,
            rate-limited => $res<status> == 429,
        );

        if $res<status> ~~ 200..299 {
            $res<body>;
        } elsif $res<status> == 401 {
            die Dusk::Error::Unauthorized.new();
        } elsif $res<status> == 403 {
            die Dusk::Error::Forbidden.new();
        } elsif $res<status> == 404 {
            die Dusk::Error::NotFound.new(path => $route.path);
        } else {
            note "API Error Body: " ~ $res<body>.perl if $res<body>;
            die Dusk::Error::APIError.new(status => $res<status>, body => $res<body>);
        }
    }
}

#| Close the underlying HTTP client and release pooled connections.
method close() {
    $!http-client.close if $!http-client && $!http-client.^can('close');
}

#| High-level helper to get the bot's user object.
method bot-user() {
    use Dusk::Model::User;
    my $route = Dusk::Rest::Route.new(
        method       => 'GET',
        path         => '/users/@me',
        target-model => Dusk::Model::User
    );
    return self.request($route);
}
