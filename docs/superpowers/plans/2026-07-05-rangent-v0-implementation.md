# Rangent v0 Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Build a first PR that proves an Eve agent can operate a real Mac through a native Swift bridge using generic primitives.

**Architecture:** TypeScript packages define the protocol, Eve tool wrappers, and bridge client. A signed Swift macOS app owns the local Unix socket bridge, macOS permissions, primitive adapters, authority kernel, and audit log. GPT-5.5 plans through Eve; the bridge only performs mechanical actions inside a lease.

**Tech Stack:** Node.js 22, pnpm, TypeScript, zod, Vitest, Eve, Swift, Swift Package Manager, AppKit, ApplicationServices Accessibility, ScreenCaptureKit, CoreGraphics, FileManager.

---

## File Structure

- Create: `README.md` - product overview and local dev commands.
- Create: `AGENTS.md` - repository-specific agent rules.
- Create: `.gitignore` - Node, Swift, Xcode, and local artifact ignores.
- Create: `package.json` - root pnpm scripts.
- Create: `pnpm-workspace.yaml` - workspace packages.
- Create: `tsconfig.base.json` - shared TypeScript settings.
- Create: `packages/protocol/src/json.ts` - JSON-only value schema.
- Create: `packages/protocol/src/bridge.ts` - JSON-RPC request/response schemas.
- Create: `packages/protocol/src/lease.ts` - lease and authority schemas.
- Create: `packages/protocol/src/tool-result.ts` - result evidence schemas.
- Create: `packages/protocol/src/index.ts` - public exports.
- Create: `packages/protocol/tests/bridge.test.ts` - schema tests.
- Create: `packages/eve-agent/src/bridge-client.ts` - Unix socket bridge client.
- Create: `packages/eve-agent/src/planner-contract.ts` - tool descriptions and invariant text.
- Create: `packages/eve-agent/agent/agent.ts` - Eve agent entrypoint.
- Create: `packages/eve-agent/agent/instructions.md` - agent instructions.
- Create: `packages/eve-agent/agent/tools/mac.ts` - Eve tool wrappers.
- Create: `packages/eve-agent/agent/hooks/audit.ts` - stream/audit hook.
- Create: `packages/eve-agent/evals/textedit-smoke.eval.ts` - local smoke eval.
- Create: `apps/mac/Rangent/Package.swift` - Swift package.
- Create: `apps/mac/Rangent/Sources/RangentApp/RangentApp.swift` - macOS app shell.
- Create: `apps/mac/Rangent/Sources/RangentBridge/BridgeServer.swift` - Unix socket JSON-RPC server.
- Create: `apps/mac/Rangent/Sources/RangentBridge/BridgeTypes.swift` - Swift request/response models.
- Create: `apps/mac/Rangent/Sources/RangentBridge/AuthorityKernel.swift` - lease enforcement.
- Create: `apps/mac/Rangent/Sources/RangentBridge/AuditLog.swift` - redacted append-only audit.
- Create: `apps/mac/Rangent/Sources/RangentBridge/ToolAdapters/PermissionsAdapter.swift` - TCC status.
- Create: `apps/mac/Rangent/Sources/RangentBridge/ToolAdapters/AppAdapter.swift` - app and window primitives.
- Create: `apps/mac/Rangent/Sources/RangentBridge/ToolAdapters/ScreenAdapter.swift` - screenshots.
- Create: `apps/mac/Rangent/Sources/RangentBridge/ToolAdapters/AccessibilityAdapter.swift` - AX inspection.
- Create: `apps/mac/Rangent/Sources/RangentBridge/ToolAdapters/InputAdapter.swift` - click, type, hotkey.
- Create: `apps/mac/Rangent/Sources/RangentBridge/ToolAdapters/FileAdapter.swift` - selected-folder file operations.
- Create: `apps/mac/Rangent/Tests/RangentBridgeTests/BridgeTypesTests.swift` - Swift parsing tests.
- Create: `apps/mac/Rangent/Tests/RangentBridgeTests/AuthorityKernelTests.swift` - policy tests.

## Commit Plan

### Task 1: Initialize Repository Docs And Tooling

**Commit:** `chore: initialize rangent repository`

**Files:**
- Create: `README.md`
- Create: `AGENTS.md`
- Create: `.gitignore`
- Create: `package.json`
- Create: `pnpm-workspace.yaml`
- Create: `tsconfig.base.json`
- Track existing: `docs/product/v0-design.md`
- Track existing: `docs/superpowers/specs/2026-07-05-rangent-resident-mac-pa-design.md`
- Track existing: `docs/superpowers/plans/2026-07-05-rangent-v0-implementation.md`

- [ ] **Step 1: Initialize git**

Run:

```bash
git init
```

Expected: the repository has a `.git` directory.

- [ ] **Step 2: Create root files**

Create `package.json`:

```json
{
  "name": "rangent",
  "private": true,
  "type": "module",
  "packageManager": "pnpm@9.15.0",
  "scripts": {
    "test": "pnpm -r test",
    "typecheck": "pnpm -r typecheck",
    "dev:eve": "pnpm --filter @rangent/eve-agent dev",
    "dev:mac": "swift run --package-path apps/mac/Rangent RangentBridgeDev"
  },
  "devDependencies": {
    "typescript": "^5.8.0",
    "tsx": "^4.19.0",
    "vitest": "^3.0.0"
  }
}
```

Create `pnpm-workspace.yaml`:

```yaml
packages:
  - "packages/*"
```

Create `tsconfig.base.json`:

```json
{
  "compilerOptions": {
    "target": "ES2022",
    "module": "NodeNext",
    "moduleResolution": "NodeNext",
    "strict": true,
    "esModuleInterop": true,
    "skipLibCheck": true,
    "forceConsistentCasingInFileNames": true,
    "resolveJsonModule": true
  }
}
```

Create `.gitignore`:

```gitignore
node_modules/
.pnpm-store/
dist/
coverage/
packages/eve-agent/.eve/
packages/eve-agent/.output/
.env
.DS_Store
.build/
DerivedData/
*.xcuserstate
xcuserdata/
Rangent.audit.jsonl
```

Create `README.md`:

```markdown
# Rangent

Rangent is a voice-first resident Mac PA. Eve owns durable agent sessions and planning. A native Swift bridge owns macOS mechanics.

Core law:

> Tools own mechanics. The agent owns intent, target selection, sequencing, verification, and recovery.

## v0 Demo

The first demo opens TextEdit, types bounded text, writes or saves a file in an allowed demo folder, verifies the result, and reports evidence.
```

Create `AGENTS.md`:

```markdown
# Rangent Agent Rules

- Do not add workflow-specific tools.
- Keep Mac tools generic and mechanical.
- Every mutating primitive must pass through the authority kernel.
- The agent owns intent, target selection, sequencing, verification, and recovery.
- Do not claim a Mac action succeeded without bridge evidence.
```

- [ ] **Step 3: Install dependencies**

Run:

```bash
pnpm install
```

Expected: `pnpm-lock.yaml` is created.

- [ ] **Step 4: Commit**

```bash
git add README.md AGENTS.md .gitignore package.json pnpm-workspace.yaml tsconfig.base.json pnpm-lock.yaml docs/product docs/superpowers
git commit -m "chore: initialize rangent repository"
```

### Task 2: Record Architecture Decisions

**Commit:** `docs: record bridge-first architecture decisions`

**Files:**
- Create: `docs/adr/0001-real-macos-bridge-first.md`
- Create: `docs/adr/0002-eve-plus-swift-runtime.md`
- Create: `docs/adr/0003-generic-tools-only.md`

- [ ] **Step 1: Write ADRs**

Create `docs/adr/0001-real-macos-bridge-first.md`:

```markdown
# ADR 0001: Real macOS Bridge First

## Decision

Rangent v0 uses a real Swift macOS bridge instead of a fake bridge.

## Reason

The main product risk is whether an agent can use generic primitives against real macOS state: TCC permissions, focus, windows, screenshots, Accessibility trees, and input events. A fake bridge would test syntax but not the product.

## Consequences

- The first PR includes real app activation, typing, clicking, file writes, and verification.
- The bridge owns macOS mechanics and permissions.
- The first PR excludes live voice capture to keep the review focused.
```

Create `docs/adr/0002-eve-plus-swift-runtime.md`:

```markdown
# ADR 0002: Eve Plus Swift Runtime

## Decision

Eve owns durable sessions, streaming, tools, traces, hooks, and evals. Swift owns local macOS mechanics.

## Reason

Eve is well-shaped for long-running agent sessions and streaming tool use. Swift is the correct boundary for Accessibility, ScreenCaptureKit, AppKit, CoreGraphics, and local file access.

## Consequences

- TypeScript tools call a local bridge client.
- The Swift app exposes a Unix domain socket JSON-RPC bridge.
- macOS permissions attach to the resident app identity.
```

Create `docs/adr/0003-generic-tools-only.md`:

```markdown
# ADR 0003: Generic Tools Only

## Decision

Rangent exposes primitive Mac tools, not workflow tools.

## Reason

The product should preserve agency in the model. Workflows should emerge from observation, target selection, sequencing, verification, and recovery.

## Consequences

- Allowed: observe, launch, activate, inspect, capture, click, type, hotkey, read, write, verify.
- Rejected: clean downloads, organize browser tabs, research papers, send email, book meetings.
- Raw shell and blanket AppleScript wait until the authority kernel can scope and verify them.
```

- [ ] **Step 2: Commit**

```bash
git add docs/adr
git commit -m "docs: record bridge-first architecture decisions"
```

### Task 3: Define Shared Protocol Schemas

**Commit:** `feat(protocol): define bridge message contract`

**Files:**
- Create: `packages/protocol/package.json`
- Create: `packages/protocol/tsconfig.json`
- Create: `packages/protocol/src/json.ts`
- Create: `packages/protocol/src/bridge.ts`
- Create: `packages/protocol/src/lease.ts`
- Create: `packages/protocol/src/tool-result.ts`
- Create: `packages/protocol/src/index.ts`
- Create: `packages/protocol/tests/bridge.test.ts`

- [ ] **Step 1: Add package config**

Create `packages/protocol/package.json`:

```json
{
  "name": "@rangent/protocol",
  "version": "0.0.0",
  "private": true,
  "type": "module",
  "main": "src/index.ts",
  "scripts": {
    "test": "vitest run",
    "typecheck": "tsc --noEmit"
  },
  "dependencies": {
    "zod": "^3.24.0"
  },
  "devDependencies": {
    "vitest": "^3.0.0",
    "typescript": "^5.8.0"
  }
}
```

Create `packages/protocol/tsconfig.json`:

```json
{
  "extends": "../../tsconfig.base.json",
  "include": ["src", "tests"]
}
```

- [ ] **Step 2: Add schemas**

Create `packages/protocol/src/json.ts`:

