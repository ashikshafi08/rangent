import { describe, expect, it } from "vitest";
import { redactToolPayload } from "../agent/hooks/audit.js";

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
