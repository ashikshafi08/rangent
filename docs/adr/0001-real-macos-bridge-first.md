# ADR 0001: Real macOS Bridge First

## Decision

Rangent v0 uses a real Swift macOS bridge instead of a fake bridge.

## Reason

The main product risk is whether an agent can use generic primitives against real macOS state: TCC permissions, focus, windows, screenshots, Accessibility trees, and input events. A fake bridge would test syntax but not the product.

## Consequences

- The first PR includes real app activation, typing, clicking, file writes, and verification.
- The bridge owns macOS mechanics and permissions.
- The first PR excludes live voice capture to keep the review focused.