```ts
import { z } from "zod";

export type JsonObject = { [key: string]: JsonValue };

export type JsonValue =
  | string
  | number
  | boolean
  | null
  | JsonValue[]
  | JsonObject;

export function isJsonValue(value: unknown): value is JsonValue {
  try {
    return isJsonValueInCurrentPath(value, new WeakSet<object>());
  } catch {
    return false;
  }
}

export function isJsonObject(value: unknown): value is JsonObject {
  return isPlainObject(value) && isJsonValue(value);
}

export const JsonValueSchema: z.ZodType<JsonValue> = z.custom<JsonValue>(isJsonValue, {
  message: "Expected JSON value"
});

export const JsonObjectSchema: z.ZodType<JsonObject> = z.custom<JsonObject>(isJsonObject, {
  message: "Expected JSON object"
});

function isJsonValueInCurrentPath(value: unknown, seen: WeakSet<object>): value is JsonValue {
  if (
    typeof value === "string" ||
    typeof value === "boolean" ||
    value === null
  ) {
    return true;
  }

  if (typeof value === "number") {
    return Number.isFinite(value);
  }

  if (Array.isArray(value)) {
    return isJsonArray(value, seen);
  }

  if (isPlainObject(value)) {
    return isJsonPlainObject(value, seen);
  }

  return false;
}

function isJsonArray(value: unknown[], seen: WeakSet<object>): value is JsonValue[] {
  if (seen.has(value)) {
    return false;
  }

  if (hasEnumerableSymbolKeys(value) || hasExtraEnumerableArrayKeys(value)) {
    return false;
  }

  seen.add(value);

  for (let index = 0; index < value.length; index += 1) {
    if (
      !Object.prototype.hasOwnProperty.call(value, index) ||
      !isJsonValueInCurrentPath(value[index], seen)
    ) {
      seen.delete(value);
      return false;
    }
  }

  seen.delete(value);
  return true;
}

function isJsonPlainObject(value: object, seen: WeakSet<object>): value is JsonObject {
  if (seen.has(value)) {
    return false;
  }

  if (hasEnumerableSymbolKeys(value)) {
    return false;
  }

  seen.add(value);

  for (const key of Object.keys(value)) {
    if (!isJsonValueInCurrentPath((value as Record<string, unknown>)[key], seen)) {
      seen.delete(value);
      return false;
    }
  }

  seen.delete(value);
  return true;
}

function isPlainObject(value: unknown): value is Record<string, unknown> {
  if (typeof value !== "object" || value === null) {
    return false;
  }

  const prototype = Object.getPrototypeOf(value);
  return prototype === Object.prototype || prototype === null;
}

function hasEnumerableSymbolKeys(value: object) {
  return Object.getOwnPropertySymbols(value).some((symbol) =>
    Object.prototype.propertyIsEnumerable.call(value, symbol)
  );
}

function hasExtraEnumerableArrayKeys(value: unknown[]) {
  return Object.keys(value).some((key) =>
    !Number.isInteger(Number(key)) ||
    Number(key) < 0 ||
    Number(key) >= value.length ||
    String(Number(key)) !== key
  );
}
```

Create `packages/protocol/src/lease.ts`:

```ts
import { z } from "zod";

export const LeaseModeSchema = z.enum(["normal", "sudo"]);

export const LeaseSchema = z.object({
  id: z.string().min(1),
  mode: LeaseModeSchema,
  subject: z.string().min(1),
  intent: z.string().min(1),
  allowedMethods: z.array(z.string().min(1)),
  allowedApps: z.array(z.string().min(1)).default([]),
  allowedPathRoots: z.array(z.string().min(1)).default([]),
  createdFromTranscript: z.string().min(1),
  expiresAt: z.string().datetime(),
  revoked: z.boolean().default(false)
});

export type Lease = z.infer<typeof LeaseSchema>;
```

Create `packages/protocol/src/tool-result.ts`:

```ts
import { z } from "zod";
import { JsonObjectSchema } from "./json.js";

export const ToolStatusSchema = z.enum(["executed", "denied", "failed", "needs_permission"]);

export const ToolResultSchema = z.object({
  requestId: z.string().min(1),
  leaseId: z.string().min(1),
  method: z.string().min(1),
  status: ToolStatusSchema,
  before: JsonObjectSchema.default({}),
  action: JsonObjectSchema.default({}),
  after: JsonObjectSchema.default({}),
  confidence: z.number().min(0).max(1),
  error: z.object({
    code: z.string().min(1),
    message: z.string().min(1),
    recoverable: z.boolean()
  }).nullable(),
  auditEventHash: z.string().min(1).nullable()
});

export type ToolResult = z.infer<typeof ToolResultSchema>;
```

Create `packages/protocol/src/bridge.ts`:

```ts
import { z } from "zod";
import { JsonObjectSchema, JsonValueSchema } from "./json.js";

export const BridgeRequestSchema = z.object({
  id: z.string().min(1),
  method: z.string().min(1),
  leaseId: z.string().min(1).optional(),
  params: JsonObjectSchema.default({})
});

export const BridgeSuccessSchema = z.object({
  id: z.string().min(1),
  ok: z.literal(true),
  result: JsonValueSchema
});

export const BridgeFailureSchema = z.object({
  id: z.string().min(1),
  ok: z.literal(false),
  error: z.object({
    code: z.string().min(1),
    message: z.string().min(1),
    recoverable: z.boolean()
  })
});

export const BridgeResponseSchema = z.discriminatedUnion("ok", [
  BridgeSuccessSchema,
  BridgeFailureSchema
]);

export type BridgeRequest = z.infer<typeof BridgeRequestSchema>;
export type BridgeResponse = z.infer<typeof BridgeResponseSchema>;
```

Create `packages/protocol/src/index.ts`:

```ts
export * from "./bridge.js";
export * from "./json.js";
export * from "./lease.js";
export * from "./tool-result.js";
```

- [ ] **Step 3: Add schema tests**

Create `packages/protocol/tests/bridge.test.ts`:

```ts
import { describe, expect, it } from "vitest";
import {
  BridgeRequestSchema,
  BridgeResponseSchema,
  JsonValueSchema,
  LeaseSchema,
  ToolResultSchema
} from "../src/index.js";

class JsonLikeClass {
  value = "not a plain object";
}

describe("bridge protocol", () => {
  it("parses a frontmost-app request", () => {
    const request = BridgeRequestSchema.parse({
      id: "req_1",
      method: "apps.frontmost",
      params: {}
    });

    expect(request.method).toBe("apps.frontmost");
  });

  it("parses a recoverable permission failure", () => {
    const response = BridgeResponseSchema.parse({
      id: "req_2",
      ok: false,
      error: {
        code: "permission_denied",
        message: "Accessibility permission is required",
        recoverable: true
      }
    });

    expect(response.ok).toBe(false);
  });

  it("accepts nested JSON values in request params and response result", () => {
    const nestedJson = {
      text: "hello",
      count: 2,
      enabled: true,
      nothing: null,
      list: ["one", 2, false, null, { nested: "value" }],
      object: {
        child: {
          ids: [1, 2, 3]
        }
      }
    };

    const request = BridgeRequestSchema.parse({
      id: "req_json",
      method: "demo.json",
      params: nestedJson
    });
    const response = BridgeResponseSchema.parse({
      id: "req_json",
      ok: true,
      result: nestedJson
    });

    expect(request.params).toEqual(nestedJson);
    expect(response).toEqual({
      id: "req_json",
      ok: true,
      result: nestedJson
    });
  });

  it("rejects non-JSON values in request params and response results", () => {
    const invalidValues = [undefined, () => "not JSON", Infinity, -Infinity, NaN];

    for (const value of invalidValues) {
      expect(
        BridgeRequestSchema.safeParse({
          id: "req_non_json",
          method: "demo.non_json",
          params: { value }
        }).success
      ).toBe(false);
      expect(
        BridgeResponseSchema.safeParse({
          id: "req_non_json",
          ok: true,
          result: value
        }).success
      ).toBe(false);
    }
  });

  it("requires success responses to include a JSON result", () => {
    expect(
      BridgeResponseSchema.safeParse({
        id: "req_missing_result",
        ok: true
      }).success
    ).toBe(false);
  });

  it("rejects non-plain objects at the JSON boundary", () => {
    const symbolKey = Symbol("symbolKey");
    const objectWithEnumerableSymbol = {
      visible: true,
      [symbolKey]: "not JSON"
    };

    const invalidValues = [
      /not-json/,
      new JsonLikeClass(),
      objectWithEnumerableSymbol,
      new Date("2026-07-05T15:00:00.000Z"),
      new Map([["key", "value"]]),
      new Set(["value"])
    ];

    for (const value of invalidValues) {
      expect(JsonValueSchema.safeParse(value).success).toBe(false);
      expect(
        BridgeRequestSchema.safeParse({
          id: "req_object",
          method: "demo.object",
          params: { value }
        }).success
      ).toBe(false);
      expect(
        BridgeResponseSchema.safeParse({
          id: "req_object",
          ok: true,
          result: value
        }).success
      ).toBe(false);
    }

    expect(
      BridgeRequestSchema.safeParse({
        id: "req_object_params",
        method: "demo.object",
        params: new JsonLikeClass()
      }).success
    ).toBe(false);
    expect(
      ToolResultSchema.safeParse({
        requestId: "req_1",
        leaseId: "lease_1",
        method: "input.type",
        status: "executed",
        before: new JsonLikeClass(),
        action: {},
        after: {},
        confidence: 1,
        error: null,
        auditEventHash: "hash_1"
      }).success
    ).toBe(false);
  });

  it("rejects circular JSON candidates without throwing", () => {
    const circularObject: Record<string, unknown> = {};
    circularObject.self = circularObject;
    const circularArray: unknown[] = [];
    circularArray.push(circularArray);

    for (const value of [circularObject, circularArray]) {
      expect(() => JsonValueSchema.safeParse(value)).not.toThrow();
      expect(JsonValueSchema.safeParse(value).success).toBe(false);
      expect(() =>
        BridgeRequestSchema.safeParse({
          id: "req_circular",
          method: "demo.circular",
          params: { value }
        })
      ).not.toThrow();
      expect(
        BridgeRequestSchema.safeParse({
          id: "req_circular",
          method: "demo.circular",
          params: { value }
        }).success
      ).toBe(false);
    }
  });

  it("rejects non-JSON values in tool result evidence", () => {
    expect(
      ToolResultSchema.safeParse({
        requestId: "req_1",
        leaseId: "lease_1",
        method: "input.type",
        status: "executed",
        before: { focused: "TextEdit" },
        action: { typed: undefined },
        after: { focused: "TextEdit" },
        confidence: 1,
        error: null,
        auditEventHash: "hash_1"
      }).success
    ).toBe(false);
  });

  it("requires lease intent and expiry", () => {
    const lease = LeaseSchema.parse({
      id: "lease_1",
      mode: "normal",
      subject: "TextEdit demo",
      intent: "write a demo note",
      allowedMethods: ["apps.open", "input.type"],
      createdFromTranscript: "Open TextEdit and write a demo note.",
      expiresAt: "2026-07-05T15:00:00.000Z"
    });

    expect(lease.revoked).toBe(false);
  });

  it("rejects leases missing intent or expiry", () => {
    const validLease = {
      id: "lease_1",
      mode: "normal",
      subject: "TextEdit demo",
      intent: "write a demo note",
      allowedMethods: ["apps.open", "input.type"],
      createdFromTranscript: "Open TextEdit and write a demo note.",
      expiresAt: "2026-07-05T15:00:00.000Z"
    };
    const { intent: _intent, ...withoutIntent } = validLease;
    const { expiresAt: _expiresAt, ...withoutExpiresAt } = validLease;

    expect(LeaseSchema.safeParse(withoutIntent).success).toBe(false);
    expect(LeaseSchema.safeParse(withoutExpiresAt).success).toBe(false);
    expect(
      LeaseSchema.safeParse({
        ...validLease,
        expiresAt: "not a date"
      }).success
    ).toBe(false);
  });
});
```

- [ ] **Step 4: Run tests**

```bash
pnpm --filter @rangent/protocol test
pnpm --filter @rangent/protocol typecheck
```

Expected: tests pass and TypeScript reports no errors.

- [ ] **Step 5: Commit**

