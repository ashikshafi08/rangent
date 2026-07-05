# Rangent

Rangent is a voice-first resident Mac PA. Eve owns durable agent sessions and planning. A native Swift bridge owns macOS mechanics.

Core law:

> Tools own mechanics. The agent owns intent, target selection, sequencing, verification, and recovery.

## v0 Demo

The first demo opens TextEdit, types bounded text, writes or saves a file in an allowed demo folder, verifies the result, and reports evidence.

## Local Smoke Path

This pre-Task-15 path checks Eve/bridge startup and the observation side of the smoke prompt. Until generic lease plumbing exists, mutating steps are expected to stop at `authority_denied: mutation requires a lease` rather than reaching file verification.

1. Start the bridge: `pnpm dev:mac`
2. Start Eve: `pnpm dev:eve`
3. Run the TextEdit smoke prompt from `packages/eve-agent/evals/textedit-smoke.eval.ts`
4. Confirm startup and observation evidence, then hand off authority-denied mutation behavior to Task 15.
