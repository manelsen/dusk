# Manual voice acceptance: DAVE with two clients

Status: manual acceptance procedure. Updated: 2026-11-28.

This document is the repeatable procedure for the remaining DAVE risk. It
covers a real voice call with two clients, a participant joining and leaving,
and a check that the call does not silently downgrade the DAVE protocol.

The automated part is `tools/voice-acceptance.raku`. It joins a test voice
channel as the bot, waits for DAVE, speaks, and records a frame from the other
client. `t/68-dave-acceptance.t` runs the same harness and skips when the test
channel is not explicitly configured.

This procedure is not part of CI. It uses the network, a real bot token, and a
second Discord client.

## What the harness proves

- `dave-supported`: the voice gateway found a DAVE provider (normally
  `libdave` through `DUSK_DAVE_LIB`).
- `dave-active`: the server executed a DAVE transition with protocol version 1
  or newer, and the session is still active at the end of the window.
- `dave-downgraded`: a later `execute-transition` dropped below a protocol
  version the call had already reached, or DAVE became inactive after it had
  been active. An initial version `0` before the MLS upgrade is normal. Any
  downgrade fails the run.
- `speaking-sent`: the bot sent OP 5 `SPEAKING=1` before sending media, and
  `SPEAKING=0` afterwards.
- `decoded-frame`: the receiver decoded at least one frame from a user other
  than the bot. "Decoded" here means the RTP layer and the DAVE layer both
  decrypted the packet. PCM decoding is optional in Dusk and is not required
  for this acceptance.
- `peer`: the other client joined the same channel and later left it.

## Prerequisites

1. A Discord guild where you can create a private voice channel.
2. A bot application with the `Connect` and `Speak` permissions on that
   channel. The bot must not be deafened when it joins.
3. The bot token. Keep it out of shell history where possible.
4. A second client, for example the Discord desktop app signed in as a human,
   or a second bot client.
5. `libdave` built locally:
   - Default path: `ext/libdave/libdave.so`.
   - Override with `DUSK_DAVE_LIB=/absolute/path/to/libdave.so`.
   - If the library is missing, `dave-supported` is false and the harness
     fails before the call matters.
6. A quiet channel. Do not use a production voice channel.

## Step 1: prepare the common voice channel

1. Create a private voice channel in the test guild.
2. Give the bot `View Channel`, `Connect`, and `Speak`.
3. Give the second client `View Channel`, `Connect`, and `Speak`.
4. Copy the channel ID. A voice channel has type `2`.

The harness derives the guild ID from the channel through
`GET /channels/{channel_id}`. It derives the bot user ID through
`GET /users/@me`.

## Step 2: export the configuration explicitly

The harness does not read `.env` and does not fall back to
`DISCORD_BOT_TOKEN`. Export the two required variables in the shell that runs
the harness:

```sh
export DUSK_TEST_VOICE_TOKEN='<bot token>'
export DUSK_TEST_VOICE_CHANNEL='<voice channel id>'
```

Optional settings:

| Variable | Default | Meaning |
| --- | --- | --- |
| `DUSK_TEST_VOICE_SECONDS` | `30` | Media/listening window in seconds. |
| `DUSK_TEST_VOICE_TIMEOUT` | `20` | Wait for gateway, voice state, server update, and DAVE activation. |
| `DUSK_TEST_VOICE_AUDIO` | empty | Path to an OGG/Opus or other ffmpeg-readable file. When empty, the harness sends Opus silence frames. |
| `DUSK_DAVE_LIB` | `ext/libdave/libdave.so` | Native DAVE provider path. |

When either required variable is absent or empty, the harness exits with code
`2` before opening any network connection:

```sh
env -u DUSK_TEST_VOICE_CHANNEL -u DUSK_TEST_VOICE_TOKEN \
  raku -Ilib tools/voice-acceptance.raku
# voice-acceptance: refusing to run ... (exit 2)
```

## Step 3: start the harness

In terminal A:

```sh
cd /path/to/Dusk
export DUSK_TEST_VOICE_TOKEN='<bot token>'
export DUSK_TEST_VOICE_CHANNEL='<voice channel id>'
raku -Ilib tools/voice-acceptance.raku
```

Progress messages go to stderr. The final JSON report goes to stdout.

Expected progress:

1. `gateway READY`
2. `voice state + server update`
3. `voice connected`
4. `DAVE active (version 1)`
5. `waiting for peer audio`

If the script exits before step 4, see Troubleshooting.

## Step 4: join with the second client

In terminal B, or in the Discord desktop app:

1. Join the same voice channel with the second client.
2. Confirm that the bot appears in the channel.
3. Wait until the harness prints `peer joined` (if the client joined after the
   harness started).
4. Speak or play audio from the second client for at least 3 seconds.
5. Confirm that the harness prints `decoded frame from peer`.

If the second client joined before the harness, `peer joined` may not appear,
but `decoded frame from peer` must still appear.

## Step 5: test participant leave and rejoin

1. Disconnect the second client from the channel.
2. Confirm that the harness prints `peer left`.
3. Rejoin the channel with the second client.
4. Speak again.
5. Confirm that new frames from the second client arrive after the rejoin.

This checks that the SSRC mapping follows a new `OP 5 SPEAKING` notification
after the participant returns, instead of keeping a stale mapping.