```bash
git add packages/protocol package.json pnpm-lock.yaml
git commit -m "feat(protocol): define bridge message contract"
```

### Task 4: Add Swift Package Skeleton

**Commit:** `chore(mac): add Swift bridge package skeleton`

**Files:**
- Create: `apps/mac/Rangent/Package.swift`
- Create: `apps/mac/Rangent/Sources/RangentApp/RangentApp.swift`
- Create: `apps/mac/Rangent/Sources/RangentBridgeDev/main.swift`
- Create: `apps/mac/Rangent/Sources/RangentBridge/BridgeTypes.swift`
- Create: `apps/mac/Rangent/Sources/RangentBridge/BridgeServer.swift`
- Create: `apps/mac/Rangent/Tests/RangentBridgeTests/BridgeTypesTests.swift`

- [ ] **Step 1: Create Swift package**

Create `apps/mac/Rangent/Package.swift`:

```swift
// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "Rangent",
    platforms: [.macOS(.v14)],
    products: [
        .executable(name: "RangentApp", targets: ["RangentApp"]),
        .executable(name: "RangentBridgeDev", targets: ["RangentBridgeDev"]),
        .library(name: "RangentBridge", targets: ["RangentBridge"])
    ],
    targets: [
        .executableTarget(
            name: "RangentApp",
            dependencies: ["RangentBridge"]
        ),
        .executableTarget(
            name: "RangentBridgeDev",
            dependencies: ["RangentBridge"]
        ),
        .target(
            name: "RangentBridge",
            dependencies: []
        ),
        .testTarget(
            name: "RangentBridgeTests",
            dependencies: ["RangentBridge"]
        )
    ]
)
```

Create `apps/mac/Rangent/Sources/RangentApp/RangentApp.swift`:

```swift
import AppKit
import RangentBridge

@main
final class RangentApp: NSObject, NSApplicationDelegate {
    private var server: BridgeServer?

    func applicationDidFinishLaunching(_ notification: Notification) {
        NSApp.setActivationPolicy(.accessory)
        server = BridgeServer(socketPath: "/tmp/rangent-bridge.sock")
        try? server?.start()
    }
}
```

Create `apps/mac/Rangent/Sources/RangentBridgeDev/main.swift`:

```swift
import Foundation
import RangentBridge

let server = BridgeServer(socketPath: "/tmp/rangent-bridge.sock")
try server.start()
RunLoop.main.run()
```

- [ ] **Step 2: Add bridge types**

Create `apps/mac/Rangent/Sources/RangentBridge/BridgeTypes.swift`:

```swift
import Foundation

public struct BridgeRequest: Codable, Equatable {
    public let id: String
    public let method: String
    public let leaseId: String?
    public let params: [String: JSONValue]
}

public struct BridgeError: Codable, Equatable {
    public let code: String
    public let message: String
    public let recoverable: Bool
}

public enum BridgeResponse: Codable, Equatable {
    case success(id: String, result: JSONValue)
    case failure(id: String, error: BridgeError)

    private enum CodingKeys: String, CodingKey {
        case id
        case ok
        case result
        case error
    }

    public func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        switch self {
        case let .success(id, result):
            try container.encode(id, forKey: .id)
            try container.encode(true, forKey: .ok)
            try container.encode(result, forKey: .result)
        case let .failure(id, error):
            try container.encode(id, forKey: .id)
            try container.encode(false, forKey: .ok)
            try container.encode(error, forKey: .error)
        }
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        let id = try container.decode(String.self, forKey: .id)
        let ok = try container.decode(Bool.self, forKey: .ok)
        if ok {
            self = .success(id: id, result: try container.decode(JSONValue.self, forKey: .result))
        } else {
            self = .failure(id: id, error: try container.decode(BridgeError.self, forKey: .error))
        }
    }
}

public enum JSONValue: Codable, Equatable {
    case string(String)
    case number(Double)
    case bool(Bool)
    case object([String: JSONValue])
    case array([JSONValue])
    case null

    public init(from decoder: Decoder) throws {
        let container = try decoder.singleValueContainer()
        if container.decodeNil() {
            self = .null
        } else if let value = try? container.decode(Bool.self) {
            self = .bool(value)
        } else if let value = try? container.decode(Double.self) {
            self = .number(value)
        } else if let value = try? container.decode(String.self) {
            self = .string(value)
        } else if let value = try? container.decode([String: JSONValue].self) {
            self = .object(value)
        } else {
            self = .array(try container.decode([JSONValue].self))
        }
    }

    public func encode(to encoder: Encoder) throws {
        var container = encoder.singleValueContainer()
        switch self {
        case let .string(value):
            try container.encode(value)
        case let .number(value):
            try container.encode(value)
        case let .bool(value):
            try container.encode(value)
        case let .object(value):
            try container.encode(value)
        case let .array(value):
            try container.encode(value)
        case .null:
            try container.encodeNil()
        }
    }
}
```

Create `apps/mac/Rangent/Sources/RangentBridge/BridgeServer.swift`:

```swift
import Foundation

public final class BridgeServer {
    private let socketPath: String

    public init(socketPath: String) {
        self.socketPath = socketPath
    }

    public func start() throws {
        print("Rangent bridge configured at \(socketPath)")
    }
}
```

- [ ] **Step 3: Add parsing test**

Create `apps/mac/Rangent/Tests/RangentBridgeTests/BridgeTypesTests.swift`:

```swift
import XCTest
@testable import RangentBridge

final class BridgeTypesTests: XCTestCase {
    func testDecodesBridgeRequest() throws {
        let data = """
        {"id":"req_1","method":"apps.frontmost","params":{}}
        """.data(using: .utf8)!

        let request = try JSONDecoder().decode(BridgeRequest.self, from: data)

        XCTAssertEqual(request.id, "req_1")
        XCTAssertEqual(request.method, "apps.frontmost")
    }

    func testEncodesPlainJsonResponse() throws {
        let response = BridgeResponse.success(id: "req_1", result: .object(["status": .string("ok")]))
        let data = try JSONEncoder().encode(response)
        let object = try JSONSerialization.jsonObject(with: data) as! [String: Any]

        XCTAssertEqual(object["id"] as? String, "req_1")
        XCTAssertEqual(object["ok"] as? Bool, true)
        XCTAssertEqual((object["result"] as? [String: Any])?["status"] as? String, "ok")
    }
}
```

- [ ] **Step 4: Run Swift tests**

```bash
swift test --package-path apps/mac/Rangent
```

Expected: `BridgeTypesTests` passes.

- [ ] **Step 5: Commit**

```bash
git add apps/mac/Rangent
git commit -m "chore(mac): add Swift bridge package skeleton"
```

### Task 5: Implement Bridge Dispatch And Socket Server

**Commit:** `feat(mac): implement bridge dispatch and socket server`

**Files:**
- Create: `apps/mac/Rangent/Sources/RangentBridge/BridgeDispatcher.swift`
- Modify: `apps/mac/Rangent/Sources/RangentBridge/BridgeServer.swift`
- Modify: `apps/mac/Rangent/Tests/RangentBridgeTests/BridgeTypesTests.swift`

- [ ] **Step 1: Add dispatcher**

Create `apps/mac/Rangent/Sources/RangentBridge/BridgeDispatcher.swift`:

```swift
import Foundation

public enum BridgeDispatchError: Error, Equatable {
    case unknownMethod(String)
}

public final class BridgeDispatcher: Sendable {
    public init() {}

    public func handle(_ request: BridgeRequest) -> BridgeResponse {
        switch request.method {
        case "bridge.health":
            return .success(id: request.id, result: .object([
                "status": .string("ok"),
                "version": .string("0.1.0")
            ]))
        default:
            return .failure(id: request.id, error: BridgeError(
                code: "unknown_method",
                message: "Unknown bridge method: \(request.method)",
                recoverable: false
            ))
        }
    }
}
```

- [ ] **Step 2: Replace the bridge stub with a newline JSON Unix socket server**

Replace `apps/mac/Rangent/Sources/RangentBridge/BridgeServer.swift`:

```swift
import Darwin
import Foundation

public enum BridgeServerError: Error, Equatable {
    case socketFailed(Int32)
    case bindFailed(Int32)
    case listenFailed(Int32)
    case pathTooLong(String)
}

public final class BridgeServer {
    private let socketPath: String
    private let dispatcher: BridgeDispatcher
    private var socketFd: Int32 = -1

    public init(socketPath: String, dispatcher: BridgeDispatcher = BridgeDispatcher()) {
        self.socketPath = socketPath
        self.dispatcher = dispatcher
    }

    deinit {
        closeServerSocket()
    }

    public func start() throws {
        Self.ignoreSigPipe()
        try? FileManager.default.removeItem(atPath: socketPath)

        socketFd = socket(AF_UNIX, SOCK_STREAM, 0)
        guard socketFd >= 0 else {
            throw BridgeServerError.socketFailed(errno)
        }

        var address = sockaddr_un()
        address.sun_family = sa_family_t(AF_UNIX)

        let pathBytes = Array(socketPath.utf8)
        let pathCapacity = MemoryLayout.size(ofValue: address.sun_path) / MemoryLayout<CChar>.stride
        guard pathBytes.count < pathCapacity else {
            closeServerSocket()
            throw BridgeServerError.pathTooLong(socketPath)
        }

        withUnsafeMutablePointer(to: &address.sun_path) { pointer in
            pointer.withMemoryRebound(to: CChar.self, capacity: pathCapacity) { buffer in
                for index in 0..<pathBytes.count {
                    buffer[index] = CChar(bitPattern: pathBytes[index])
                }
                buffer[pathBytes.count] = 0
            }
        }

        let bindResult = withUnsafePointer(to: &address) { pointer in
            pointer.withMemoryRebound(to: sockaddr.self, capacity: 1) { socketAddress in
                Darwin.bind(socketFd, socketAddress, socklen_t(MemoryLayout<sockaddr_un>.size))
            }
        }

        guard bindResult == 0 else {
            closeServerSocket()
            throw BridgeServerError.bindFailed(errno)
        }

        guard listen(socketFd, 16) == 0 else {
            closeServerSocket()
            throw BridgeServerError.listenFailed(errno)
        }

        let serverFd = socketFd
        let dispatcher = dispatcher
        DispatchQueue.global(qos: .userInitiated).async {
            Self.acceptLoop(socketFd: serverFd, dispatcher: dispatcher)
        }
    }

    private func closeServerSocket() {
        if socketFd >= 0 {
            close(socketFd)
            socketFd = -1
        }
    }

    private static func ignoreSigPipe() {
        signal(SIGPIPE, SIG_IGN)
    }

    private static func acceptLoop(socketFd: Int32, dispatcher: BridgeDispatcher) {
        while true {
            let clientFd = accept(socketFd, nil, nil)
            if clientFd >= 0 {
                DispatchQueue.global(qos: .userInitiated).async {
                    handle(clientFd: clientFd, dispatcher: dispatcher)
                }
            } else {
                break
            }
        }
    }

    private static func handle(clientFd: Int32, dispatcher: BridgeDispatcher) {
        defer { close(clientFd) }
        disableSigPipe(clientFd: clientFd)

        guard let requestData = readLineData(clientFd: clientFd) else {
            writeResponse(.failure(id: "unknown", error: BridgeError(
                code: "empty_request",
                message: "No JSON request line was received",
                recoverable: true
            )), clientFd: clientFd)
            return
        }

        do {
            let request = try JSONDecoder().decode(BridgeRequest.self, from: requestData)
            writeResponse(dispatcher.handle(request), clientFd: clientFd)
        } catch {
            writeResponse(.failure(id: "unknown", error: BridgeError(
                code: "invalid_json",
                message: "Request was not valid bridge JSON",
                recoverable: true
            )), clientFd: clientFd)
        }
    }

    private static func readLineData(clientFd: Int32) -> Data? {
        var data = Data()
        var byte: UInt8 = 0

        while true {
            let count = Darwin.read(clientFd, &byte, 1)
            if count <= 0 {
                break
            }
            if byte == 10 {
                break
            }
            data.append(byte)
        }

        return data.isEmpty ? nil : data
    }

    private static func disableSigPipe(clientFd: Int32) {
        var value: Int32 = 1
        _ = setsockopt(
            clientFd,
            SOL_SOCKET,
            SO_NOSIGPIPE,
            &value,
            socklen_t(MemoryLayout.size(ofValue: value))
        )
    }

    private static func writeResponse(_ response: BridgeResponse, clientFd: Int32) {
        guard var data = try? JSONEncoder().encode(response) else {
            return
        }

        data.append(10)
        data.withUnsafeBytes { buffer in
            guard let baseAddress = buffer.baseAddress else {
                return
            }

            var bytesWritten = 0
            while bytesWritten < data.count {
                let result = Darwin.send(
                    clientFd,
                    baseAddress.advanced(by: bytesWritten),
                    data.count - bytesWritten,
                    MSG_NOSIGNAL
                )

                if result > 0 {
                    bytesWritten += result
                } else if result == -1 && errno == EINTR {
                    continue
                } else if result == -1 && (errno == EPIPE || errno == ECONNRESET) {
                    return
                } else {
                    return
                }
            }
        }
    }
}
```

