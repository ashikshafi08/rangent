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

  it("rejects invalid bridge request wire shapes", () => {
    expect(
      BridgeRequestSchema.safeParse({
        id: "req_missing_params",
        method: "apps.frontmost"
      }).success
    ).toBe(false);
    expect(
      BridgeRequestSchema.safeParse({
        id: "",
        method: "apps.frontmost",
        params: {}
      }).success
    ).toBe(false);
    expect(
      BridgeRequestSchema.safeParse({
        id: "req_empty_method",
        method: "",
        params: {}
      }).success
    ).toBe(false);
    expect(
      BridgeRequestSchema.safeParse({
        id: "req_empty_lease",
        method: "apps.frontmost",
        leaseId: "",
        params: {}
      }).success
    ).toBe(false);
    expect(
      BridgeRequestSchema.safeParse({
        id: "req_unknown",
        method: "apps.frontmost",
        params: {},
        extra: true
      }).success
    ).toBe(false);
    expect(
      BridgeRequestSchema.safeParse({
        id: "req_array_params",
        method: "apps.frontmost",
        params: []
      }).success
    ).toBe(false);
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

  it("rejects invalid bridge response wire shapes", () => {
    expect(
      BridgeResponseSchema.safeParse({
        id: "req_unknown",
        ok: true,
        result: {},
        extra: true
      }).success
    ).toBe(false);
    expect(
      BridgeResponseSchema.safeParse({
        id: "req_unexpected_error",
        ok: true,
        result: {},
        error: {
          code: "permission_denied",
          message: "Accessibility permission is required",
          recoverable: true
        }
      }).success
    ).toBe(false);
    expect(
      BridgeResponseSchema.safeParse({
        id: "req_error_extra",
        ok: false,
        error: {
          code: "permission_denied",
          message: "Accessibility permission is required",
          recoverable: true,
          extra: true
        }
      }).success
    ).toBe(false);
    expect(
      BridgeResponseSchema.safeParse({
        id: "req_unexpected_result",
        ok: false,
        error: {
          code: "permission_denied",
          message: "Accessibility permission is required",
          recoverable: true
        },
        result: {}
      }).success
    ).toBe(false);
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
