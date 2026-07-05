# Rangent

Small experiment with Eve + a native macOS bridge.

The idea is simple: give an agent generic Mac tools, then let the agent decide
how to use them.

## What works

- A Swift macOS bridge app: `Rangent.app`
- Generic Mac primitives for apps, screen, accessibility, input, and files
- An Eve agent with a `mac` tool
- A one-shot CLI:

```bash
pnpm rangent "open TextEdit and write a note"
```

## Setup

```bash
pnpm install
scripts/package-rangent-app.sh
scripts/rangent-doctor.sh
```

You need an Eve model credential in `.env` or your shell:

```bash
AI_GATEWAY_API_KEY=...
```

macOS also needs Accessibility and Screen Recording permission for
`Rangent.app`.

## Checks

```bash
pnpm -r test
pnpm -r typecheck
```

## Notes

This is early. The current goal is proving the local Mac control loop:

1. observe
2. act
3. verify
4. report evidence

Tools stay generic. The agent owns the plan.