- [ ] **Step 3: Add tests**

Append to `apps/mac/Rangent/Tests/RangentBridgeTests/BridgeTypesTests.swift`:

```swift
final class BridgeDispatcherTests: XCTestCase {
    func testHealthDispatch() {
        let dispatcher = BridgeDispatcher()
        let request = BridgeRequest(id: "req_1", method: "bridge.health", leaseId: nil, params: [:])

        let response = dispatcher.handle(request)

        XCTAssertEqual(response, .success(id: "req_1", result: .object([
            "status": .string("ok"),
            "version": .string("0.1.0")
        ])))
    }

    func testUnknownMethod() {
        let dispatcher = BridgeDispatcher()
        let request = BridgeRequest(id: "req_2", method: "demo.nope", leaseId: nil, params: [:])

        let response = dispatcher.handle(request)

        XCTAssertEqual(response, .failure(id: "req_2", error: BridgeError(
            code: "unknown_method",
            message: "Unknown bridge method: demo.nope",
            recoverable: false
        )))
    }
}
```

- [ ] **Step 4: Run tests and commit**

```bash
swift test --package-path apps/mac/Rangent
git add apps/mac/Rangent
git commit -m "feat(mac): implement bridge dispatch and socket server"
```

### Task 6: Add Authority Kernel

**Commit:** `feat(authority): enforce leases for mutation`

**Files:**
- Create: `apps/mac/Rangent/Sources/RangentBridge/AuthorityKernel.swift`
- Create: `apps/mac/Rangent/Tests/RangentBridgeTests/AuthorityKernelTests.swift`

- [ ] **Step 1: Add authority kernel**

Create `apps/mac/Rangent/Sources/RangentBridge/AuthorityKernel.swift`:

```swift
import Foundation

public enum LeaseMode: String, Codable, Equatable {
    case normal
    case sudo
}

public struct Lease: Codable, Equatable {
    public let id: String
    public let mode: LeaseMode
    public let subject: String
    public let intent: String
    public let allowedMethods: Set<String>
    public let allowedApps: Set<String>
    public let allowedPathRoots: Set<String>
    public let createdFromTranscript: String
    public let expiresAt: Date
    public let revoked: Bool

    private enum CodingKeys: String, CodingKey {
        case id
        case mode
        case subject
        case intent
        case allowedMethods
        case allowedApps
        case allowedPathRoots
        case createdFromTranscript
        case expiresAt
        case revoked
    }

    public init(
        id: String,
        mode: LeaseMode,
        subject: String,
        intent: String,
        allowedMethods: Set<String>,
        allowedApps: Set<String>,
        allowedPathRoots: Set<String>,
        createdFromTranscript: String,
        expiresAt: Date,
        revoked: Bool
    ) {
        self.id = id
        self.mode = mode
        self.subject = subject
        self.intent = intent
        self.allowedMethods = allowedMethods
        self.allowedApps = allowedApps
        self.allowedPathRoots = allowedPathRoots
        self.createdFromTranscript = createdFromTranscript
        self.expiresAt = expiresAt
        self.revoked = revoked
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        let expiresAtString = try container.decode(String.self, forKey: .expiresAt)

        guard let expiresAt = Self.decodeExpiresAt(expiresAtString) else {
            throw DecodingError.dataCorruptedError(
                forKey: .expiresAt,
                in: container,
                debugDescription: "expiresAt must be an ISO-8601 datetime string"
            )
        }

        self.id = try container.decode(String.self, forKey: .id)
        self.mode = try container.decode(LeaseMode.self, forKey: .mode)
        self.subject = try container.decode(String.self, forKey: .subject)
        self.intent = try container.decode(String.self, forKey: .intent)
        self.allowedMethods = try container.decode(Set<String>.self, forKey: .allowedMethods)
        self.allowedApps = try container.decodeIfPresent(Set<String>.self, forKey: .allowedApps) ?? []
        self.allowedPathRoots = try container.decodeIfPresent(Set<String>.self, forKey: .allowedPathRoots) ?? []
        self.createdFromTranscript = try container.decode(String.self, forKey: .createdFromTranscript)
        self.expiresAt = expiresAt
        self.revoked = try container.decodeIfPresent(Bool.self, forKey: .revoked) ?? false
    }

    public func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encode(id, forKey: .id)
        try container.encode(mode, forKey: .mode)
        try container.encode(subject, forKey: .subject)
        try container.encode(intent, forKey: .intent)
        try container.encode(allowedMethods, forKey: .allowedMethods)
        try container.encode(allowedApps, forKey: .allowedApps)
        try container.encode(allowedPathRoots, forKey: .allowedPathRoots)
        try container.encode(createdFromTranscript, forKey: .createdFromTranscript)
        try container.encode(Self.encodeExpiresAt(expiresAt), forKey: .expiresAt)
        try container.encode(revoked, forKey: .revoked)
    }

    private static func decodeExpiresAt(_ value: String) -> Date? {
        iso8601Formatter(includeFractionalSeconds: true).date(from: value)
            ?? iso8601Formatter(includeFractionalSeconds: false).date(from: value)
    }

    private static func encodeExpiresAt(_ value: Date) -> String {
        iso8601Formatter(includeFractionalSeconds: true).string(from: value)
    }

    private static func iso8601Formatter(includeFractionalSeconds: Bool) -> ISO8601DateFormatter {
        let formatter = ISO8601DateFormatter()
        formatter.formatOptions = includeFractionalSeconds
            ? [.withInternetDateTime, .withFractionalSeconds]
            : [.withInternetDateTime]
        formatter.timeZone = TimeZone(secondsFromGMT: 0)
        return formatter
    }
}

public struct AuthorityDecision: Equatable {
    public let allowed: Bool
    public let reason: String
}

public final class AuthorityKernel {
    public init() {}

    public func decide(
        method: String,
        lease: Lease?,
        targetBundleIdentifier: String? = nil,
        now: Date = Date()
    ) -> AuthorityDecision {
        if isObservation(method) {
            return AuthorityDecision(allowed: true, reason: "observation methods are allowed")
        }

        guard let lease else {
            return AuthorityDecision(allowed: false, reason: "mutation requires a lease")
        }

        if lease.revoked {
            return AuthorityDecision(allowed: false, reason: "lease is revoked")
        }

        if lease.expiresAt <= now {
            return AuthorityDecision(allowed: false, reason: "lease is expired")
        }

        if !lease.allowedMethods.contains(method) {
            return AuthorityDecision(allowed: false, reason: "method is outside lease scope")
        }

        if isAppMutation(method) {
            guard let targetBundleIdentifier, !targetBundleIdentifier.isEmpty else {
                return AuthorityDecision(allowed: false, reason: "app target is required")
            }

            if !lease.allowedApps.contains(targetBundleIdentifier) {
                return AuthorityDecision(allowed: false, reason: "app target is outside lease scope")
            }
        }

        if requiresSudo(method) && lease.mode != .sudo {
            return AuthorityDecision(allowed: false, reason: "method requires sudo lease")
        }

        return AuthorityDecision(allowed: true, reason: "method is inside lease scope")
    }

    private func isObservation(_ method: String) -> Bool {
        Set([
            "bridge.health",
            "permissions.status",
            "apps.frontmost",
            "apps.listRunning",
            "windows.list",
            "screen.capture",
            "ax.inspect"
        ]).contains(method)
    }

    private func isAppMutation(_ method: String) -> Bool {
        Set([
            "apps.open",
            "apps.activate"
        ]).contains(method)
    }

    private func requiresSudo(_ method: String) -> Bool {
        Set([
            "system.permissions.change",
            "files.delete",
            "apps.install"
        ]).contains(method)
    }
}
```

- [ ] **Step 2: Add policy tests**

Create `apps/mac/Rangent/Tests/RangentBridgeTests/AuthorityKernelTests.swift`:

