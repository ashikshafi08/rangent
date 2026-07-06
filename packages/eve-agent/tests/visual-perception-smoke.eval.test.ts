import { afterEach, describe, expect, it, vi } from "vitest";
import visualPerceptionSmokeEvalDefinition, {
  VISUAL_PERCEPTION_SMOKE_PROMPT
} from "../evals/visual-perception-smoke.eval.js";

describe("visualPerceptionSmokeEval", () => {
  const originalLiveEvalOptIn = process.env.RANGENT_RUN_LIVE_SMOKE_EVAL;

  afterEach(() => {
    if (originalLiveEvalOptIn === undefined) {
      delete process.env.RANGENT_RUN_LIVE_SMOKE_EVAL;
    } else {
      process.env.RANGENT_RUN_LIVE_SMOKE_EVAL = originalLiveEvalOptIn;
    }
  });

  it("asks for capture before vision and passes capture metadata through", () => {
    expect(
      VISUAL_PERCEPTION_SMOKE_PROMPT.indexOf("screen.capture")
    ).toBeLessThan(VISUAL_PERCEPTION_SMOKE_PROMPT.indexOf("vision"));
    expect(VISUAL_PERCEPTION_SMOKE_PROMPT).toContain("pixelWidth");
    expect(VISUAL_PERCEPTION_SMOKE_PROMPT).toContain("scaleFactor");
  });

  it("default-exports an Eve eval test function", () => {
    expect(visualPerceptionSmokeEvalDefinition.test).toEqual(
      expect.any(Function)
    );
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
      visualPerceptionSmokeEvalDefinition.test(t as never)
    ).rejects.toThrow(skipError);

    expect(t.skip).toHaveBeenCalledWith(
      expect.stringContaining("RANGENT_RUN_LIVE_SMOKE_EVAL=1")
    );
    expect(t.send).not.toHaveBeenCalled();
  });

  it("asserts a clean run with capture and vision evidence when enabled", async () => {
    process.env.RANGENT_RUN_LIVE_SMOKE_EVAL = "1";
    const t = {
      send: vi.fn(async () => undefined),
      skip: vi.fn(),
      succeeded: vi.fn(),
      noFailedActions: vi.fn(),
      calledTool: vi.fn()
    };

    await visualPerceptionSmokeEvalDefinition.test(t as never);

    expect(t.skip).not.toHaveBeenCalled();
    expect(t.send).toHaveBeenCalledWith(VISUAL_PERCEPTION_SMOKE_PROMPT);
    expect(t.succeeded).toHaveBeenCalledOnce();
    expect(t.noFailedActions).toHaveBeenCalledOnce();
    expect(t.calledTool).toHaveBeenCalledWith("mac", {
      input: { method: "screen.capture" }
    });
    expect(t.calledTool).toHaveBeenCalledWith("vision");
  });
});
