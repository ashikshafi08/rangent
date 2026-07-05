# ADR 0002: Eve Plus Swift Runtime

## Decision

Eve owns durable sessions, streaming, tools, traces, hooks, and evals. Swift owns local macOS mechanics.

## Reason

Eve is well-shaped for long-running agent sessions and streaming tool use. Swift is the correct boundary for Accessibility, ScreenCaptureKit, AppKit, CoreGraphics, and local file access.

## Consequences

- TypeScript tools call a local bridge client.
- The Swift app exposes a Unix domain socket JSON-RPC bridge.
- macOS permissions attach to the resident app identity.