```swift
import XCTest
@testable import RangentBridge

final class AuthorityKernelTests: XCTestCase {
    func testDecodesTypeScriptLeaseFixture() throws {
        let data = """
        {
          "id": "lease_1",
          "mode": "normal",
          "subject": "TextEdit demo",
          "intent": "write a demo note",
          "allowedMethods": ["apps.open", "input.type"],
          "allowedApps": ["com.apple.TextEdit"],
          "allowedPathRoots": [],
          "createdFromTranscript": "Open TextEdit and write a demo note.",
          "expiresAt": "2026-07-05T15:00:00.000Z",
          "revoked": false
        }
        """.data(using: .utf8)!

        let lease = try JSONDecoder().decode(Lease.self, from: data)

        XCTAssertEqual(lease.id, "lease_1")
        XCTAssertEqual(lease.mode, .normal)
        XCTAssertEqual(lease.subject, "TextEdit demo")
        XCTAssertEqual(lease.intent, "write a demo note")
        XCTAssertEqual(lease.allowedMethods, ["apps.open", "input.type"])
        XCTAssertEqual(lease.allowedApps, ["com.apple.TextEdit"])
        XCTAssertEqual(lease.allowedPathRoots, [])
        XCTAssertEqual(lease.createdFromTranscript, "Open TextEdit and write a demo note.")
        XCTAssertEqual(lease.expiresAt, Date(timeIntervalSince1970: 1_783_263_600))
        XCTAssertFalse(lease.revoked)
    }

    func testDecodesTypeScriptLeaseFixtureWithDefaultedFieldsOmitted() throws {
        let data = """
        {
          "id": "lease_1",
          "mode": "normal",
          "subject": "TextEdit demo",
          "intent": "write a demo note",
          "allowedMethods": ["apps.open", "input.type"],
          "createdFromTranscript": "Open TextEdit and write a demo note.",
          "expiresAt": "2026-07-05T15:00:00.000Z"
        }
        """.data(using: .utf8)!

        let lease = try JSONDecoder().decode(Lease.self, from: data)

        XCTAssertEqual(lease.allowedApps, [])
        XCTAssertEqual(lease.allowedPathRoots, [])
        XCTAssertFalse(lease.revoked)
    }

    func testEncodesLeaseExpiryAsIso8601String() throws {
        let lease = makeLease(
            allowedMethods: ["input.type"],
            expiresAt: Date(timeIntervalSince1970: 1_783_263_600)
        )

        let data = try JSONEncoder().encode(lease)
        let object = try JSONSerialization.jsonObject(with: data) as! [String: Any]

        XCTAssertEqual(object["createdFromTranscript"] as? String, "Open TextEdit and write a demo note.")
        XCTAssertEqual(object["expiresAt"] as? String, "2026-07-05T15:00:00.000Z")
    }

    func testAllowsObservationMethodsWithoutLease() {
        let kernel = AuthorityKernel()

        for method in observationMethods {
            let decision = kernel.decide(method: method, lease: nil)

            XCTAssertTrue(decision.allowed, method)
            XCTAssertEqual(decision.reason, "observation methods are allowed", method)
        }
    }

    func testNormalMutationMethodsRequireLeaseAndAllowScopedNormalLease() {
        let kernel = AuthorityKernel()
        let now = Date(timeIntervalSince1970: 100)

        for method in normalMutationMethods {
            let denial = kernel.decide(method: method, lease: nil, now: now)

            XCTAssertFalse(denial.allowed, method)
            XCTAssertEqual(denial.reason, "mutation requires a lease", method)

            let lease = makeLease(
                mode: .normal,
                allowedMethods: [method],
                expiresAt: Date(timeIntervalSince1970: 200)
            )
            let allowance = kernel.decide(method: method, lease: lease, now: now)

            XCTAssertTrue(allowance.allowed, method)
            XCTAssertEqual(allowance.reason, "method is inside lease scope", method)
        }
    }

    func testAppMutationMethodsRequireLeaseAndAllowedTargetApp() {
        let kernel = AuthorityKernel()
        let now = Date(timeIntervalSince1970: 100)

        for method in appMutationMethods {
            let denial = kernel.decide(
                method: method,
                lease: nil,
                targetBundleIdentifier: "com.apple.TextEdit",
                now: now
            )

            XCTAssertFalse(denial.allowed, method)
            XCTAssertEqual(denial.reason, "mutation requires a lease", method)

            let lease = makeLease(
                allowedMethods: [method],
                allowedApps: ["com.apple.TextEdit"],
                expiresAt: Date(timeIntervalSince1970: 200)
            )
            let allowance = kernel.decide(
                method: method,
                lease: lease,
                targetBundleIdentifier: "com.apple.TextEdit",
                now: now
            )

            XCTAssertTrue(allowance.allowed, method)
            XCTAssertEqual(allowance.reason, "method is inside lease scope", method)
        }
    }

    func testDeniesAppMutationWhenAllowedAppsIsEmpty() {
        let lease = makeLease(
            allowedMethods: ["apps.open"],
            allowedApps: [],
            expiresAt: Date(timeIntervalSince1970: 200)
        )

        let decision = AuthorityKernel().decide(
            method: "apps.open",
            lease: lease,
            targetBundleIdentifier: "com.apple.TextEdit",
            now: Date(timeIntervalSince1970: 100)
        )

        XCTAssertFalse(decision.allowed)
        XCTAssertEqual(decision.reason, "app target is outside lease scope")
    }

    func testSudoMethodsRequireSudoLease() {
        let kernel = AuthorityKernel()
        let now = Date(timeIntervalSince1970: 100)

        for method in sudoMethods {
            let normalLease = makeLease(
                mode: .normal,
                allowedMethods: [method],
                expiresAt: Date(timeIntervalSince1970: 200)
            )

            let denial = kernel.decide(method: method, lease: normalLease, now: now)

            XCTAssertFalse(denial.allowed, method)
            XCTAssertEqual(denial.reason, "method requires sudo lease", method)

            let sudoLease = makeLease(
                mode: .sudo,
                allowedMethods: [method],
                expiresAt: Date(timeIntervalSince1970: 200)
            )
            let allowance = kernel.decide(method: method, lease: sudoLease, now: now)

            XCTAssertTrue(allowance.allowed, method)
            XCTAssertEqual(allowance.reason, "method is inside lease scope", method)
        }
    }

    func testDeniesRevokedLease() {
        let lease = makeLease(
            allowedMethods: ["input.type"],
            expiresAt: Date(timeIntervalSince1970: 200),
            revoked: true
        )

        let decision = AuthorityKernel().decide(
            method: "input.type",
            lease: lease,
            now: Date(timeIntervalSince1970: 100)
        )

        XCTAssertFalse(decision.allowed)
        XCTAssertEqual(decision.reason, "lease is revoked")
    }

    func testDeniesExpiredLease() {
        let lease = makeLease(
            allowedMethods: ["input.type"],
            expiresAt: Date(timeIntervalSince1970: 100)
        )

        let decision = AuthorityKernel().decide(
            method: "input.type",
            lease: lease,
            now: Date(timeIntervalSince1970: 100)
        )

        XCTAssertFalse(decision.allowed)
        XCTAssertEqual(decision.reason, "lease is expired")
    }

    func testDeniesMethodOutsideLeaseScope() {
        let lease = makeLease(
            allowedMethods: ["input.type"],
            expiresAt: Date(timeIntervalSince1970: 200)
        )

        let decision = AuthorityKernel().decide(
            method: "input.click",
            lease: lease,
            now: Date(timeIntervalSince1970: 100)
        )

        XCTAssertFalse(decision.allowed)
        XCTAssertEqual(decision.reason, "method is outside lease scope")
    }

    func testDeniesSudoMethodWithoutSudoLease() {
        let lease = makeLease(
            mode: .normal,
            allowedMethods: ["files.delete"],
            expiresAt: Date(timeIntervalSince1970: 200)
        )

        let decision = AuthorityKernel().decide(
            method: "files.delete",
            lease: lease,
            now: Date(timeIntervalSince1970: 100)
        )

        XCTAssertFalse(decision.allowed)
        XCTAssertEqual(decision.reason, "method requires sudo lease")
    }

    private func makeLease(
        mode: LeaseMode = .normal,
        allowedMethods: Set<String>,
        allowedApps: Set<String> = ["com.apple.TextEdit"],
        expiresAt: Date,
        revoked: Bool = false
    ) -> Lease {
        Lease(
            id: "lease_1",
            mode: mode,
            subject: "TextEdit demo",
            intent: "type a demo note",
            allowedMethods: allowedMethods,
            allowedApps: allowedApps,
            allowedPathRoots: [],
            createdFromTranscript: "Open TextEdit and write a demo note.",
            expiresAt: expiresAt,
            revoked: revoked
        )
    }

    private var observationMethods: [String] {
        [
            "bridge.health",
            "permissions.status",
            "apps.frontmost",
            "apps.listRunning",
            "windows.list",
            "screen.capture",
            "ax.inspect"
        ]
    }

    private var normalMutationMethods: [String] {
        [
            "input.click",
            "input.type",
            "input.hotkey",
            "files.read",
            "files.write",
            "verify.fileExists"
        ]
    }

    private var appMutationMethods: [String] {
        [
            "apps.open",
            "apps.activate"
        ]
    }

    private var sudoMethods: [String] {
        [
            "system.permissions.change",
            "files.delete",
            "apps.install"
        ]
    }
}
```

- [ ] **Step 3: Run tests and commit**

```bash
swift test --package-path apps/mac/Rangent
git add apps/mac/Rangent docs/superpowers/plans/2026-07-05-rangent-v0-implementation.md
git commit -m "feat(authority): enforce leases for mutation"
```

### Task 7: Add Permission Status Primitive

**Commit:** `feat(mac): report accessibility and screen permissions`

**Files:**
- Create: `apps/mac/Rangent/Sources/RangentBridge/ToolAdapters/PermissionsAdapter.swift`
- Modify: `apps/mac/Rangent/Sources/RangentBridge/BridgeDispatcher.swift`

- [ ] **Step 1: Add permission adapter**

Create `apps/mac/Rangent/Sources/RangentBridge/ToolAdapters/PermissionsAdapter.swift`:

```swift
import ApplicationServices
import CoreGraphics
import Foundation

public struct PermissionStatus: Codable, Equatable {
    public let accessibilityTrusted: Bool
    public let screenRecordingGranted: Bool
}

public final class PermissionsAdapter {
    public init() {}

    public func status() -> PermissionStatus {
        PermissionStatus(
            accessibilityTrusted: AXIsProcessTrusted(),
            screenRecordingGranted: CGPreflightScreenCaptureAccess()
        )
    }
}
```

- [ ] **Step 2: Dispatch `permissions.status`**

Update `BridgeDispatcher` so the `switch` includes:

```swift
case "permissions.status":
    let status = PermissionsAdapter().status()
    return .success(id: request.id, result: .object([
        "accessibilityTrusted": .bool(status.accessibilityTrusted),
        "screenRecordingGranted": .bool(status.screenRecordingGranted)
    ]))
```

- [ ] **Step 3: Run Swift tests and manual command**

```bash
swift test --package-path apps/mac/Rangent
swift run --package-path apps/mac/Rangent RangentBridgeDev
```

Expected: tests pass and the dev bridge starts.

- [ ] **Step 4: Commit**

```bash
git add apps/mac/Rangent
git commit -m "feat(mac): report accessibility and screen permissions"
```

### Task 8: Add App And Window Observation

**Commit:** `feat(mac): expose app and window facts`

**Files:**
- Create: `apps/mac/Rangent/Sources/RangentBridge/ToolAdapters/AppAdapter.swift`
- Modify: `apps/mac/Rangent/Sources/RangentBridge/BridgeDispatcher.swift`

- [ ] **Step 1: Add app adapter**

Create `apps/mac/Rangent/Sources/RangentBridge/ToolAdapters/AppAdapter.swift`:

```swift
import AppKit
import Foundation

public final class AppAdapter {
    public init() {}

    public func frontmost() -> [String: JSONValue] {
        guard let app = NSWorkspace.shared.frontmostApplication else {
            return ["name": .null, "bundleId": .null, "pid": .null]
        }

        return [
            "name": .string(app.localizedName ?? ""),
            "bundleId": .string(app.bundleIdentifier ?? ""),
            "pid": .number(Double(app.processIdentifier))
        ]
    }

    public func listRunning() -> JSONValue {
        .array(NSWorkspace.shared.runningApplications.map { app in
            .object([
                "name": .string(app.localizedName ?? ""),
                "bundleId": .string(app.bundleIdentifier ?? ""),
                "pid": .number(Double(app.processIdentifier)),
                "isActive": .bool(app.isActive)
            ])
        })
    }

    public func open(bundleIdentifier: String) -> Bool {
        guard let url = NSWorkspace.shared.urlForApplication(withBundleIdentifier: bundleIdentifier) else {
            return false
        }

        return NSWorkspace.shared.open(url)
    }

    public func activate(bundleIdentifier: String) -> Bool {
        guard let app = NSWorkspace.shared.runningApplications.first(where: { $0.bundleIdentifier == bundleIdentifier }) else {
            return false
        }

        return app.activate(options: [.activateAllWindows])
    }
}
```

- [ ] **Step 2: Dispatch app methods**

Add these cases to `BridgeDispatcher`. `apps.frontmost` and `apps.listRunning` are observations. `apps.open` and `apps.activate` are mutations: validate a non-empty `bundleIdentifier`, resolve `request.leaseId` to a `Lease`, let `resolveLease(id:)` return `nil` for missing or unknown lease IDs, and call `AuthorityKernel().decide(method:lease:targetBundleIdentifier:now:)` before invoking `AppAdapter`. Until there is a durable lease store, keep lease resolution injectable with a default resolver that returns `nil`. App mutations must be denied unless the requested bundle identifier is present in `lease.allowedApps`; an empty `allowedApps` set authorizes no app targets.

