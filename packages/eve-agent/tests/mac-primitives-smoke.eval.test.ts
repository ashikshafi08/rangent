import { afterEach, describe, expect, it, vi } from "vitest";
import macPrimitivesSmokeEvalDefinition, {
  MAC_PRIMITIVES_SMOKE_EXPECTED_EVIDENCE,
  MAC_PRIMITIVES_SMOKE_PROMPT,
  macPrimitivesSmokeEval
} from "../evals/mac-primitives-smoke.eval.js";
import { MAC_TOOL_METHODS } from "../src/planner-contract.js";

describe("macPrimitivesSmokeEval", () => {
  const originalLiveEvalOptIn = process.env.RANGENT_RUN_LIVE_SMOKE_EVAL;

  afterEach(() => {
    if (originalLiveEvalOptIn === undefined) {
      delete process.env.RANGENT_RUN_LIVE_SMOKE_EVAL;
    } else {
      process.env.RANGENT_RUN_LIVE_SMOKE_EVAL = originalLiveEvalOptIn;
    }
  });

  it("keeps named prompt and evidence exports for tests", () => {
    expect(MAC_PRIMITIVES_SMOKE_PROMPT).toBe(macPrimitivesSmokeEval.prompt);
    expect(MAC_PRIMITIVES_SMOKE_EXPECTED_EVIDENCE).toBe(
      macPrimitivesSmokeEval.expectedEvidence
    );
  });

  it("covers all currently exposed generic Mac bridge methods", () => {
    expect(macPrimitivesSmokeEval.expectedEvidence).toEqual(MAC_TOOL_METHODS);
  });

  it("asks for the hotkey while TextEdit is freshly activated", () => {
    expect(MAC_PRIMITIVES_SMOKE_PROMPT.indexOf("input.hotkey")).toBeLessThan(
      MAC_PRIMITIVES_SMOKE_PROMPT.indexOf("input.click")
    );
  });

  it("default-exports an Eve eval test function", () => {
    expect(macPrimitivesSmokeEvalDefinition.test).toEqual(expect.any(Function));
  });

  it("skips before sending unless the live smoke eval is explicitly enabled", async () => {
    delete process.env.RANGENT_RUN_LIVE_SMOKE_EVAL;
    const skipError = new Error("skip");
    const t = {
      send: vi.fn(),
      skip: vi.fn(() => {
        throw skipError;
      })
    };

    await expect(
      macPrimitivesSmokeEvalDefinition.test(t as never)
    ).rejects.toThrow(skipError);

    expect(t.skip).toHaveBeenCalledWith(
      expect.stringContaining("RANGENT_RUN_LIVE_SMOKE_EVAL=1")
    );
    expect(t.send).not.toHaveBeenCalled();
  });

  it("sends the primitives prompt and asserts every generic mac method when enabled", async () => {
    process.env.RANGENT_RUN_LIVE_SMOKE_EVAL = "1";
    const t = {
      send: vi.fn(async () => undefined),
      skip: vi.fn(),
      succeeded: vi.fn(),
      noFailedActions: vi.fn(),
      calledTool: vi.fn()
    };

    await macPrimitivesSmokeEvalDefinition.test(t as never);

    expect(t.skip).not.toHaveBeenCalled();
    expect(t.send).toHaveBeenCalledWith(MAC_PRIMITIVES_SMOKE_PROMPT);
    expect(t.succeeded).toHaveBeenCalledOnce();
    expect(t.noFailedActions).toHaveBeenCalledOnce();
    for (const method of MAC_PRIMITIVES_SMOKE_EXPECTED_EVIDENCE) {
      expect(t.calledTool).toHaveBeenCalledWith("mac", {
        input: { method }
      });
    }
  });
});
