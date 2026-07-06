# Visual Perception Smoke Verification

Date: 2026-07-05

Result: PASSED after one live integration fix.

## Scope

Commit under test:

```text
5743b0d fix(eve): make Gemini vision schema compatible
```

Command:

```bash
set -a; source .env; set +a; RANGENT_RUN_LIVE_SMOKE_EVAL=1 corepack pnpm --filter @rangent/eve-agent exec eve eval visual-perception-smoke
```

Environment:

- Packaged app: `/Users/ash/Applications/Rangent.app`
- Bridge socket: `/tmp/rangent-bridge.sock`
- `scripts/rangent-doctor.sh`: passed
- Screen Recording: granted
- Accessibility: granted
- `AI_GATEWAY_API_KEY`: set via `.env`

## Result

The live eval opened TextEdit, observed the Mac, captured a PNG screenshot through the bridge,
called the `vision` tool with Gemini through Vercel AI Gateway, and passed all eval gates:

```text
✓  visual-perception-smoke  gates 4/4

Results: 1 passed (1 total)
Gates: 4 passed

Completed in 17.3s
```

Observed tool path:

1. `mac` `apps.open`
2. `mac` `mac.observe`
3. `mac` `screen.capture`
4. `vision`

The capture returned screenshot evidence under:

```text
/Users/ash/Library/Application Support/Rangent/evidence/screenshots/2026-07-06/
```

Gemini returned grounded visual output using model:

```text
google/gemini-3.5-flash
```

## Integration Fix Found

The first live attempt failed at the `vision` tool, after `screen.capture` succeeded. Gemini
rejected the structured-output schema because `z.tuple([...])` emitted a JSON Schema tuple
with `items` as an array:

```text
Invalid JSON payload received. Unknown name "items" at
generation_config.response_schema.properties[1].value.items.properties[1].value
```

Fix:

- Replaced `z.tuple([...])` with `z.array(NormalizedCoordinate).length(4)` so Gemini receives
  a homogeneous fixed-length array schema.
- Replaced the deprecated AI SDK image content part with the AI SDK 7 file part:
  `{ type: "file", data, mediaType: "image/png" }`.

After that fix, the same live eval passed.
