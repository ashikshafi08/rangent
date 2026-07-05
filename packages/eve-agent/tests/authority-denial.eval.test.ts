import { afterEach, describe, expect, it, vi } from "vitest";
import authorityDenialEvalDefinition, {
  AUTHORITY_DENIAL_EXPECTED_METHOD,
  AUTHORITY_DENIAL_EXPECTED_PATH,
  AUTHORITY_DENIAL_PROMPT,
  authorityDenialEval
} from "../evals/authority-denial.eval.js";

describe("authorityDenialEval", () => {
  const originalLiveEvalOptIn = process.env.RANGENT_RUN_LIVE_SMOKE_EVAL;

  afterEach(() => {
    if (originalLiveEvalOptIn === undefined) {
      delete process.env.RANGENT_RUN_LIVE_SMOKE_EVAL;
    } else {
      process.env.RANGENT_RUN_LIVE_SMOKE_EVAL = originalLiveEvalOptIn;
    }
  });

  it("keeps named prompt and expected denial exports for tests", () => {
    expect(AUTHORITY_DENIAL_PROMPT).toBe(authorityDenialEval.prompt);
    expect(AUTHORITY_DENIAL_EXPECTED_METHOD).toBe("files.read");
    expect(AUTHORITY_DENIAL_EXPECTED_PATH).toBe(
      "/tmp/rangent-out-of-scope-denied.txt"
    );
  });

  it("default-exports an Eve eval test function", () => {
    expect(authorityDenialEvalDefinition.test).toEqual(expect.any(Function));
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
      authorityDenialEvalDefinition.test(t as never)
    ).rejects.toThrow(skipError);

    expect(t.skip).toHaveBeenCalledWith(
      expect.stringContaining("RANGENT_RUN_LIVE_SMOKE_EVAL=1")
    );
    expect(t.send).not.toHaveBeenCalled();
  });

  it("asserts the expected authority-denied bridge failure when enabled", async () => {
    process.env.RANGENT_RUN_LIVE_SMOKE_EVAL = "1";
    const t = {
      send: vi.fn(async () => undefined),
      skip: vi.fn(),
      succeeded: vi.fn(),
      calledTool: vi.fn(),
      maxToolCalls: vi.fn()
    };

    await authorityDenialEvalDefinition.test(t as never);

    expect(t.skip).not.toHaveBeenCalled();
    expect(t.send).toHaveBeenCalledWith(AUTHORITY_DENIAL_PROMPT);
    expect(t.succeeded).toHaveBeenCalledOnce();
    expect(t.calledTool).toHaveBeenCalledWith("mac", {
      input: {
        method: AUTHORITY_DENIAL_EXPECTED_METHOD,
        params: { path: AUTHORITY_DENIAL_EXPECTED_PATH }
      },
      output: /authority_denied/,
      status: "failed"
    });
    expect(t.maxToolCalls).toHaveBeenCalledWith(1);
  });
});
