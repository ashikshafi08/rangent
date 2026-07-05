# Rangent v0 Design

## Thesis

Rangent is a voice-first resident Mac PA. It is not a chat app, a browser-only operator, or a pile of app-specific automations. The user gives intent in natural language or voice. The agent observes the Mac, chooses targets, sequences primitive actions, verifies outcomes, and recovers when the world changes.

The core product law:

> Tools own mechanics. The agent owns intent, target selection, sequencing, verification, and recovery.

This means Rangent exposes generic Mac primitives, not workflow tools. There is no `cleanDownloads`, `researchPapers`, `organizeTabs`, or `sendSlackMessage` primitive. Those workflows emerge from observation, planning, action, and verification.

## What v0 Must Prove

v0 must prove that an Eve-based agent can operate a real Mac through a native bridge with enough agency to feel like a resident assistant.

The minimum credible demo is:

1. User gives a transcript-shaped command.
2. Eve starts a durable session and streams progress.
3. The planner asks the Mac bridge what is open and visible.
4. The bridge reports permissions, frontmost app, windows, screen facts, and accessibility facts.
5. The agent opens TextEdit, activates it, types text, writes or saves a file in an allowed folder, verifies the result, and reports evidence.
6. Every side effect is mediated by the bridge authority kernel and recorded in a local audit event.

The first implementation should be real Mac access, not a fake bridge. The reason is product truth: the hardest unknown is whether the agent/tool contract works against actual macOS permissions, app focus, AX trees, windows, screenshots, and input events.

## Primary Architecture

```text
User voice or typed command
 -> transcript event
 -> Eve session
 -> GPT-5.5 planner
 -> Eve Mac tools
 -> TypeScript bridge client
 -> Swift macOS bridge over local Unix domain socket
 -> Authority kernel
 -> AppKit / Accessibility / ScreenCaptureKit / CoreGraphics / FileManager
 -> observation, result, audit event
 -> Eve verification loop
```

### Eve Agent Service

Eve owns durable agent runtime concerns:

- session lifecycle
- streaming progress over HTTP
- tool registration
- approval hooks where useful
- evals against the same session surface
- audit hooks and trace events
- future remote sync or cloud-backed memory

Eve should not own macOS mechanics. It calls tools whose implementations delegate to the bridge.

Evidence used:

- Eve docs: https://vercel.com/docs/eve
- Eve concepts and project layout: https://vercel.com/docs/eve/concepts
- Eve repository: https://github.com/vercel/eve

### Swift macOS Bridge

The bridge owns local mechanics:

- Accessibility trust and AX tree inspection
- Screen Recording status and ScreenCaptureKit captures
- app launching and activation through AppKit
- window discovery
- keyboard, click, and hotkey synthesis through CoreGraphics
- selected-folder file access through user-granted roots
- local audit log writes
- execution-time lease enforcement

The bridge is a resident macOS app, not only a command-line script. A signed app identity matters because macOS TCC permissions attach to the app identity. A CLI harness can exist for smoke tests, but the product bridge should be the app.

Evidence used:

- AXUIElement APIs: https://developer.apple.com/documentation/applicationservices/axuielement_h
- Accessibility trust: https://developer.apple.com/documentation/applicationservices/1459186-axisprocesstrustedwithoptions
- ScreenCaptureKit: https://developer.apple.com/documentation/screencapturekit
- ServiceManagement login items: https://developer.apple.com/documentation/servicemanagement/smappservice
- Developer ID distribution: https://developer.apple.com/developer-id

### Model Stack

v0 planner:

- `gpt-5.5` through the OpenAI Responses API.
- Strict function schemas for Eve tools.
- Structured tool results with before/after observations.

Voice progression:

- PR1: transcript-shaped command input. This keeps the agent loop reviewable while the Mac bridge is being proven.
- PR2: live transcription with `gpt-realtime-whisper`, feeding final transcripts into Eve.
- PR3: lower-latency speech-to-speech with a Realtime model only after Mac execution is reliable.

The built-in computer-use tool is useful as reference art, but it should not be the v0 substrate. Rangent needs a custom Mac bridge because the product law requires local mechanics, explicit target evidence, and bridge-enforced leases.

Evidence used:

- GPT-5.5 guide: https://developers.openai.com/api/docs/guides/latest-model
- Realtime guide: https://developers.openai.com/api/docs/guides/realtime
- Voice agents guide: https://developers.openai.com/api/docs/guides/voice-agents
- Computer use guide: https://developers.openai.com/api/docs/guides/tools-computer-use

