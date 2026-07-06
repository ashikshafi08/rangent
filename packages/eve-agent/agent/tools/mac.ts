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
    leaseId: resolveMacCallLeaseId(leaseId),
    params
  });
}

export function resolveMacCallLeaseId(leaseId?: string) {
  if (leaseId !== undefined) {
    return leaseId;
  }

  const defaultLeaseId = process.env.RANGENT_DEFAULT_LEASE_ID;
  return defaultLeaseId === undefined || defaultLeaseId.length === 0
    ? undefined
    : defaultLeaseId;
}

export default defineTool({
  description:
    "Call one generic Rangent Mac bridge primitive with JSON params. Observe before mutation and verify after mutation. " +
    "Perception: mac.observe {} returns permissions + frontmost app + on-screen windows + the frontmost window's accessibility element tree (roles, titles, values, and frame {x,y,width,height} click targets) in one call; pass { includeScreenshot: true } to also get screenshot evidence; ax.inspect {} returns just the accessibility view; windows.list {} returns on-screen windows; screen.capture {} writes a PNG and returns { imagePath, pixelWidth, pixelHeight, pointWidth, pointHeight, scaleFactor, displayId, capturedAt } for use with the vision tool. " +
    "Recovery: mac.wait { ms } (1-3000) pauses so slow UI can settle; chain waits for longer. " +
    "Files: files.list { path, limit?, sortBy?, includeHidden? } lists a directory; files.search { roots, nameContains?, extensions?, limit?, sortBy?, maxDepth?, includeHidden? } searches allowed roots; maxDepth defaults to 0, so only set it for explicit recursive searches. Use file primitives before Finder for recent-file/media questions. " +
    "Actions: apps.open/apps.activate { bundleIdentifier }, input.click { x, y } (use element frame centers from mac.observe or vision screenPointCenter), input.type { text } returns deliveryVerified=false because it only proves events were posted, input.hotkey { keys }, files.read/verify.fileExists { path }, files.write { path, text }. " +
    "Failed calls are recoverable signals: re-observe, adjust, and retry rather than giving up.",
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
