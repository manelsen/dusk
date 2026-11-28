# Dusk

> Idiomatic Raku wrapper for the Discord API v10, providing support for REST, Gateway, Voice, and a high-level bot client.

[![License: MIT](https://img.shields.io/badge/License-MIT-blue.svg)](LICENSE)

## Installation

```
zef install Dusk
```

Or from source:

```
git clone https://github.com/manelsen/dusk.git
cd dusk
zef install .
```

## Quick Start

`Dusk::Client` owns the REST client, the gateway connection, the event dispatcher, and the cache. Create it once, then use its parts.

```raku
use Dusk::Client;
use Dusk::Rest::Endpoint;

my $client = Dusk::Client.new(token => 'example-token');

# Build a route, then send it with $client.rest.request($route).
my $route = Dusk::Rest::Endpoint.get-users-me();
say "GET {$client.rest.base-url}{$route.path}";

# Uncomment with a real token and network access:
# my $me = await $client.rest.request($route);
# say "Logged in as: {$me<username>}";
```

## Gateway and Events

The cache is already connected to the dispatcher. Subscribe to typed events through the dispatcher's `Supply` methods.

```raku
use Dusk::Client;
use Dusk::Gateway::Intents;

my $client = Dusk::Client.new(
    token   => 'example-token',
    intents => GUILDS +| GUILD_MESSAGES +| MESSAGE_CONTENT,
);

$client.dispatcher.on-message-create.tap: -> $event {
    say "{$event.message.author.username}: {$event.message.content}";
};

say "Cached guilds: {$client.cache.guild-count}";

# Connect and wait for the READY event with a real token:
# await $client.connect;
# await $client.await-ready;
```

## Lifecycle

`disconnect` stops the gateway and the cache listeners. `shutdown` also closes the REST client's HTTP connection.

```raku
use Dusk::Client;

my $client = Dusk::Client.new(token => 'example-token');

$client.disconnect;
$client.shutdown;
say "Shut down {$client.gist}";
```

## Features

- **High-level client** — `Dusk::Client` wires REST, gateway, dispatcher, and cache together
- **REST API** — Comprehensive endpoint mapping to typed `Route` objects
- **Gateway Support** — WebSocket connection with typed events via `Dispatcher`
- **Voice Support** — Audio transmission, UDP connection, and encryption (`xchacha20_poly1305`)
- **Async by default** — all network operations and event handlers use `Promise` and `Supply`
- **Rate limit handling** — proactive per-bucket limiting with `Retry-After` handling on HTTP 429
- **Functional core / effectful edge** — pure Models and Routes, side effects isolated in the clients
- **Modern security** — `xchacha20_poly1305` encryption for Voice and strict token protection

## Architecture

```
(Your Code) ──→ Dusk::Client (Facade)
                     │
      ┌──────────────┼──────────────┬──────────────┐
      ▼              ▼              ▼              ▼
 Dusk::Rest::Client  Gateway::Connection  Gateway::Dispatcher  Dusk::Cache
      │                                     │
      ▼                                     ▼
 Dusk::Rest::Endpoint                  Dusk::Event::Events
      │
      ▼
 Dusk::Model::* (Core)
```

| Layer | Module | Role |
|-------|--------|------|
| **Facade** | `Dusk::Client` | Lifecycle, defaults, cache wiring |
| **Core (Pure)** | `Dusk::Model::User`, `Channel`, `Message`, `Guild` | Immutable value objects |
| **Core (Pure)** | `Dusk::Rest::Endpoint` | Route builder |
| **Core (Pure)** | `Dusk::Rest::Route` | HTTP method + path carrier |
| **Edge** | `Dusk::Rest::Client` | HTTP execution, auth, proactive rate limiting |
| **Edge** | `Dusk::Gateway::Connection` | Gateway WebSocket and session lifecycle |

## Error Handling

```raku
use Dusk::Error;

sub fetch($client, $route) {
    try {
        return await $client.rest.request($route);
        CATCH {
            when Dusk::Error::Unauthorized { say "Invalid token!" }
            when Dusk::Error::Forbidden    { say "Missing permissions!" }
            when Dusk::Error::NotFound     { say "Resource not found: {.path}" }
            when Dusk::Error::RateLimit    { say "Rate limited, retry after {.retry-after}s" }
            when Dusk::Error::APIError     { say "API error: HTTP {.status}" }
        }
    }
}
```

## Documentation

- [API reference](docs/API_REFERENCE.md)
- [Internal architecture](docs/INTERNALS.md)

## Testing

Rakudo 2026.11 and zef 1.1.4 are required. Run each unit test file with `raku`:

```
for t/*.t; do raku -Ilib "$t"; done
```

Skip `t/05-integration.t`, `t/43-*.t`, and `t/99-*.t`. These files need `DISCORD_BOT_TOKEN` in `.env` and network access.

## Roadmap

| Version | Status | Focus |
|---------|--------|-------|
| `0.1.x` | ✅ | REST API basic wrapper |
| `0.2.x` | ✅ | Gateway WebSocket & Heartbeat |
| `0.3.0` | ✅ | Voice Support (UDP/RTP) & Proactive Rate Limiting |
| `0.4.0` | 🔄 | 100% Gateway Event Coverage & Exhaustive REST API mapping |
| `0.5.0` | 🔄 | Interaction Framework (Buttons, Select Menus, Modals) |
| `0.6.0` | 🔄 | High-level client, multipart, pagination, typed models |
| `1.0.0` | ⏳ | Production Stable Release |

## License

MIT
