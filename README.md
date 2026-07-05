# Rangent

Rangent is a voice-first resident Mac PA. Eve owns durable agent sessions and planning. A native Swift bridge owns macOS mechanics.

Core law:

> Tools own mechanics. The agent owns intent, target selection, sequencing, verification, and recovery.

## v0 Demo

The first demo opens TextEdit, types bounded text, writes or saves a file in an allowed demo folder, verifies the result, and reports evidence.

## Local Smoke Path

This path starts Eve and the bridge with one scoped development lease for the TextEdit smoke. The bridge resolves the lease from `RANGENT_DEV_LEASE_*` variables, Eve uses `RANGENT_DEFAULT_LEASE_ID` when a call omits `leaseId`, and the authority kernel still enforces method, app, and path scope.

```bash
mkdir -p "$HOME/RangentDemo"
export RANGENT_DEFAULT_LEASE_ID=dev-smoke
export RANGENT_DEV_LEASE_ID=dev-smoke
export RANGENT_DEV_LEASE_ALLOWED_METHODS=apps.open,apps.activate,input.type,files.write,verify.fileExists
export RANGENT_DEV_LEASE_ALLOWED_APPS=com.apple.TextEdit
export RANGENT_DEV_LEASE_ALLOWED_PATH_ROOTS="$HOME/RangentDemo"
```

`RANGENT_DEV_LEASE_TTL_SECONDS` is optional; absent, invalid, zero, or negative values use the 3600-second default.

1. Export the smoke environment in the shells used for the bridge and Eve.
2. Start the bridge: `pnpm dev:mac`
3. Start Eve: `pnpm dev:eve`
4. Run the TextEdit smoke prompt from `packages/eve-agent/evals/textedit-smoke.eval.ts`
5. Confirm startup, mutation, and file-verification evidence remain inside the scoped lease.
