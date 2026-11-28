# Dusk bot ready PRD

Status: nine epics landed, then DAVE was added after the protocol review. `provides` now declares 81 modules. `Dusk::Voice::Dave` handles the gateway state machine and frame format, and `Dusk::Voice::Dave::NativeProvider` binds the official libdave C library. The full suite passes 61 of 61 test files, including integration and native DAVE checks. Updated: 2026-11-28.

## Goal

Turn Dusk from a REST catalog into a usable bot framework. Close the Stage 1 blockers from `reports/Lacunas do Dusk frente wrappers.md`: file upload, pagination, gateway lifecycle, interaction routing, voice protocol basics, typed models, and a high-level client.

## Non-goals

- DAVE end-to-end encryption.
- Components V2 and modals V2.
- Monetization models and 2026 search/permission endpoints.
- "100% API coverage" as a target. Dusk already has 241 routes.

## Parallel work rules

Each epic owns a disjoint set of files. Do not edit a file owned by another epic. Do not edit `META6.json`, `docs/PRD*.md`, the `.env` file, or test files that belong to another epic. The coordinator regenerates `provides` and runs the full suite after all epics land.

Every epic follows documentation first, then a failing test, then the production change, then a passing test. Each epic adds exactly one new test file with the name listed below. Do not use the Discord token in tests.

## Epics

### E1 REST transport: multipart and query

Owner: `lib/Dusk/Rest/Route.rakumod`, `lib/Dusk/Rest/Client.rakumod`, `lib/Dusk/Rest/RateLimiter.rakumod`. Test: `t/50-rest-transport.t`.

Outcome: the client sends files and builds query strings correctly.

Acceptance criteria:

- `Dusk::Rest::Route` accepts `:query` and encodes keys and values for URLs. Boolean values become `true` and `false`.
- The client builds a multipart body with `payload_json` and `files[n]` when a route carries files.
- The client sets the content type with the multipart boundary.
- The mock path exposes the encoded body for assertions.
- Existing `t/03`, `t/04`, `t/06`, `t/29`, `t/30`, and `t/46` still pass.

### E2 Pagination on list endpoints

Owner: `lib/Dusk/Rest/Endpoint/**/*.rakumod`. Test: `t/51-pagination.t`.

Outcome: list routes accept cursor parameters as documented by Discord.

Acceptance criteria:

- Messages, guild members, bans, audit logs, and archived threads accept `limit`, `before`, and `after` where the API defines them.
- Query strings are appended to the route path and do not corrupt the path assertions in `t/02-endpoint.t`.
- One iterator helper walks pages for messages and members using the returned list length as the stop condition.

### E3 Gateway lifecycle and cache

Owner: `lib/Dusk/Gateway/**/*.rakumod`, `lib/Dusk/Cache.rakumod`. Test: `t/52-gateway-scale.t`.

Outcome: the gateway identifies with shard metadata, resumes correctly, and keeps the cache in sync.

Acceptance criteria:

- Identify payloads carry `shard` and optional `presence` fields.
- A `GET /gateway/bot` result drives shard count and `max_concurrency`.
- Resume uses `resume_gateway_url` and keeps session id and sequence.
- Zombie and reconnect paths close the old socket before opening a new one.
- Cache handles create, update, and delete events and resyncs after `RESUMED`.

### E4 Interaction runtime

Owner: `lib/Dusk/Interaction/**/*.rakumod`. Test: `t/53-interactions.t`.

Outcome: an interaction can be routed to code and answered without manual webhook work.

Acceptance criteria:

- A router dispatches by interaction type and `custom_id`.
- Autocomplete responses use the documented callback data shape.
- Follow-up and edit-original helpers wrap the existing webhook routes.
- Context menus omit `description`.
- Command builders accept `contexts`, `integration_types`, `default_member_permissions`, and subcommand groups beyond one level.

### E5 Voice protocol basics

Owner: `lib/Dusk/Voice/**/*.rakumod`. Test: `t/54-voice.t`.

Outcome: the bot announces speaking and can receive audio.

Acceptance criteria:

- `play` sends OP 5 SPEAKING before the first RTP frame and OP 5 with speaking 0 at the end.
- Select protocol negotiates `aead_xchacha20_poly1305_rtpsize` from the modes returned by READY.
- Incoming RTP frames are mapped by SSRC, decrypted, decoded, and exposed through a sink callback.
- OP 15 media sink wants is available to filter users.
- DAVE remains a documented follow-up, not a silent omission.

### E6 Typed models and coercion

Owner: `lib/Dusk/Model/**/*.rakumod`, `lib/Dusk/Util/JSONTraits.rakumod`. Test: `t/55-models.t`.

Outcome: the models exposed by routes carry the fields the API returns.

Acceptance criteria:

- Model classes for user, channel, message, guild, member, role, interaction, embed, attachment, and component hydrate from the official and live fixtures.
- `Component.from-json` keeps `custom_id`.
- `jmap` does not drop fields that have no matching attribute without recording them.
- Channel and message types are represented by named values instead of raw integers where the enum module already defines them.
- Existing hydration tests still pass.

### E7 High-level client and executable docs

Owner: `lib/Dusk/Client.rakumod` (new), `examples/**/*`, `README.md`, `docs/API_REFERENCE.md`. Test: `t/56-client.t`.

Outcome: a bot can be created and controlled through one object.

Acceptance criteria:

- `Dusk::Client` exposes `rest`, `gateway`, `dispatcher`, and `cache`, plus `connect`, `disconnect`, and `await-ready`.
- Shutdown closes the gateway and the HTTP client.
- Every Raku block in `README.md` runs against the implemented API.
- `docs/API_REFERENCE.md` no longer documents methods that do not exist.
- No example imports a module outside `provides`.

### E8 CI and observability

Owner: `.github/workflows/**/*`, `lib/Dusk/Observability.rakumod` (new), `t/57-observability.t`. Test: `t/57-observability.t`.

Outcome: failures are visible without reading the terminal that started the bot.

Acceptance criteria:

- A CI workflow installs Rakudo, zef, the pinned dependencies, and runs every test file except the ones that need `DISCORD_BOT_TOKEN`.
- `Dusk::Observability` emits structured events for request start and finish, rate-limit waits, gateway reconnect, and voice state changes.
- No module logs a token, an authorization header, or a raw request body.
- The test asserts the event shape with an in-memory sink.

### E9 Components V2, modals and forum channels

Owner: `lib/Dusk/Interaction/V2.rakumod` (new), `lib/Dusk/Component/V2.rakumod` (new), `lib/Dusk/Enum.rakumod`, `t/58-components-v2.t`. Test: `t/58-components-v2.t`.

Outcome: the bot can render the component types used by current Discord apps.

Acceptance criteria:

- Builders for text displays, separators, file displays, section/accessory, and the V2 flag.
- Modal V2 components with labeled inputs and select options.
- `ChannelType` includes `Forum` 15 and `Media` 16.
- Serialization matches the documented payloads for components and flags.
- Existing interaction and endpoint tests are not edited.

## Delivery

All nine epics run in parallel. The coordinator merges their results, regenerates `META6.json` from `lib/`, resolves import-order conflicts, runs the full suite with unit and integration tests, and reports what remains open. Each epic must leave its own test file passing before it reports completion.
