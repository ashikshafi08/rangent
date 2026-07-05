# ADR 0003: Generic Tools Only

## Decision

Rangent exposes primitive Mac tools, not workflow tools.

## Reason

The product should preserve agency in the model. Workflows should emerge from observation, target selection, sequencing, verification, and recovery.

## Consequences

- Allowed: observe, launch, activate, inspect, capture, click, type, hotkey, read, write, verify.
- Rejected: clean downloads, organize browser tabs, research papers, send email, book meetings.
- Raw shell and blanket AppleScript wait until the authority kernel can scope and verify them.