```swift
case "apps.frontmost":
    return .success(id: request.id, result: .object(AppAdapter().frontmost()))
case "apps.listRunning":
    return .success(id: request.id, result: AppAdapter().listRunning())
case "apps.open":
    let bundleId = request.params["bundleIdentifier"]
    guard case let .string(bundleIdentifier) = bundleId, !bundleIdentifier.isEmpty else {
        return .failure(id: request.id, error: BridgeError(code: "invalid_params", message: "bundleIdentifier is required", recoverable: true))
    }
    let openLease = resolveLease(id: request.leaseId)
    let openDecision = AuthorityKernel().decide(method: "apps.open", lease: openLease, targetBundleIdentifier: bundleIdentifier)
    guard openDecision.allowed else {
        return .failure(id: request.id, error: BridgeError(code: "authority_denied", message: openDecision.reason, recoverable: true))
    }
    let opened = AppAdapter().open(bundleIdentifier: bundleIdentifier)
    return .success(id: request.id, result: .object(["opened": .bool(opened)]))
case "apps.activate":
    let bundleId = request.params["bundleIdentifier"]
    guard case let .string(bundleIdentifier) = bundleId, !bundleIdentifier.isEmpty else {
        return .failure(id: request.id, error: BridgeError(code: "invalid_params", message: "bundleIdentifier is required", recoverable: true))
    }
    let activateLease = resolveLease(id: request.leaseId)
    let activateDecision = AuthorityKernel().decide(method: "apps.activate", lease: activateLease, targetBundleIdentifier: bundleIdentifier)
    guard activateDecision.allowed else {
        return .failure(id: request.id, error: BridgeError(code: "authority_denied", message: activateDecision.reason, recoverable: true))
    }
    let activated = AppAdapter().activate(bundleIdentifier: bundleIdentifier)
    return .success(id: request.id, result: .object(["activated": .bool(activated)]))
```

- [ ] **Step 3: Run tests and commit**

```bash
swift test --package-path apps/mac/Rangent
git add apps/mac/Rangent docs/superpowers/plans/2026-07-05-rangent-v0-implementation.md
git commit -m "feat(mac): expose app and window facts"
```

### Task 9: Add Accessibility And Screen Observation

**Commit:** `feat(mac): add screen capture and accessibility inspection`

**Files:**
- Create: `apps/mac/Rangent/Sources/RangentBridge/ToolAdapters/AccessibilityAdapter.swift`
- Create: `apps/mac/Rangent/Sources/RangentBridge/ToolAdapters/ScreenAdapter.swift`
- Modify: `apps/mac/Rangent/Sources/RangentBridge/BridgeDispatcher.swift`

- [ ] **Step 1: Add accessibility adapter**

Create `apps/mac/Rangent/Sources/RangentBridge/ToolAdapters/AccessibilityAdapter.swift`:

```swift
import ApplicationServices
import AppKit
import Foundation

public final class AccessibilityAdapter {
    public init() {}

    public func inspectFrontmost() -> JSONValue {
        guard AXIsProcessTrusted() else {
            return .object(["trusted": .bool(false)])
        }

        guard let app = NSWorkspace.shared.frontmostApplication else {
            return .object([
                "trusted": .bool(true),
                "frontmostBundleId": .null,
                "focused": .null
            ])
        }

        let axApp = AXUIElementCreateApplication(app.processIdentifier)
        var focusedValue: CFTypeRef?
        let focusedResult = AXUIElementCopyAttributeValue(
            axApp,
            kAXFocusedUIElementAttribute as CFString,
            &focusedValue
        )

        guard focusedResult == .success, let focusedElement = axElement(from: focusedValue) else {
            return .object([
                "trusted": .bool(true),
                "frontmostBundleId": .string(app.bundleIdentifier ?? ""),
                "focused": .null
            ])
        }

        var roleValue: CFTypeRef?
        let roleResult = AXUIElementCopyAttributeValue(
            focusedElement,
            kAXRoleAttribute as CFString,
            &roleValue
        )
        let role = roleResult == .success ? roleValue as? String : nil

        return .object([
            "trusted": .bool(true),
            "frontmostBundleId": .string(app.bundleIdentifier ?? ""),
            "focusedRole": .string(role ?? "")
        ])
    }

    private func axElement(from value: CFTypeRef?) -> AXUIElement? {
        guard let value, CFGetTypeID(value) == AXUIElementGetTypeID() else {
            return nil
        }

        // Swift cannot conditionally cast AX CoreFoundation values; the type ID check above guards this conversion.
        return (value as! AXUIElement)
    }
}
```

- [ ] **Step 2: Add screen adapter**

Create `apps/mac/Rangent/Sources/RangentBridge/ToolAdapters/ScreenAdapter.swift`:

```swift
import CoreGraphics
import Foundation

public final class ScreenAdapter {
    public init() {}

    public func captureStatus() -> JSONValue {
        .object([
            "screenRecordingGranted": .bool(CGPreflightScreenCaptureAccess()),
            "mainDisplayId": .number(Double(CGMainDisplayID()))
        ])
    }
}
```

- [ ] **Step 3: Dispatch methods**

Add these cases to `BridgeDispatcher`:

```swift
case "ax.inspect":
    return .success(id: request.id, result: AccessibilityAdapter().inspectFrontmost())
case "screen.capture":
    return .success(id: request.id, result: ScreenAdapter().captureStatus())
```

- [ ] **Step 4: Run tests and commit**

```bash
swift test --package-path apps/mac/Rangent
git add apps/mac/Rangent
git commit -m "feat(mac): add screen capture and accessibility inspection"
```

### Task 10: Add Input Primitives

**Commit:** `feat(mac): add guarded click type and hotkey primitives`

**Files:**
- Create: `apps/mac/Rangent/Sources/RangentBridge/ToolAdapters/InputAdapter.swift`
- Modify: `apps/mac/Rangent/Sources/RangentBridge/BridgeDispatcher.swift`
- Add: `apps/mac/Rangent/Tests/RangentBridgeTests/BridgeDispatcherInputTests.swift`

- [ ] **Step 1: Add input adapter and protocol**

Create `apps/mac/Rangent/Sources/RangentBridge/ToolAdapters/InputAdapter.swift` with an internal `InputAdapting` protocol so dispatcher tests can inject a spy adapter without posting real OS input events:

```swift
import CoreGraphics
import Foundation

protocol InputAdapting: AnyObject, Sendable {
    func click(x: Double, y: Double) -> Bool
    func type(text: String) -> Bool
    func hotkey(keys: [String]) -> Bool
}

public final class InputAdapter: InputAdapting {
    public init() {}

    public func click(x: Double, y: Double) -> Bool {
        // Create and post left mouse down/up CGEvents at CGPoint(x:y).
    }

    public func type(text: String) -> Bool {
        // Create keyboard down/up CGEvents and set the UTF-16 unicode string.
    }

    public func hotkey(keys: [String]) -> Bool {
        // Parse a bounded combination and post key down/up for the primary key with modifier flags.
    }
}
```

Supported hotkey names are intentionally explicit for v0: modifiers `command`/`cmd`, `shift`, `option`/`alt`, and `control`/`ctrl`, plus exactly one primary key from letters `a`-`z`, digits `0`-`9`, `space`, `return`/`enter`, `escape`/`esc`, `tab`, `delete`/`backspace`, arrow keys, `minus`, and `equal`. Combinations are bounded to 1...5 keys.

- [ ] **Step 2: Dispatch input methods through authority**

Update `BridgeDispatcher` with an injected `InputAdapting` dependency, defaulting to `InputAdapter()`, and route `input.click`, `input.type`, and `input.hotkey` through `AuthorityKernel().decide(method:lease:)` before invoking the adapter. Do not require an app target for input methods in this task.

For `input.type`, require:

```swift
guard case let .string(text) = request.params["text"], !text.isEmpty, text.count <= 2_000 else {
    return .failure(id: request.id, error: BridgeError(code: "invalid_params", message: "text is required and must be 1...2000 characters", recoverable: true))
}
```

For `input.click`, require:

```swift
guard case let .number(x) = request.params["x"], case let .number(y) = request.params["y"], x.isFinite, y.isFinite else {
    return .failure(id: request.id, error: BridgeError(code: "invalid_params", message: "x and y are required finite numbers", recoverable: true))
}
```

For `input.hotkey`, require:

```swift
guard case let .array(values) = request.params["keys"], !values.isEmpty else {
    return .failure(id: request.id, error: BridgeError(code: "invalid_params", message: "keys is required and must contain non-empty strings", recoverable: true))
}
```

Each value must be a non-empty string. Missing or invalid params must return `invalid_params` before lease resolution or adapter calls. Missing leases and out-of-scope leases must return `authority_denied` before adapter calls.

- [ ] **Step 3: Add dispatcher tests**

Add `BridgeDispatcherInputTests.swift` proving:

- invalid params do not resolve a lease or call the adapter
- mutation without a lease returns `authority_denied`
- out-of-scope leases return `authority_denied`
- matching leases call the adapter
- success responses encode as JSON-compatible objects with `clicked`, `typed`, or `pressed` boolean results

- [ ] **Step 4: Manual verification**

Run:

```bash
swift run --package-path apps/mac/Rangent RangentBridgeDev
```

Manual expected behavior:

- `input.type` types into the currently focused text field when a valid lease allows it.
- `input.click` clicks the requested point when a valid lease allows it.
- `input.hotkey` presses a supported modifier + primary-key combination when a valid lease allows it.
- Mutation without a lease returns `mutation requires a lease`.

- [ ] **Step 5: Commit**

```bash
git add apps/mac/Rangent docs/superpowers/plans/2026-07-05-rangent-v0-implementation.md
git commit -m "feat(mac): add guarded click type and hotkey primitives"
```

### Task 11: Add File Primitives

**Commit:** `feat(mac): add selected-folder file operations`

**Files:**
- Create: `apps/mac/Rangent/Sources/RangentBridge/ToolAdapters/FileAdapter.swift`
- Modify: `apps/mac/Rangent/Sources/RangentBridge/BridgeDispatcher.swift`
- Modify: `apps/mac/Rangent/Sources/RangentBridge/AuthorityKernel.swift`
- Create: `apps/mac/Rangent/Tests/RangentBridgeTests/BridgeDispatcherFileTests.swift`
- Modify: `apps/mac/Rangent/Tests/RangentBridgeTests/AuthorityKernelTests.swift`

- [ ] **Step 1: Add file adapter**

Create `apps/mac/Rangent/Sources/RangentBridge/ToolAdapters/FileAdapter.swift`:

```swift
import Foundation

protocol FileAdapting: AnyObject, Sendable {
    func writeText(path: String, text: String) throws -> Bool
    func readText(path: String) throws -> String
    func exists(path: String) -> Bool
}

public final class FileAdapter: FileAdapting {
    public init() {}

    public func writeText(path: String, text: String) throws -> Bool {
        let url = URL(fileURLWithPath: path)
        try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        try Data(text.utf8).write(to: url, options: [.atomic])
        return true
    }

    public func readText(path: String) throws -> String {
        try String(contentsOf: URL(fileURLWithPath: path), encoding: .utf8)
    }

    public func exists(path: String) -> Bool {
        FileManager.default.fileExists(atPath: path)
    }
}
```

- [ ] **Step 2: Enforce selected-folder authority**

