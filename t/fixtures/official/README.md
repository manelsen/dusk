# Official Discord API fixtures

The JSON files in this directory come from the ` ```json ` examples in `developers/resources/*.mdx` in the Discord API documentation.

- Source: https://github.com/discord/discord-api-docs
- License: Creative Commons Attribution-ShareAlike 4.0 International. See the `LICENSE` file in that repository.
- Extracted: 2026-11-28

Each file keeps the example text unchanged. Examples are illustrative. Some contain partial objects, `null` fields, or response bodies rather than complete Discord payloads. `_manifest.json` maps each file to its source document and line.

Regenerate the pack from a checkout of the documentation:

```
raku tools/extract-official-fixtures.raku <docs-checkout> t/fixtures/official
```

## Gateway envelope

`t/fixtures/gateway_guild_create.json` is not copied from the docs. It wraps the guild example in `guild-11.json` in a `GUILD_CREATE` dispatch envelope so the parser benchmarks use a fixture owned by this repository:

```
[ { "op": 0, "s": 1, "t": "GUILD_CREATE", "d": <guild-11.json> } ]
```