## Step 6: check for a protocol downgrade

The harness records every `dave.execute` event and its protocol version.

1. Let the call run for at least the configured window with both clients
   connected.
2. Inspect the final report:

```json
"dave-protocol-version": 1,
"dave-execute-versions": [1],
"dave-active": true,
"dave-downgraded": false
```

3. A healthy call has a version of `1` or newer, stays active, and reports
   `dave-downgraded: false`.
4. A downgrade is a transition back to version `0` (or below a version the
   call already reached), or DAVE becoming inactive after it was active. In
   that case the report has `"dave-downgraded": true`, the harness exits `1`,
   and `t/68-dave-acceptance.t` fails.
5. To exercise the check, join with a client that does not advertise DAVE while
   the call is running, if your client can disable DAVE. Do not fake the
   result by editing the session state. The acceptance is about what the real
   server negotiates.

Do not treat a downgrade as a pass. Record the `dave-execute-versions` array and
the Discord client versions in the acceptance note.

## Step 7: run the automated wrapper

With the variables still exported, run:

```sh
raku -Ilib t/68-dave-acceptance.t
```

The test starts the same harness and asserts:

- `dave-supported` and `dave-active` are true.
- `dave-downgraded` is false.
- `speaking-sent` is true.
- `decoded-frame.from-other-client` is true, the frame was decrypted inside an
  active DAVE session, and the payload is non-empty.

The peer join and leave events are reported in the JSON; they are evidence for
the manual steps, not a hard test requirement, because the second client may
already be in the channel when the harness starts.

Without the two required variables the test is a clean skip:

```text
ok 1 - # SKIP DUSK_TEST_VOICE_CHANNEL and DUSK_TEST_VOICE_TOKEN are not set; live DAVE acceptance not run
```

## Step 8: stop and clean up

1. Let the media window end. The harness sends OP 5 `SPEAKING=0`, leaves the
   channel, and closes the voice and gateway sockets.
2. Disconnect the second client.
3. Unset the variables:

```sh
unset DUSK_TEST_VOICE_TOKEN
unset DUSK_TEST_VOICE_CHANNEL
unset DUSK_TEST_VOICE_SECONDS
unset DUSK_TEST_VOICE_TIMEOUT
unset DUSK_TEST_VOICE_AUDIO
```

4. Keep the JSON report with the acceptance note, but redact the token. The
   harness never prints the token and redacts it from error messages.

## Reading the report

```json
{
  "ok": true,
  "channel-id": "123",
  "guild-id": "456",
  "bot-user-id": "789",
  "dave-supported": true,
  "dave-active": true,
  "dave-protocol-version": 1,
  "dave-epoch": 1,
  "dave-downgraded": false,
  "dave-execute-versions": [1],
  "dave-invalid-events": [],
  "speaking-sent": true,
  "speaking-stopped": true,
  "decoded-frame": {
    "from-other-client": true,
    "user-id": "987",
    "ssrc": 1234,
    "bytes": 42,
    "decoded": false,
    "dave-active": true,
    "dave-frames": 37,
    "count": 37
  },
  "peer": {
    "joined": true,
    "left": true,
    "user-ids": ["987"]
  },
  "frames-from-other-clients": 37,
  "duration-seconds": 30,
  "started-at": "2026-11-28T12:00:00Z",
  "finished-at": "2026-11-28T12:00:35Z",
  "errors": []
}
```

`decoded: false` means no optional PCM decoder was injected. The `bytes` field
is the DAVE-decrypted Opus payload, which is the acceptance requirement. If you
need PCM, inject a decoder in `Dusk::Voice::Receiver`; the harness does not
pretend that the Opus bytes are PCM.

## Troubleshooting

| Symptom | Likely cause | Action |
| --- | --- | --- |
| Exit `2`, `refusing to run` | Required variable missing or empty | Export both variables in the same shell. Do not create `.env`. |
| `timed out waiting for gateway READY` | Invalid token or gateway blocked | Check `DUSK_TEST_VOICE_TOKEN`; confirm network access. |
| `timed out waiting for voice state + server update` | Bot lacks `Connect`, or channel ID is wrong | Check permissions and that the channel type is voice. |
| `VoiceSessionTimeout` with code `4006`/`4009` | Expired voice token or session | Re-run; do not reuse an old voice token. |
| `dave-supported` false | `libdave` not found | Set `DUSK_DAVE_LIB` to the built shared library. |
| DAVE never becomes active | Server did not execute a transition, or a peer downgraded the call | Check the report and Discord client versions; keep the failure. |
| `no decoded frame from the other client` | Peer did not speak, or OP 5 mapping missing | Have the peer speak after joining; rejoin and retry. |
| `peer.joined` false | Peer was already in the channel before the harness | Not a failure; use `decoded-frame` as the evidence. |
| `decoded-frame.bytes` is zero | Empty Opus payload or decryption failure | Check that DAVE is active and the peer is actually sending audio. |

## Security notes

- The token is accepted only from `DUSK_TEST_VOICE_TOKEN`.
- The harness never reads `.env`, never prints the token, and redacts it from
  error messages.
- Do not put the token in a report, issue, or commit.
- Use a dedicated test guild and a private voice channel.
