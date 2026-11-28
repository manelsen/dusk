# Dusk recovery PRD

Status: all epics are implemented. E4 covers heartbeat sequence, real reconnect, zombie callback, Voice handshake, and session-ready signaling. E7 uses local fixtures, has no wall-clock assertions, and documents that the native parser fills only `id` and `name`. Integration tests that need `DISCORD_BOT_TOKEN` pass, and `t/99-integration-complete.t` has its plan aligned at 29 assertions. The full suite is 49 of 49 test files passing. `t/fixtures/official/` comes from the Discord API documentation and is regenerated with `tools/extract-official-fixtures.raku`. `t/fixtures/live/` holds sanitized responses captured through `tools/capture-live-fixtures.raku` and is exercised by `t/49-live-fixtures.t`. Updated: 2026-11-28.

## Goal

Make Dusk installable from `META6.json`, correct on the paths the README promises, and verifiable without a Discord token.

## Non-goals

- New Discord API endpoints.
- Renaming public HTTP methods.
- Rewriting the native simdjson prototype.
- Publishing Dusk to the ecosystem.

## Verified starting point

Rakudo 2026.11 and zef 1.1.4 are active. Cro::HTTP 0.8.13, Cro::WebSocket 0.8.10, JSON::Fast 0.21.0, and TAP::Harness 0.1.0 are installed and pinned in `META6.json`.

A run of the 41 unit test files produced 338 passing assertions and 213 failures. 204 failures belong to `t/02-endpoint-generated.t`. Integration tests that need `DISCORD_BOT_TOKEN` were not run.

Confirmed defects:

- `META6.json` declares 23 of the 72 modules in `lib/`.
- `Message.from-json` fails on a hash with `embeds`: `expected Hash but got Pair`.
- The default parser returns `Hash` instead of a model, because `if $model && ...` tests a false type object.
- `Role` and `Guild` fail when JSON `null` is assigned to a typed scalar attribute.
- `Dusk::Model::Member` has no `from-json` method, but five call sites use it.
- `lib/Dusk/Model/Poll.rakumod` does not compile: `$jmap` is undeclared.
- `Rest::Client` creates a new HTTP client on every request and sets no timeout.
- The rate limiter keys buckets by a path that already contains IDs.

## Epics

### E1 Packaging and installability

Priority: P0.

Outcome: `zef install .` installs a working library.

Scope:

- Add every `.rakumod` under `lib/` to `provides`.
- Keep dependency versions pinned and add `test-depends`.
- Align the project version in `META6.json`, `CHANGELOG.md`, `docs/API_REFERENCE.md`, and the `User-Agent` header.
- Add the MIT `LICENSE` file that `README.md` links.
- Document the test command that works without `prove6`.

Acceptance criteria:

- A test reads `META6.json` and asserts that every module in `lib/` is declared and every declared path exists.
- No `use Dusk::...` in `lib/` points to a module outside `provides`.
- The version string is identical in `META6.json` and the `User-Agent` header.
- `LICENSE` exists and contains the MIT text.

Verification: `raku -Ilib t/00-meta.t` and `zef install . --dry-run` if supported.

### E2 Model hydration correctness

Priority: P0.

Outcome: `from-json` builds typed models from real Discord payloads, including arrays and `null`.

Scope:

- Fix array attributes lost by `self.bless(|%args)` in every model that uses it.
- Map JSON `null` to the type object or a default accepted by the attribute, instead of `Any`.
- Add `Member.from-json` and use it at its five call sites.
- Fix the default parser so a supplied model produces that model.
- Make `lib/Dusk/Model/Poll.rakumod` compile.

Acceptance criteria:

- `Message.from-json` with one embed returns an `Embed` object, not a `Pair` or nested `Array`.
- `Message.from-json` with `attachments => []` returns an empty array.
- `Guild.from-json` with `"icon": null` and `"verification_level": null` succeeds.
- `Interaction.from-json` with a `member` returns a `Member` model.
- `Dusk::Internal::Parser.new.parse(%data, :model(Dusk::Model::Guild))` returns a `Guild`.
- `raku -Ilib -c lib/Dusk/Model/Poll.rakumod` succeeds.

Verification: focused tests in `t/01-models.t`, `t/23-model-interaction.t`, `t/24-model-moderation.t`, and `t/32-crash-safety.t`.

### E3 REST client and rate limiting

Priority: P0.

Outcome: the REST edge reuses connections, fails with the original error, and limits requests by Discord bucket.

Scope:

- Create one `Cro::HTTP::Client` per `Dusk::Rest::Client` and set a timeout.
- Preserve the original exception when `CATCH` sees an error outside `X::Cro::HTTP::Error`.
- Key rate-limit buckets by the route template and persist the `x-ratelimit-bucket` mapping.
- Remove buckets that are no longer used.
- Run the model parser on the mock path when `target-model` is set.