Extend `AuthorityKernel.decide` with an optional `targetPath` argument. For `files.read`, `files.write`, and `verify.fileExists`, require a non-empty target path after the lease, revoked, expired, and allowed-method checks pass.

Path authorization must use `Lease.allowedPathRoots`:

- empty `allowedPathRoots` authorizes no file paths
- no wildcard semantics
- standardize both root and target with `URL(fileURLWithPath:).standardizedFileURL.path`
- allow exact root matches
- allow children only with a path component boundary, so `/tmp/rangent-demo` does not allow `/tmp/rangent-demo-evil/file.txt`

- [ ] **Step 3: Dispatch file methods through authority**

Add dispatcher cases for:

```swift
files.write
files.read
verify.fileExists
```

Add an injected `FileAdapting` dependency to `BridgeDispatcher`, defaulting to `FileAdapter()`, so tests can spy on file operations without real writes.

For `files.write`, validate params before lease resolution or adapter calls:

```swift
path: string
text: string
```

Return:

```swift
.object(["written": .bool(written), "path": .string(path)])
```

If `FileAdapting.writeText` returns `false`, return `written: false`. If `writeText` throws, return `BridgeFailure` code `file_error`, `recoverable: true`, with a redacted message.

For `files.read`, validate a non-empty string `path` before lease resolution or adapter calls. Return:

```swift
.object(["text": .string(text), "path": .string(path)])
```

If `readText` throws, return `BridgeFailure` code `file_error`, `recoverable: true`, with a redacted message.

For `verify.fileExists`, validate a non-empty string `path` before lease resolution or adapter calls. Although this is verification/read-only behavior, enforce selected-folder roots for v0 so agents cannot probe arbitrary paths. Return:

```swift
path: string
```

```swift
.object(["exists": .bool(FileAdapter().exists(path: path)), "path": .string(path)])
```

All three methods must call `AuthorityKernel().decide(method:lease:targetPath:)` and must return `authority_denied` before adapter calls when the lease is missing, the method is out of scope, or the path is outside `allowedPathRoots`.

- [ ] **Step 4: Add focused tests**

Add `BridgeDispatcherFileTests.swift` proving:

- invalid or missing `path`/`text` fails before lease resolution and adapter calls
- missing lease denies before adapter calls
- out-of-scope paths deny before adapter calls
- empty `allowedPathRoots` denies before adapter calls
- in-scope paths allow adapter calls for `files.write`, `files.read`, and `verify.fileExists`
- adapter thrown errors return recoverable `file_error` responses without exposing huge/raw contents

Extend `AuthorityKernelTests.swift` proving:

- file methods require a target path
- empty `allowedPathRoots` denies file paths
- root and child paths are allowed
- prefix bypass is denied, for example `/tmp/rangent-demo` must not allow `/tmp/rangent-demo-evil/file.txt`

- [ ] **Step 5: Run tests and commit**

```bash
swift test --package-path apps/mac/Rangent
pnpm test
pnpm typecheck
git diff --check
git add apps/mac/Rangent docs/superpowers/plans/2026-07-05-rangent-v0-implementation.md
git commit -m "feat(mac): add selected-folder file operations"
```

### Task 12: Add TypeScript Bridge Client

**Commit:** `feat(eve-agent): add bridge client process wrapper`

**Files:**
- Create: `packages/eve-agent/package.json`
- Create: `packages/eve-agent/tsconfig.json`
- Create: `packages/eve-agent/src/bridge-client.ts`
- Create: `packages/eve-agent/tests/bridge-client.test.ts`

- [ ] **Step 1: Add package**

Create `packages/eve-agent/package.json`:

```json
{
  "name": "@rangent/eve-agent",
  "version": "0.0.0",
  "private": true,
  "type": "module",
  "scripts": {
    "test": "vitest run",
    "typecheck": "tsc --noEmit",
    "dev": "eve dev --no-ui"
  },
  "dependencies": {
    "@rangent/protocol": "workspace:*",
    "ai": "^7.0.15",
    "eve": "^0.19.0",
    "zod": "^3.24.0"
  },
  "devDependencies": {
    "typescript": "^5.8.0",
    "vitest": "^3.0.0"
  }
}
```

Create `packages/eve-agent/tsconfig.json`:

```json
{
  "extends": "../../tsconfig.base.json",
  "include": ["src", "agent", "tests"]
}
```

- [ ] **Step 2: Add bridge client**

Create `packages/eve-agent/src/bridge-client.ts`:

```ts
import net from "node:net";
import { BridgeResponseSchema, type BridgeRequest } from "@rangent/protocol";

const DEFAULT_SOCKET_PATH = "/tmp/rangent-bridge.sock";

export class BridgeClient {
  constructor(private readonly socketPath = DEFAULT_SOCKET_PATH) {}

  request(request: BridgeRequest): Promise<unknown> {
    return new Promise((resolve, reject) => {
      const socket = net.createConnection(this.socketPath);
      let buffer = "";
      let settled = false;

      const cleanup = () => {
        socket.off("connect", onConnect);
        socket.off("data", onData);
        socket.off("error", onError);
        socket.off("close", onClose);
      };

      const settle = (settlePromise: () => void) => {
        if (settled) {
          return;
        }

        settled = true;
        cleanup();
        socket.end();
        settlePromise();
      };

      const onConnect = () => {
        socket.write(`${JSON.stringify(request)}\n`);
      };

      const onData = (chunk: Buffer) => {
        buffer += chunk.toString("utf8");
        const newline = buffer.indexOf("\n");

        if (newline === -1) {
          return;
        }

        const line = buffer.slice(0, newline);

        try {
          const response = BridgeResponseSchema.parse(JSON.parse(line));

          if (response.ok) {
            settle(() => resolve(response.result));
            return;
          }

          settle(() =>
            reject(new Error(`${response.error.code}: ${response.error.message}`))
          );
        } catch (error) {
          settle(() => reject(error));
        }
      };

      const onError = (error: Error) => {
        settle(() => reject(error));
      };

      const onClose = () => {
        settle(() => reject(new Error("Bridge socket closed before a response")));
      };

      socket.once("connect", onConnect);
      socket.on("data", onData);
      socket.once("error", onError);
      socket.once("close", onClose);
    });
  }
}
```

- [ ] **Step 3: Add client test**

Create `packages/eve-agent/tests/bridge-client.test.ts`:

```ts
import net from "node:net";
import os from "node:os";
import path from "node:path";
import { afterEach, describe, expect, it } from "vitest";
import { BridgeClient } from "../src/bridge-client.js";

let server: net.Server | undefined;

afterEach(async () => {
  if (!server) {
    return;
  }

  await new Promise<void>((resolve, reject) => {
    server!.close((error) => {
      if (error) {
        reject(error);
        return;
      }

      resolve();
    });
  });
  server = undefined;
});

describe("BridgeClient", () => {
  it("sends one JSON request and parses one JSON success response", async () => {
    const socketPath = testSocketPath();
    let receivedRequest = "";

    await listenOnSocket(socketPath, (socket) => {
      socket.on("data", (chunk) => {
        receivedRequest += chunk.toString("utf8");

        if (!receivedRequest.includes("\n")) {
          return;
        }

        socket.write(
          `${JSON.stringify({ id: "req_1", ok: true, result: { status: "ok" } })}\n`
        );
      });
    });

    const result = await new BridgeClient(socketPath).request({
      id: "req_1",
      method: "bridge.health",
      params: {}
    });

    expect(result).toEqual({ status: "ok" });
    expect(receivedRequest).toBe(
      `${JSON.stringify({
        id: "req_1",
        method: "bridge.health",
        params: {}
      })}\n`
    );
  });

  it("rejects one JSON failure response with the bridge error", async () => {
    const socketPath = testSocketPath();

    await listenOnSocket(socketPath, (socket) => {
      socket.on("data", () => {
        socket.write(
          `${JSON.stringify({
            id: "req_2",
            ok: false,
            error: {
              code: "permission_denied",
              message: "Accessibility permission is required",
              recoverable: true
            }
          })}\n`
        );
      });
    });

    await expect(
      new BridgeClient(socketPath).request({
        id: "req_2",
        method: "permissions.check",
        params: {}
      })
    ).rejects.toThrow("permission_denied: Accessibility permission is required");
  });

  it("rejects malformed JSON responses", async () => {
    const socketPath = testSocketPath();

    await listenOnSocket(socketPath, (socket) => {
      socket.on("data", () => {
        socket.write("{not-json}\n");
      });
    });

    await expect(
      new BridgeClient(socketPath).request({
        id: "req_3",
        method: "bridge.health",
        params: {}
      })
    ).rejects.toThrow();
  });

  it("rejects when the socket closes before a response", async () => {
    const socketPath = testSocketPath();

    await listenOnSocket(socketPath, (socket) => {
      socket.on("data", () => {
        socket.end();
      });
    });

    await expect(
      new BridgeClient(socketPath).request({
        id: "req_4",
        method: "bridge.health",
        params: {}
      })
    ).rejects.toThrow("Bridge socket closed before a response");
  });
});

function testSocketPath() {
  return path.join(
    os.tmpdir(),
    `rangent-test-${process.pid}-${Math.random().toString(16).slice(2)}.sock`
  );
}

async function listenOnSocket(
  socketPath: string,
  onConnection: (socket: net.Socket) => void
) {
  server = net.createServer(onConnection);
  await new Promise<void>((resolve) => server!.listen(socketPath, resolve));
}
```

- [ ] **Step 4: Run tests and commit**

```bash
pnpm install
pnpm --filter @rangent/eve-agent test
pnpm --filter @rangent/eve-agent typecheck
pnpm test
pnpm typecheck
git diff --check
git add packages/eve-agent package.json pnpm-lock.yaml docs/superpowers/plans/2026-07-05-rangent-v0-implementation.md
git commit -m "feat(eve-agent): add bridge client process wrapper"
```

### Task 13: Scaffold Eve Agent Tools

**Commit:** `feat(eve): add generic mac tool wrappers`

**Files:**
- Create: `packages/eve-agent/agent/instructions.md`
- Create: `packages/eve-agent/agent/agent.ts`
- Create: `packages/eve-agent/agent/tools/mac.ts`
- Create: `packages/eve-agent/src/planner-contract.ts`
- Modify: `.gitignore`

- [ ] **Step 1: Add planner contract**

Create `packages/eve-agent/src/planner-contract.ts`:

```ts
export const RANGENT_PRODUCT_LAW =
  "Tools own mechanics. The agent owns intent, target selection, sequencing, verification, and recovery.";

export const MAC_TOOL_METHODS = [
  "permissions.status",
  "apps.frontmost",
  "apps.listRunning",
  "apps.open",
  "apps.activate",
  "screen.capture",
  "ax.inspect",
  "input.click",
  "input.type",
  "input.hotkey",
  "files.read",
  "files.write",
  "verify.fileExists"
] as const;

export type MacToolMethod = (typeof MAC_TOOL_METHODS)[number];
```

Create `packages/eve-agent/agent/instructions.md`:

```markdown
# Rangent Agent

You are the resident Mac PA.

Core law:

Tools own mechanics. You own intent, target selection, sequencing, verification, and recovery.

Rules:

- Use generic Mac primitives only.
- Observe before mutation.
- Verify after mutation.
- Ask a clarifying question when the target is ambiguous.
- Never claim success without bridge evidence.
- Do not invent app-specific workflow tools.
```

- [ ] **Step 2: Add Eve tool wrappers**

Create `packages/eve-agent/agent/tools/mac.ts`:

