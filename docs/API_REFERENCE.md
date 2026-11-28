# Dusk API Reference

This reference documents the public surface implemented in `lib/`. Every
method and route shown here exists in the source; the full endpoint catalog
lives in `lib/Dusk/Rest/Endpoint/*.rakumod`.

## Table of Contents

- [High-Level Client](#high-level-client)
- [REST](#rest)
- [Gateway](#gateway)
- [Cache](#cache)
- [Interactions](#interactions)
- [Voice](#voice)
- [Models and Enums](#models-and-enums)
- [Errors](#errors)

---

## High-Level Client

### Dusk::Client

`Dusk::Client` owns the REST client, gateway connection, dispatcher, and cache.
The cache is wired to the dispatcher during construction.

```raku
use Dusk::Client;
use Dusk::Gateway::Intents;

my $client = Dusk::Client.new(
    token   => 'BOT_TOKEN',
    intents => GUILDS +| GUILD_MESSAGES +| MESSAGE_CONTENT,
);

$client.dispatcher.on-message-create.tap: -> $event {
    say "{$event.message.author.username}: {$event.message.content}";
};
```

Constructor arguments:

| Argument | Type | Default | Meaning |
|---|---|---|---|
| `token` | `Str` | required | Bot token |
| `intents` | `Int` | `DEFAULT_INTENTS` | Gateway intents |
| `api-version` | `Int` | `10` | Discord API version |
| `gateway-url` | `Str` | Gateway default | Override the gateway URL |
| `rest` | `Dusk::Rest::Client` | new instance | Inject a REST client |
| `gateway` | `Dusk::Gateway::Connection` | new instance | Inject a gateway connection |
| `dispatcher` | `Dusk::Gateway::Dispatcher` | built from `gateway.events` | Inject a dispatcher |
| `cache` | `Dusk::Cache` | new instance | Inject a cache (auto-listen is skipped) |

Accessors and lifecycle:

```raku
$client.rest;          # Dusk::Rest::Client
$client.gateway;       # Dusk::Gateway::Connection
$client.dispatcher;    # Dusk::Gateway::Dispatcher
$client.cache;         # Dusk::Cache

await $client.connect;      # open the gateway connection
await $client.await-ready;  # kept with the typed Ready event

$client.disconnect;   # stop the gateway and cache listeners
$client.shutdown;     # disconnect and close the REST client's HTTP connection
```

`gist` and `Str` never include the token.

---

## REST

### Dusk::Rest::Client

Executes `Dusk::Rest::Route` objects with authorization, proactive rate
limiting, and retry handling.

```raku
use Dusk::Rest::Client;
use Dusk::Rest::Endpoint;

my $rest = Dusk::Rest::Client.new(token => 'BOT_TOKEN');
my $route = Dusk::Rest::Endpoint.get-users-me();
my $me = await $rest.request($route);
say $me<username>;
```

Methods:

| Method | Returns | Meaning |
|---|---|---|
| `new(:$token!, :$api-version = 10)` | `Dusk::Rest::Client` | Build a client |
| `request(Dusk::Rest::Route $route)` | `Promise` | Execute a route |
| `bot-user()` | `Promise` | Get `/users/@me` as a `Dusk::Model::User` |
| `set-mock-dispatcher(&dispatcher)` | — | Replace networking for tests |

Public attributes: `api-version`, `base-url`.

### Dusk::Rest::Route

A method, path, optional body, and optional target model.

```raku
use Dusk::Rest::Route;

my $route = Dusk::Rest::Route.new(
    method => 'POST',
    path   => '/channels/123/messages',
    body   => { content => 'Hello!' },
);

say $route.method;    # POST
say $route.path;      # /channels/123/messages
say $route.has-body;  # True
```

Attributes: `method`, `path`, `body`, `target-model`.
Method: `has-body`.

### Dusk::Rest::Endpoint

Builds routes. The generated methods are grouped by API area; the examples
below are a representative subset.

```raku
use Dusk::Rest::Endpoint;

Dusk::Rest::Endpoint.get-users-me;
Dusk::Rest::Endpoint.get-channel(channel-id => '123');
Dusk::Rest::Endpoint.get-channels-messages(
    channel-id => '123',
    limit      => 50,
    before     => '456',
);
Dusk::Rest::Endpoint.post-channels-messages(
    channel-id => '123',
    content    => 'Hello!',
);
Dusk::Rest::Endpoint.patch-channels-messages(
    channel-id => '123',
    message-id => '456',
    content    => 'Edited',
);
Dusk::Rest::Endpoint.delete-channels-messages(
    channel-id => '123',
    message-id => '456',
);
Dusk::Rest::Endpoint.get-guild(guild-id => '123');
Dusk::Rest::Endpoint.get-guilds-members(
    guild-id => '123',
    limit    => 100,
    after    => '456',
);
Dusk::Rest::Endpoint.post-webhooksX2(
    webhook-id    => '123',
    webhook-token => 'abc',
    content       => 'Hello from a webhook!',
);
```

Query helpers:

```raku
Dusk::Rest::Endpoint.build-query({ limit => 50, before => '456' });
# limit=50&before=456
```

Pagination walks a cursor endpoint until a short page, an empty page, or a
repeated cursor stops it:

```raku
my @messages = Dusk::Rest::Endpoint.messages-iterator(
    -> %query {
        $rest.request(Dusk::Rest::Endpoint.get-channels-messages(
            channel-id => '123',
            |%query,
        ));
    },
    limit     => 100,
    max-pages => 10,
);

my @members = Dusk::Rest::Endpoint.members-iterator(
    -> %query {
        $rest.request(Dusk::Rest::Endpoint.get-guilds-members(
            guild-id => '123',
            |%query,
        ));
    },
);
```

### Dusk::Rest::RateLimiter

Tracks per-bucket limits and a global wait. `Dusk::Rest::Client` creates and
uses one internally.

```raku
use Dusk::Rest::RateLimiter;

my $limiter = Dusk::Rest::RateLimiter.new;
$limiter.register-bucket('/channels/123/messages', 'bucket-hash');
$limiter.update('bucket-hash', {
    'x-ratelimit-limit'     => '5',
    'x-ratelimit-remaining' => '4',
    'x-ratelimit-reset-after' => '2.5',
});
await $limiter.acquire('/channels/123/messages');
```

Methods: `register-bucket`, `bucket-for`, `acquire`, `update`, `global-wait`,
`normalize-id`.

---

## Gateway

### Dusk::Gateway::Connection

Maintains the WebSocket session, heartbeats, identify/resume, shard metadata,
and optional presence.

```raku
use Dusk::Gateway::Connection;
use Dusk::Gateway::Intents;

my $gateway = Dusk::Gateway::Connection.new(
    token       => 'BOT_TOKEN',
    intents     => GUILDS +| GUILD_MESSAGES,
    shard-id    => 0,
    shard-count => 1,
);

my $ready = $gateway.connect;
await $ready;
```

Constructor arguments: `token`, `intents`, `gateway-url`, `shard-id`,
`shard-count`, `presence`.

Methods and attributes:

| Member | Meaning |
|---|---|
| `connect()` | Open the WebSocket; returns a `Promise` |
| `disconnect()` | Stop heartbeats and close the socket |
| `events()` | `Supply` of decoded `Dusk::Gateway::Payload` frames |
| `apply-gateway-bot(%info)` | Apply `/gateway/bot` shard and concurrency data |
| `identify-payload()` | The IDENTIFY hash, including `shard` and optional `presence` |
| `resume-payload()` | The RESUME hash with session id and sequence |
| `resume-connect-url()` | Resume URL built from `resume_gateway_url` |
| `join-voice-channel($guild-id, $channel-id, :$mute, :$deaf)` | Send OP 4 |
| `session-id`, `sequence`, `resume-gateway-url` | Session state |

### Dusk::Gateway::Dispatcher

Filters the gateway `Supply` into typed event streams and convenience
methods.

```raku
use Dusk::Gateway::Dispatcher;

my $dispatcher = Dusk::Gateway::Dispatcher.new(events => $gateway.events);

$dispatcher.on-message-create.tap: -> $event {
    say "{$event.message.author.username}: {$event.message.content}";
};

$dispatcher.on-interaction-create.tap: -> $event {
    say "Interaction {$event.interaction.id}";
};

$dispatcher.on('GUILD_CREATE').tap: -> $data {
    say "Guild {$data<id>}";
};
```

`on(Str $event-name)` returns a `Supply` of raw event data. Convenience
methods return typed events and include `on-ready`, `on-resumed`,
`on-message-create`, `on-message-update`, `on-message-delete`,
`on-guild-create`, `on-guild-update`, `on-guild-delete`,
`on-guild-member-add`, `on-guild-member-remove`, `on-guild-member-update`,
`on-channel-create`, `on-channel-update`, `on-channel-delete`,
`on-thread-create`, `on-thread-update`, `on-thread-delete`,
`on-interaction-create`, `on-presence-update`, `on-typing-start`,
`on-user-update`, `on-voice-state-update`, `on-voice-server-update`,
`on-auto-moderation-rule-create`, `on-entitlement-create`, and the other
methods listed in `lib/Dusk/Gateway/Dispatcher.rakumod`.

### Dusk::Gateway::Intents

Bit flags combined with `+|`.

```raku
use Dusk::Gateway::Intents;

my $intents = GUILDS +| GUILD_MESSAGES +| MESSAGE_CONTENT;
say DEFAULT_INTENTS;
say ALL_NON_PRIVILEGED;
```

---

## Cache

### Dusk::Cache

In-memory store for guilds, channels, users, and messages. `Dusk::Client`
calls `listen` for you.

```raku
use Dusk::Cache;

my $cache = Dusk::Cache.new(
    max-messages => 5000,
    disable      => <presences typing message-content>,
);

$cache.listen($dispatcher);
$cache.get-guild('123');
$cache.get-channel('456');
$cache.get-user('789');
$cache.get-message('012');
$cache.guild-count;
$cache.channel-count;
$cache.user-count;
$cache.message-count;
$cache.stop;
```

Methods: `listen`, `stop`, `clear`, `put-guild`, `put-channel`, `put-user`,
`put-message`, `remove-guild`, `remove-channel`, `remove-user`,
`remove-message`, `remove-messages`, `get-guild`, `get-channel`, `get-user`,
`get-message`, `all-guilds`, `all-channels`, `all-messages`, the four
`*-count` methods, `on-resync`, and `resync`.

---

## Interactions

### Dusk::Interaction::Command

Builds application commands, context menus, options, subcommands, and
subcommand groups.

```raku
use Dusk::Interaction::Command;

my $echo = Dusk::Interaction::Command.new(
    name        => 'echo',
    description => 'Repeats what you say',
    contexts    => [0, 1],
).add-option(
    name        => 'message',
    description => 'Text to repeat',
    type        => OPTION_STRING,
    required    => True,
);

my %payload = $echo.to-hash;

my $user-menu = Dusk::Interaction::Command.user-menu(name => 'Inspect User');
```

Methods: `new`, `add-option`, `add-sub-command`, `add-sub-command-group`,
`option`, `sub-command`, `sub-command-group`, `user-menu`, `message-menu`,
`to-hash`.

### Dusk::Interaction::Response

Builds interaction callback payloads.

```raku
use Dusk::Interaction::Response;

my %reply = Dusk::Interaction::Response.reply('Pong!');
my %private = Dusk::Interaction::Response.ephemeral('Only you see this');
my %deferred = Dusk::Interaction::Response.defer(ephemeral => True);
my %update = Dusk::Interaction::Response.update('Updated');
my %modal = Dusk::Interaction::Response.modal(
    custom-id  => 'feedback',
    title      => 'Feedback',
    components => [{
        type        => 4,
        custom_id   => 'text',
        label       => 'Message',
        style       => 1,
    }],
);
my %choices = Dusk::Interaction::Response.autocomplete(
    choices => [{ name => 'Raku', value => 'raku' }],
);
```

Methods: `reply`, `ephemeral`, `defer`, `defer-update`, `update`, `modal`,
`autocomplete`. Exported callback constants include `TYPE_CHANNEL_MESSAGE`,
`TYPE_DEFERRED_MESSAGE`, `TYPE_DEFERRED_UPDATE`, `TYPE_UPDATE_MESSAGE`,
`TYPE_AUTOCOMPLETE`, `TYPE_MODAL`, and `FLAG_EPHEMERAL`.

---

## Voice

### Dusk::Voice::Client

Connects to a voice channel and sends Opus frames.

```raku
use Dusk::Voice::Client;

my $voice = Dusk::Voice::Client.new(
    guild-id   => '123',
    channel-id => '456',
    user-id    => 789,
);

# Fill these from VOICE_STATE_UPDATE and VOICE_SERVER_UPDATE first.
$voice.session-id = 'session';
$voice.token      = 'voice-token';
$voice.endpoint   = 'voice.example';

await $voice.connect;
await $voice.play('audio.opus');
$voice.stop;
$voice.disconnect;
```

Methods: `connect`, `play`, `stop`, `disconnect`, `is-connected`.
Attributes: `guild-id`, `channel-id`, `user-id`, `session-id`, `token`,
`endpoint`.

---

## Models and Enums

### Models

Models hydrate from JSON with `from-json`.

```raku
use Dusk::Model::User;
use Dusk::Model::Channel;
use Dusk::Model::Message;
use Dusk::Model::Guild;

my $user = Dusk::Model::User.from-json({
    id       => '123',
    username => 'dusk',
});

my $channel = Dusk::Model::Channel.new(
    id   => '456',
    name => 'general',
);

my $message = Dusk::Model::Message.new(
    id         => '789',
    content    => 'Hello!',
    author     => $user,
    channel-id => '456',
);

my $guild = Dusk::Model::Guild.from-json({
    id       => '012',
    name     => 'Dusk Test',
    owner-id => '123',
});
```

Available model classes are listed in `META6.json` under `Dusk::Model::*`.
Each accepts its Discord fields as constructor arguments and exposes
`from-json`.

### Enums

```raku
use Dusk::Enum;

my $channel-type = ChannelType::GuildText;   # 0
my $activity     = ActivityType::Listening;  # 2
my $flags        = MessageFlags::Ephemeral;  # 64
my $permission   = Permission::SendMessages; # 2048
my $verification = VerificationLevel::High;
```

Exported enum types include `ActivityType`, `ChannelType`, `MessageFlags`,
`Permission`, and `VerificationLevel`. `Dusk::Model::Message` also exports
`MessageType`.

---

## Errors

### Dusk::Error

`Dusk::Rest::Client` throws these exception classes:

| Class | Trigger |
|---|---|
| `Dusk::Error::Unauthorized` | HTTP 401 |
| `Dusk::Error::Forbidden` | HTTP 403 |
| `Dusk::Error::NotFound` | HTTP 404 |
| `Dusk::Error::RateLimit` | Rate limit metadata |
| `Dusk::Error::APIError` | Any other non-2xx response |

```raku
use Dusk::Error;

try {
    my $me = await $rest.request(Dusk::Rest::Endpoint.get-users-me());
    CATCH {
        when Dusk::Error::Unauthorized { say 'Invalid token' }
        when Dusk::Error::Forbidden    { say 'Missing permissions' }
        when Dusk::Error::NotFound     { say "Missing: {.path}" }
        when Dusk::Error::APIError     { say "HTTP {.status}" }
    }
}
```

Voice-specific errors: `Dusk::Error::LibsodiumNotFound`,
`Dusk::Error::FfmpegNotFound`, `Dusk::Error::VoiceUDPDiscoveryFailed`, and
`Dusk::Error::VoiceSessionTimeout`.

---

## Further Reading

- [README.md](../README.md)
- [Internal Architecture](./INTERNALS.md)
- Endpoint catalog: `lib/Dusk/Rest/Endpoint/*.rakumod`
