import { describe, expect, it, vi } from "vitest";
import auditHook, { redactToolPayload } from "../agent/hooks/audit.js";

describe("redactToolPayload", () => {
  it("redacts long strings in nested tool payloads", () => {
    const longText = "x".repeat(121);
    const payload = {
      method: "input.type",
      params: {
        text: longText,
        shortText: "Rangent can control the Mac",
        count: 1
      }
    };

    const redacted = redactToolPayload(payload);

    expect(redacted).toEqual({
      method: "input.type",
      params: {
        text: `${"x".repeat(120)}...`,
        shortText: "Rangent can control the Mac",
        count: 1
      }
    });
    expect(payload.params.text).toBe(longText);
  });

  it("returns scalar payloads unchanged", () => {
    expect(redactToolPayload(undefined)).toBeUndefined();
    expect(redactToolPayload(null)).toBeNull();
    expect(redactToolPayload("short")).toBe("short");
  });
});

describe("audit hook", () => {
  it("default-exports an action.result event handler", () => {
    expect(auditHook.events).toBeDefined();
    expect(auditHook.events?.["action.result"]).toEqual(expect.any(Function));
  });

  it("logs redacted action result payloads without mutating the event", async () => {
    const longOutput = "x".repeat(121);
    const event = {
      type: "action.result",
      data: {
        result: {
          kind: "tool-result",
          toolName: "mac",
          callId: "call_1",
          output: { text: longOutput }
        },
        status: "completed",
        turnId: "turn_1",
        stepIndex: 0,
        sequence: 1
      }
    };
    const infoSpy = vi.spyOn(console, "info").mockImplementation(() => {});

    try {
      await auditHook.events?.["action.result"]?.(event as never, {} as never);

      expect(infoSpy).toHaveBeenCalledWith("rangent.eve.action_result", {
        result: {
          kind: "tool-result",
          toolName: "mac",
          callId: "call_1",
          output: { text: `${"x".repeat(120)}...` }
        },
        status: "completed"
      });
      expect(event.data.result.output.text).toBe(longOutput);
    } finally {
      infoSpy.mockRestore();
    }
  });
});