Acceptance criteria:

- A client with two requests constructs one HTTP client.
- A failed request throws the original error type.
- Two calls to `/channels/1/messages` and `/channels/2/messages` share one bucket after the server returns the same bucket hash.
- The mock path returns the model named by `target-model`.

Verification: `t/03-client.t`, `t/06-rate-limit.t`, `t/29-rate-limiter.t`, `t/30-proactive-rate-limit.t`, and `t/04-rest-flow.t`.

### E4 Gateway and Voice lifecycle

Priority: P1.

Outcome: heartbeat, reconnect, and voice connect follow the Discord protocol in the real path.

Scope:

- Update the heartbeat sequence from each dispatched event.
- Close the socket and break the connect promise when the zombie timer fires.
- Reconnect the socket on `OP_RECONNECT` instead of resuming on the dead connection.
- Return from `Voice::Gateway.connect` when READY arrives, so `Voice::Client.connect` reaches IP discovery.
- Replace the 100 ms secret-key poll with a promise signaled at OP 4.

Acceptance criteria:

- Two dispatched events produce two different heartbeat sequence values.
- `OP_RECONNECT` opens a new connection.
- `Voice::Client.connect` completes with a session ready signal and does not rely on `heartbeat-interval > 0`.
- No loop sleeps while waiting for the secret key.

Verification: `t/08-gateway-payload.t`, `t/09-gateway-events.t`, `t/13-voice-gateway-bridge.t`, `t/14-voice-gateway.t`, and `t/15-voice-udp.t`.

### E5 Test suite and generators

Priority: P0.

Outcome: the suite has one authoritative endpoint test file and all remaining tests fail for real code defects.

Scope:

- Remove `t/02-endpoint-generated.t`. It repeats `t/02-endpoint.t` and compares raw templates with interpolated paths.
- Remove `generate_endpoint_class.pl`, `generate_endpoints_tests.pl`, and `sync_endpoints.pl`. They read an input file that is not in the repo, disagree on method names, and overwrite `Endpoint.rakumod` with a monolithic class. `t/02-endpoint.t` is the authoritative endpoint test.
- Update the tests that call `.new` with snake_case keys to call `.from-json`.
- Replace the absolute fixture path in `t/31`, `t/33`, and `t/34` with `t/fixtures/gateway_guild_create.json`.

Acceptance criteria:

- `t/02-endpoint.t` is the only endpoint test file.
- No generator script remains that writes `lib/Dusk/Rest/Endpoint.rakumod`.
- No test file contains `/home/micelio/git/Accord.jl`.
- The unit suite reports zero failures except for defects tracked in another epic.

Verification: run all files in `t/` except the integration files.

### E6 Documentation and hygiene

Priority: P1.

Outcome: examples compile and the repo contains no operational data or stale version claims.

Scope:

- Fix `README.md`, `docs/API_REFERENCE.md`, `docs/INTERNALS.md`, and `examples/`.
- Correct the `body => { ... }` example, `speak()`, enum names, and intent names.
- Remove `curl_result.txt` and `mock_test_output.txt` from version control.
- Remove token-prefix prints from smoke scripts and fix their `use lib` paths.
- Resolve or remove the `.docs` gitlinks that have no `.gitmodules`.

Acceptance criteria:

- Every code block in `README.md` that calls Dusk uses an existing method and signature.
- No tracked file contains a Discord token prefix or real channel ID.
- `git submodule status` succeeds or no gitlink remains.

Verification: `git ls-files` plus a compile check of each example with `raku -Ilib -c`.

### E7 Benchmarks and performance claims

Priority: P2.

Outcome: benchmark numbers are reproducible and compare equal work.

Scope:

- Use the fixture in `t/fixtures/` for all three parser benchmarks.
- Document that the native parser only extracts `id` and `name`.
- Replace wall-clock assertions with reported diagnostics.
- Mark `war_mode_marathon.log` as historical and stop citing its throughput.

Acceptance criteria:

- Every benchmark runs on a clean checkout.
- Each benchmark states which fields the parser fills.
- No test asserts a duration bound.

Verification: run `t/31`, `t/33`, `t/34`, `t/35`, and `t/36`.

## Delivery order

E1, E2, E5, E3, E4, E6, E7. Each epic lands documentation, a failing test, the production fix, and a passing test run before the next epic starts.

## Definition of done

All acceptance criteria pass from a clean checkout with Rakudo 2026.11. The only tests skipped are the integration files that require `DISCORD_BOT_TOKEN`. Every claim in `README.md` and `docs/` matches the code at that commit.
