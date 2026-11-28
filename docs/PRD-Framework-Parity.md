# Dusk framework parity PRD

Status: complete. All seven epics landed. `provides` now declares 85 modules, and `Dusk::Client` exposes `command-tree`, `view-registry`, `permissions`, and `shard-manager`. The full suite passes 68 of 68 test files. The DAVE live harness skips without explicit environment variables and remains a manual acceptance step. Updated: 2026-11-28.

## Goal

Close the gaps from `reports/Lacunas do Dusk frente wrappers.md` that remain after the bot-ready and DAVE epics. Each epic gives the bot author one task they can finish through the public API: sync commands, answer "can this moderator do this here", keep a button alive after a restart, render a modern form, and run more than one shard.

## Non-goals

- Full API coverage. Dusk already has 241 routes.
- Proving DAVE in a live call with another participant.
- Changing the transport, the rate limiter, or the DAVE frame format.

## Parallel work rules

Each epic owns a disjoint set of files. Do not edit another epic's files, `META6.json`, `docs/PRD*.md`, `.env`, or an existing test file. The coordinator regenerates `provides`, wires the new modules into `Dusk::Client`, and runs the full suite.

Every epic follows documentation first, then a failing test, then the production change, then a passing test. Do not use the Discord token or the network. Add exactly one new test file with the name listed below.

## Epics

### E1 Typed list returns and cache collections

Owner: `lib/Dusk/Model/**/*.rakumod`, `lib/Dusk/Rest/Endpoint/**/*.rakumod`, `lib/Dusk/Cache.rakumod`. Test: `t/62-typed-returns.t`.

Outcome: list routes return models, and the cache can answer questions without a network call.

Acceptance criteria:

- Routes for messages, guild members, guild roles, and guild channels accept `:model` and hydrate each item through the model declared by `target-model`.
- `Dusk::Cache` has dedicated collections for members and roles, keyed by guild id, with update and delete paths.
- `Dusk::Cache.role-for`, `.member-for`, and `.channel-for` return typed models.
- Existing endpoint and hydration tests still pass.

### E2 Command tree synchronization

Owner: `lib/Dusk/Interaction/CommandTree.rakumod` (new). Test: `t/63-command-tree.t`.

Outcome: a bot can register, update, and remove commands without manual HTTP work.

Acceptance criteria:

- `Dusk::Interaction::CommandTree` owns the command registry and exposes `add`, `remove`, `sync`, and `clear`.
- `sync` fetches current commands, computes the difference, and calls the bulk overwrite routes with arrays.
- `clear` sends an empty array, which removes all commands from the target scope.
- Global and guild scope are selected by an optional `guild-id`.
- An injected mock REST client records the payloads for assertions.

### E3 Effective permissions

Owner: `lib/Dusk/Permission.rakumod` (new). Test: `t/64-permissions.t`.

Outcome: the bot can answer "can this member run this action in this channel".

Acceptance criteria:

- `Dusk::Permission.resolve($member, $channel, $guild, :$roles)` returns a permissions value with named checks.
- The resolver applies `@everyone`, role grants, role denies, channel overwrites, and administrator and owner shortcuts.
- The resolver is pure: it reads models and does not call the network.
- `can($permission)` works for a named permission from `Dusk::Enum`.
- Missing roles or overwrites are treated as empty, not as an error.

### E4 Persistent views and collectors

Owner: `lib/Dusk/Interaction/ViewRegistry.rakumod` (new). Test: `t/65-views.t`.

Outcome: a component keeps working after a restart, and a temporary interaction has an explicit lifetime.

Acceptance criteria:

- A registry binds `custom_id` or an exact `custom_id` to a handler and survives being rebuilt from stored bindings.
- Bindings carry an optional expiry; expired bindings are ignored.
- A collector waits for a matching interaction with a filter and stops when the message or channel disappears.
- The registry does not own the router or the message store. Those are injected.

### E5 Remaining Components V2 builders

Owner: `lib/Dusk/Component/V2.rakumod`, `lib/Dusk/Interaction/V2.rakumod`. Test: `t/66-components-v2.t`.

Outcome: a bot can render the container, media gallery, and file upload shapes used by current apps.

Acceptance criteria:

- Builders for Container, Media Gallery, and modal File Upload.
- Radio and checkbox controls serialize with the documented component types.
- Output keeps the existing `IS_COMPONENTS_V2` flag behaviour.
- Invalid shapes fail at build time with a clear message.

### E6 Shard manager

Owner: `lib/Dusk/Gateway/ShardManager.rakumod` (new). Test: `t/67-shards.t`.

Outcome: a large bot can open several shards without exceeding `max_concurrency`.

Acceptance criteria:

- A manager reads shard count, `max_concurrency`, and the resume URL from injected gateway information.
- It creates one connection per shard and schedules `IDENTIFY` through a limiter that respects `max_concurrency`.
- Restarting one shard leaves the others running.
- Health is reported per shard.
- No gateway connection code is edited. The manager composes the existing `Connection`.

### E7 Voice acceptance harness

Owner: `tools/voice-acceptance.raku` (new), `docs/ACCEPTANCE-VOICE.md` (new). Test: `t/68-dave-acceptance.t` (new).

Outcome: the remaining DAVE risk has a repeatable manual procedure instead of a vague promise.

Acceptance criteria:

- The document lists the exact steps: two clients, a common voice channel, a participant joining and leaving, a protocol downgrade check.
- The script runs only when explicit environment variables for a test channel are present.
- The test skips cleanly when those variables are absent and never reads `.env` automatically.
- The harness asserts DAVE active, speaking sent, and a decoded frame from the other client.

## Delivery

All seven epics run in parallel. The coordinator merges their results, regenerates `META6.json`, wires the new public objects into `Dusk::Client` where useful, runs the full suite, and reports what still needs a live environment.