## Tool Surface

v0 tools are generic but not blind. They should return structured state so the agent can reason, verify, and recover.

Observation:

- `permissions.status`
- `apps.frontmost`
- `apps.listRunning`
- `windows.list`
- `screen.capture`
- `ax.inspect`

Mutation:

- `apps.open`
- `apps.activate`
- `input.click`
- `input.type`
- `input.hotkey`
- `files.read`
- `files.write`
- `verify.fileExists`

Recovery:

- `mac.wait`
- `mac.observe`
- `audit.readRecent`

Rejected v0 tools:

- app-specific workflow tools
- raw shell
- blanket AppleScript execution
- installing downloaded software
- password/keychain access
- email send or payment submit primitives

The reason to reject raw shell and blanket AppleScript in v0 is not fear. They create uncontrolled side channels that bypass the agent/tool contract. They can come later as generic tools after the authority kernel can scope, log, and verify them.

## Bridge Protocol

The product bridge should use newline-delimited JSON-RPC over a Unix domain socket.

Request:

```json
{"id":"req_001","method":"apps.frontmost","params":{},"leaseId":"lease_abc"}
```

Success:

```json
{"id":"req_001","ok":true,"result":{"bundleId":"com.apple.TextEdit","name":"TextEdit","pid":1234}}
```

Failure:

```json
{"id":"req_002","ok":false,"error":{"code":"permission_denied","message":"Accessibility permission is required","recoverable":true}}
```

Each mutating response must include enough evidence for verification:

```json
{
  "id": "req_003",
  "ok": true,
  "result": {
    "status": "executed",
    "before": {"frontmostBundleId":"com.apple.TextEdit"},
    "action": {"method":"input.type","textLength":28},
    "after": {"focusedRole":"AXTextArea"},
    "confidence": 0.92,
    "auditEventHash": "sha256:..."
  }
}
```

## Authority Kernel

The authority kernel is the bridge-side enforcement layer. It does not decide what the user wants. It decides whether a requested primitive is inside the current user-granted lease.

Lease fields:

- `id`
- `mode`: `normal` or `sudo`
- `subject`
- `intent`
- `allowedMethods`
- `allowedApps`
- `allowedPathRoots`
- `expiresAt`
- `createdFromTranscript`
- `revoked`

Modes:

- `normal`: observation, app open, app activation, bounded typing, bounded clicks, selected-folder file writes.
- `sudo`: destructive actions, broad file operations, persistence changes, account changes, permission changes, or actions that expose data to other people.

Sudo mode is not root. It is a time-boxed user authorization for a named task. It never bypasses macOS TCC, passwords, CAPTCHAs, admin prompts, or website security barriers.

Voice authorization rule:

- Clear voice can authorize normal bounded actions.
- Sudo requires a specific challenge-response naming the task and scope.
- Ambiguous transcript, low confidence, broad scope, or multiple possible targets requires a clarifying question.

## Local Audit

The audit log should record decisions, not the user's whole life.

Store:

- timestamp
- lease id
- method
- target app or path
- risk class
- policy decision
- result status
- redacted parameters
- event hash and previous hash

Do not store by default:

- raw screenshots
- full transcripts
- passwords
- document bodies
- raw keystroke text
- secrets

## Project Layout

```text
docs/
  product/v0-design.md
  superpowers/specs/2026-07-05-rangent-resident-mac-pa-design.md
  superpowers/plans/2026-07-05-rangent-v0-implementation.md
packages/
  protocol/
    src/
      bridge.ts
      lease.ts
      tool-result.ts
    tests/
  eve-agent/
    agent/
      agent.ts
      instructions.md
      tools/
      hooks/
      evals/
    src/
      bridge-client.ts
apps/
  mac/
    Rangent/
      RangentApp.swift
      BridgeServer.swift
      AuthorityKernel.swift
      ToolAdapters/
```

## First PR Boundary

First PR includes:

- repo skeleton
- product law docs
- protocol schemas
- Swift app shell
- local Unix socket bridge
- permission status
- observation primitives
- real app activation
- real click/type/hotkey
- selected-folder file read/write
- Eve tool wrappers
- TextEdit smoke eval

First PR excludes:

- live microphone loop
- wake word
- cloud memory
- app-specific workflows
- browser extension
- installer and notarization
- long-running learning from screen recordings

These exclusions keep the first PR focused on the riskiest product fact: can an Eve agent operate a real Mac through generic primitives and verify the result?
