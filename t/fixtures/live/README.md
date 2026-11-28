# Live API fixtures

These files are sanitized responses from Discord API v10, captured with the bot token in the local `.env` through `Dusk::Rest::Client`.

- Captured: 2026-11-28
- File names identify the source endpoints. The manifest records capture time and sanitization rules. No real guild or channel ID is stored.
- Snowflake IDs are replaced with deterministic placeholders starting with `9000`. Email fields are replaced with `user@example.invalid`.
- No token or authorization header is stored.

Regenerate with a valid `DISCORD_BOT_TOKEN` in `.env`:

```
raku -Ilib tools/capture-live-fixtures.raku
```

The capture script skips endpoints that return an error. `messages.json` is an empty list because the bot could not read message history in the captured channel.

`t/49-live-fixtures.t` hydrates these responses into Dusk models without network access.