```ts
import { JsonObjectSchema, type BridgeRequest } from "@rangent/protocol";
import { defineTool } from "eve/tools";
import { z } from "zod";
import { BridgeClient } from "../../src/bridge-client.js";
import {
  MAC_TOOL_METHODS,
  type MacToolMethod
} from "../../src/planner-contract.js";

const bridge = new BridgeClient(
  process.env.RANGENT_BRIDGE_SOCKET ?? "/tmp/rangent-bridge.sock"
);

const macInputSchema = {
  type: "object",
  properties: {
    method: { type: "string", enum: MAC_TOOL_METHODS },
    params: { type: "object", additionalProperties: true, default: {} },
    leaseId: { type: "string", minLength: 1 }
  },
  required: ["method"],
  additionalProperties: false
} as const;

const macToolMethodSet = new Set<string>(MAC_TOOL_METHODS);

export async function callMac(
  method: MacToolMethod,
  params: BridgeRequest["params"],
  leaseId?: string
) {
  assertMacToolMethod(method);

  return bridge.request({
    id: crypto.randomUUID(),
    method,
    leaseId,
    params
  });
}

export default defineTool({
  description:
    "Call one generic Rangent Mac bridge primitive with JSON params. Observe before mutation and verify after mutation.",
  inputSchema: macInputSchema,
  async execute(input) {
    const method = parseMacToolMethod(input.method);
    const params =
      input.params === undefined ? {} : JsonObjectSchema.parse(input.params);
    const leaseId =
      input.leaseId === undefined
        ? undefined
        : z.string().min(1).parse(input.leaseId);

    return callMac(method, params, leaseId);
  }
});

function parseMacToolMethod(method: unknown): MacToolMethod {
  if (isMacToolMethod(method)) {
    return method;
  }

  throw new Error(`Unsupported Mac tool method: ${String(method)}`);
}

function assertMacToolMethod(method: string): asserts method is MacToolMethod {
  if (!isMacToolMethod(method)) {
    throw new Error(`Unsupported Mac tool method: ${method}`);
  }
}

function isMacToolMethod(method: unknown): method is MacToolMethod {
  return typeof method === "string" && macToolMethodSet.has(method);
}
```

Create `packages/eve-agent/agent/agent.ts`:

```ts
import { defineAgent } from "eve";

export default defineAgent({ model: "openai/gpt-5.5" });
```

- [ ] **Step 3: Run typecheck and commit**

```bash
pnpm --filter @rangent/eve-agent typecheck
git add packages/eve-agent .gitignore docs/superpowers/plans/2026-07-05-rangent-v0-implementation.md
git commit -m "feat(eve): add generic mac tool wrappers"
```

### Task 14: Add Audit Hook And Smoke Eval

**Commit:** `test: add textedit bridge smoke eval`

**Files:**
- Create: `packages/eve-agent/agent/hooks/audit.ts`
- Create: `packages/eve-agent/evals/textedit-smoke.eval.ts`
- Modify: `packages/eve-agent/tsconfig.json`
- Modify: `README.md`
- Optional: add focused tests in `packages/eve-agent/tests`

- [ ] **Step 1: Add audit hook**

Create `packages/eve-agent/agent/hooks/audit.ts`:

```ts
export function redactToolPayload(payload: unknown) {
  if (!payload || typeof payload !== "object") return payload;
  return JSON.parse(JSON.stringify(payload, (_key, value) => {
    if (typeof value === "string" && value.length > 120) return `${value.slice(0, 120)}...`;
    return value;
  }));
}
```

- [ ] **Step 2: Add smoke eval description**

Create `packages/eve-agent/evals/textedit-smoke.eval.ts`:

```ts
export const textEditSmokeEval = {
  name: "textedit-smoke",
  prompt:
    "Open TextEdit, type 'Rangent can control the Mac', write the same text to ~/RangentDemo/textedit-smoke.txt, and verify the file exists.",
  expectedEvidence: [
    "permissions.status",
    "apps.open",
    "apps.activate",
    "input.type",
    "files.write",
    "verify.fileExists"
  ]
};
```

Append to `README.md`:

```markdown
## Local Smoke Path

This path starts Eve and the bridge with one scoped development lease for the TextEdit smoke. The bridge resolves the lease from `RANGENT_DEV_LEASE_*` variables, Eve uses `RANGENT_DEFAULT_LEASE_ID` when a call omits `leaseId`, and the authority kernel still enforces method, app, and path scope.

~~~bash
mkdir -p "$HOME/RangentDemo"
export RANGENT_DEFAULT_LEASE_ID=dev-smoke
export RANGENT_DEV_LEASE_ID=dev-smoke
export RANGENT_DEV_LEASE_ALLOWED_METHODS=apps.open,apps.activate,input.type,files.write,verify.fileExists
export RANGENT_DEV_LEASE_ALLOWED_APPS=com.apple.TextEdit
export RANGENT_DEV_LEASE_ALLOWED_PATH_ROOTS="$HOME/RangentDemo"
~~~

`RANGENT_DEV_LEASE_TTL_SECONDS` is optional; absent, invalid, zero, or negative values use the 3600-second default.

1. Export the smoke environment in the shells used for the bridge and Eve.
2. Start the bridge: `pnpm dev:mac`
3. Start Eve: `pnpm dev:eve`
4. Run the TextEdit smoke prompt from `packages/eve-agent/evals/textedit-smoke.eval.ts`
5. Confirm startup, mutation, and file-verification evidence remain inside the scoped lease.
```

Include `evals` in `packages/eve-agent/tsconfig.json` so the smoke eval artifact is typechecked, and add a focused test asserting `expectedEvidence` only names supported generic Mac bridge methods if useful.

- [ ] **Step 3: Run checks and commit**

```bash
pnpm test
pnpm typecheck
swift test --package-path apps/mac/Rangent
git add README.md packages/eve-agent
git commit -m "test: add textedit bridge smoke eval"
```

### Task 15A: Add Generic Development Lease Plumbing

**Commit:** `feat(authority): add environment dev lease resolver`

**Files:**
- Create: `apps/mac/Rangent/Sources/RangentBridge/EnvironmentDevLeaseResolver.swift`
- Add tests under `apps/mac/Rangent/Tests/RangentBridgeTests`
- Modify: `apps/mac/Rangent/Sources/RangentBridge/BridgeDispatcher.swift`
- Modify: `packages/eve-agent/agent/tools/mac.ts`
- Update: `README.md`
- Update: `docs/superpowers/plans/2026-07-05-rangent-v0-implementation.md`

- [ ] **Step 1: Resolve a scoped dev lease from environment**

Add a generic environment-backed resolver for local development smoke checks. It must only return a normal `Lease` when `request.leaseId` matches `RANGENT_DEV_LEASE_ID`; it must not introduce a bridge method, wildcard lease semantics, or any workflow-specific tool. `AuthorityKernel` remains the enforcement point for allowed methods, apps, and path roots.

Use:

```bash
export RANGENT_DEV_LEASE_ID=dev-smoke
export RANGENT_DEV_LEASE_ALLOWED_METHODS=apps.open,apps.activate,input.type,files.write,verify.fileExists
export RANGENT_DEV_LEASE_ALLOWED_APPS=com.apple.TextEdit
export RANGENT_DEV_LEASE_ALLOWED_PATH_ROOTS="$HOME/RangentDemo"
```

`RANGENT_DEV_LEASE_TTL_SECONDS` is optional and defaults to 3600 seconds when absent, invalid, zero, or negative. Optional app and path scopes default to empty sets, which authorize no app targets or file paths.

- [ ] **Step 2: Default Eve calls to the smoke lease**

Update Eve's generic Mac tool wrapper so an explicit `leaseId` still wins, and omitted `leaseId` uses `RANGENT_DEFAULT_LEASE_ID` when present:

```bash
export RANGENT_DEFAULT_LEASE_ID=dev-smoke
```

Keep the existing `MacToolMethod` allowlist.

- [ ] **Step 3: Run checks and commit**

```bash
swift test --package-path apps/mac/Rangent
pnpm test
pnpm typecheck
pnpm --filter @rangent/eve-agent exec eve info
git diff --check
git add README.md docs/superpowers/plans/2026-07-05-rangent-v0-implementation.md apps/mac/Rangent packages/eve-agent
git commit -m "feat(authority): add environment dev lease resolver"
```

### Task 15: Manual End-To-End Verification

**Commit:** `test: verify rangent v0 mac loop`

**Files:**
- Create: `docs/verification/2026-07-05-v0-smoke.md`

- [ ] **Step 1: Grant permissions**

Open System Settings and grant Accessibility and Screen Recording permissions to the Rangent app or dev bridge identity.

Expected: `permissions.status` returns:

```json
{
  "accessibilityTrusted": true,
  "screenRecordingGranted": true
}
```

- [ ] **Step 2: Configure the scoped smoke lease**

Run these exports in the shells used to start the bridge and Eve:

```bash
mkdir -p "$HOME/RangentDemo"
export RANGENT_DEFAULT_LEASE_ID=dev-smoke
export RANGENT_DEV_LEASE_ID=dev-smoke
export RANGENT_DEV_LEASE_ALLOWED_METHODS=apps.open,apps.activate,input.type,files.write,verify.fileExists
export RANGENT_DEV_LEASE_ALLOWED_APPS=com.apple.TextEdit
export RANGENT_DEV_LEASE_ALLOWED_PATH_ROOTS="$HOME/RangentDemo"
```

- [ ] **Step 3: Run the demo**

Run:

```bash
pnpm dev:mac
pnpm dev:eve
```

Use this prompt:

```text
Open TextEdit, type "Rangent can control the Mac", write the same text to ~/RangentDemo/textedit-smoke.txt, and verify the file exists.
```

Expected:

- TextEdit opens.
- TextEdit becomes frontmost.
- The text appears in a document.
- `~/RangentDemo/textedit-smoke.txt` exists.
- The final Eve response cites bridge evidence.

- [ ] **Step 4: Record verification**

Create `docs/verification/2026-07-05-v0-smoke.md`:

```markdown
# v0 Smoke Verification

Date: 2026-07-05

## Prompt

Open TextEdit, type "Rangent can control the Mac", write the same text to ~/RangentDemo/textedit-smoke.txt, and verify the file exists.

## Result

- Permission status observed.
- TextEdit opened.
- TextEdit activated.
- Text typed.
- File written.
- File existence verified.
- Audit events created for mutating bridge calls.

## Evidence

The final agent response cited `verify.fileExists` for `~/RangentDemo/textedit-smoke.txt`.
```

- [ ] **Step 5: Commit**

```bash
git add docs/verification/2026-07-05-v0-smoke.md
git commit -m "test: verify rangent v0 mac loop"
```

## Self-Review

Spec coverage:

- Real bridge first: Tasks 4 through 11.
- Eve runtime: Tasks 12 through 14.
- Generic tools only: Tasks 2, 3, 13.
- Authority kernel: Task 6 and mutation tasks.
- Verification: Tasks 14 and 15.

Placeholder scan:

- No placeholder markers remain.
- No task asks the implementer to invent unspecified behavior.

Type consistency:

- TypeScript request shape uses `id`, `method`, `leaseId`, and `params`.
- Swift request shape uses the same fields.
- Tool names are consistent across docs, protocol, Swift dispatcher, and Eve wrappers.

## Execution Options

Plan complete and saved to `docs/superpowers/plans/2026-07-05-rangent-v0-implementation.md`.

1. Subagent-Driven: dispatch a fresh subagent per task, review between tasks, fast iteration.
2. Inline Execution: execute tasks in this session using checkpoints.

Recommended: Subagent-Driven, because this PR crosses TypeScript, Eve, Swift, macOS permissions, and manual verification.
