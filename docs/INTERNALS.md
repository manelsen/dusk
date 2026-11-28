# Dusk internal architecture

## JSON mapping

`Dusk::Util::JSONTraits` exports `jmap(Hash $data)`. The function maps Discord `snake_case` keys to Raku `kebab-case` attribute names. It skips `null` values and keeps arrays as arrays. Color strings in hexadecimal form become integers.

Models call `jmap` from `from-json` and pass the result to `new`. There are no attribute traits for JSON mapping.

```raku
use Dusk::Util::JSONTraits;

unit class Dusk::Model::Example is export;

has Str $.guild-id = '';

method new(*%args) { self.bless(|%args) }
method from-json($data) { self.new(|jmap($data)) }
```

Nested models are hydrated in `TWEAK`. A missing `null` field keeps the attribute default.

## Parser modes

`Dusk::Internal::Parser` has three adapters.

| Mode | Implementation | Fields filled |
|------|----------------|---------------|
| `ModeRaku` | JSON::Fast plus `from-json` on the model | All fields declared by the model |
| `ModeNQP` | NQP-side hydration | All fields handled by that adapter |
| `ModeNative` | C++ simdjson shim through NativeCall | `id` and `name` only |

`ModeNative` is a proof of concept. It does not hydrate `members`, `channels`, `roles`, or `verification_level`. Throughput numbers from `ModeNative` measure less work than numbers from `ModeRaku` or `ModeNQP`. Do not compare them as equal parsers.

The native library path comes from `DUSK_NATIVE_LIB`. When the variable is not set, the parser looks for `ext/simdjson/libdusk_native.so` relative to the working directory.

## DAVE

`Dusk::Voice::Dave` tracks the DAVE negotiation: protocol version, MLS epoch, transition ids, and the server opcodes 21, 22, 24, 25, 27, 29, and 30. Client opcodes 23, 26, 28, and 31 are emitted as binary WebSocket frames. Media frames use the documented layout: ciphertext, an 8-byte truncated AES-GCM tag, a ULEB128 nonce, no unencrypted ranges, a one-byte supplemental size, and the `0xFAFA` marker.

The cryptographic provider is a role. `Dusk::Voice::Dave::NativeProvider` binds the C API of `libdave` through NativeCall. Tests can inject another provider. Discord requires DAVE for ordinary voice channels since March 2026, with stage channels as the exception.

## Bot framework objects

`Dusk::Client` composes four objects that own state separately from the transport. `Dusk::Interaction::CommandTree` owns the command registry and syncs it through the bulk overwrite routes. `Dusk::Interaction::ViewRegistry` owns persistent `custom_id` bindings and collectors; the router and store are injected. `Dusk::Permission` resolves effective permissions from models without a network call. `Dusk::Gateway::ShardManager` owns shard connections and schedules `IDENTIFY` within `max_concurrency`.

List routes for messages, members, roles, and channels hydrate models by default. `:model(False)` keeps the raw response. The cache holds dedicated member and role collections per guild.

## Fixtures

`t/fixtures/official/` holds examples extracted from the Discord API documentation. `t/fixtures/official/README.md` records the source, license, and regeneration command. `t/fixtures/gateway_guild_create.json` wraps the official guild example in a `GUILD_CREATE` dispatch so the benchmarks do not depend on a fixture from another project. `t/48-fixtures.t` checks every file in the pack.

`t/fixtures/live/` holds sanitized responses captured from the Discord API through `tools/capture-live-fixtures.raku`. Snowflake IDs and emails are replaced before the files are written. `t/49-live-fixtures.t` hydrates them into models without network access.

## Rate limits

`Dusk::Rest::RateLimiter` keys buckets by route template. Snowflake IDs and query strings are removed from the key. A bucket hash returned in `x-ratelimit-bucket` is stored and reused for other IDs on the same route. Buckets idle for more than one hour are removed.
