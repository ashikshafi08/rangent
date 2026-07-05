# Rangent Resident Mac PA Design

## Goal

Build a v0 resident Mac PA that can receive a user command, run an Eve agent session, operate the real Mac through a Swift bridge, and verify the result using generic primitives.

## Product Law

Tools own mechanics. The agent owns intent, target selection, sequencing, verification, and recovery.

This law determines the whole design:

- The bridge can click, type, inspect, capture, launch, focus, read, write, and verify.
- The bridge cannot contain workflow-specific skills like cleaning a workspace or researching papers.
- The Eve agent composes primitives to satisfy the user's request.
- The bridge rejects requests outside the active lease.

## User Experience

The v0 interaction starts as typed or transcript-shaped input:

```text
Open TextEdit, write "Rangent can control the Mac", save it in my Rangent demo folder, and show me proof.
```

The agent streams:

```text
I am checking Mac permissions.
I found TextEdit is available.
I opened TextEdit and focused the document.
I typed the requested text.
I wrote the file to the demo folder.
I verified the file exists.
```

The user should feel like they are commanding an assistant that lives inside the Mac, not chatting with a website.

## System Components

### Eve Runtime

Responsibilities:

- own sessions and streaming
- call GPT-5.5 as the planner
- expose Mac tools with strict schemas
- maintain turn state and tool traces
- run evals against real local bridge behavior
- surface progress and failures

Non-responsibilities:

- direct macOS API calls
- local permission prompts
- raw keyboard or mouse synthesis
- file access outside bridge-mediated roots

### Swift Mac App And Bridge

Responsibilities:

- provide resident macOS identity for TCC permissions
- run a Unix domain socket JSON-RPC server
- check Accessibility and Screen Recording status
- inspect apps, windows, screens, and AX trees
- perform bounded mechanical actions
- enforce leases before mutation
- write local audit events

Non-responsibilities:

- deciding user intent
- choosing a multi-step plan
- summarizing the screen with an LLM
- encoding app-specific workflows

### Authority Kernel

Responsibilities:

- validate every mutating request against the active lease
- classify request risk
- require sudo lease for destructive or broad actions
- redact audit payloads
- return explicit denial reasons

The authority kernel exists to preserve agency rather than remove it. It keeps the tools mechanical and lets the agent remain responsible for target choice, sequencing, verification, and recovery.

## Data Flow

1. The user enters a command.
2. Eve creates a session.
3. GPT-5.5 receives the user command, tool descriptions, current memory for the task, and the product law.
4. GPT-5.5 calls `mac.observe`.
5. Eve forwards the tool request to the bridge client.
6. The bridge client sends JSON-RPC to the Swift app over the Unix socket.
7. The Swift app validates the lease.
8. The Swift app performs the macOS primitive.
9. The Swift app returns result evidence.
10. Eve appends the tool result to the session.
11. GPT-5.5 decides the next primitive or verifies completion.
12. Eve streams the final evidence-backed result.

## v0 Tool Contract

Every tool result must include:

- `requestId`
- `leaseId`
- `method`
- `status`
- `before`
- `action`
- `after`
- `confidence`
- `error`
- `auditEventHash`

Every mutation must be followed by an observation or verification before the agent claims success.

## v0 Tools

Observation tools:

- `permissions.status`
- `apps.frontmost`
- `apps.listRunning`
- `windows.list`
- `screen.capture`
- `ax.inspect`

Mutation tools:

- `apps.open`
- `apps.activate`
- `input.click`
- `input.type`
- `input.hotkey`
- `files.read`
- `files.write`
- `verify.fileExists`

Recovery tools:

- `mac.wait`
- `mac.observe`
- `audit.readRecent`

## Explicit Non-Goals

The v0 will not include live voice capture, wake word, browser extension, cloud memory, workflow-specific tools, raw shell, blanket AppleScript, email sending, payments, password/keychain access, installer, notarization, or learned workflow recording.

Live voice is excluded from PR1 because the bridge plus Eve integration is already the highest-risk slice. The product remains voice-first because the command interface and tool semantics are transcript-compatible from day one.

Raw shell and blanket AppleScript are excluded from PR1 because they bypass the tool contract. They can be added as generic tools only after the authority kernel can scope and verify them.

## Acceptance Criteria

The v0 is accepted when:

1. `pnpm test` passes for TypeScript protocol and bridge-client tests.
2. Swift unit tests pass for JSON-RPC parsing, permission status mapping, and authority decisions.
3. A local dev script can start the Swift bridge.
4. Eve can connect to the bridge.
5. Eve can ask for permission status.
6. Eve can observe frontmost app and running apps.
7. Eve can open TextEdit.
8. Eve can activate TextEdit.
9. Eve can type bounded text into TextEdit.
10. Eve can write a file in an allowed demo folder.
11. Eve can verify the file exists.
12. The bridge writes redacted audit events for mutating actions.
13. The agent final answer includes evidence from verification, not only the planner's belief.

## Source Evidence

Eve:

- https://vercel.com/docs/eve
- https://vercel.com/docs/eve/concepts
- https://github.com/vercel/eve

OpenAI:

- https://developers.openai.com/api/docs/guides/latest-model
- https://developers.openai.com/api/docs/guides/realtime
- https://developers.openai.com/api/docs/guides/voice-agents
- https://developers.openai.com/api/docs/guides/tools-computer-use

Apple:

- https://developer.apple.com/documentation/applicationservices/axuielement_h
- https://developer.apple.com/documentation/applicationservices/1459186-axisprocesstrustedwithoptions
- https://developer.apple.com/documentation/screencapturekit
- https://developer.apple.com/documentation/servicemanagement/smappservice
- https://developer.apple.com/developer-id

## Self-Review

Placeholder scan: no placeholders remain.

Internal consistency: the spec consistently separates Eve intent orchestration from Swift-owned macOS mechanics.

Scope check: this is one large but coherent first PR. It proves the real Mac bridge and agent loop. Voice capture, memory, packaging, and learned workflow recording are separate future specs.

Ambiguity check: v0 input is transcript-shaped text. Real microphone input starts in the next PR after the bridge loop is proven.
