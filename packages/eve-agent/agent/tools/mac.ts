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
    "Call one generic Rangent Mac bridge primitive with JSON params. Observe before mutation and verify after mutation. Param shapes: apps.open/apps.activate { bundleIdentifier }, input.click { x, y }, input.type { text }, input.hotkey { keys }, files.read/verify.fileExists { path }, files.write { path, text }.",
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
