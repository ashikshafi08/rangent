import fs from "node:fs";
import path from "node:path";
import { afterEach, describe, expect, it, vi } from "vitest";
import textEditSmokeEvalDefinition, {
  TEXTEDIT_SMOKE_EXPECTED_EVIDENCE,
  TEXTEDIT_SMOKE_PROMPT,
  textEditSmokeEval
} from "../evals/textedit-smoke.eval.js";
import { MAC_TOOL_METHODS } from "../src/planner-contract.js";

describe("textEditSmokeEval", () => {
  const originalLiveEvalOptIn = process.env.RANGENT_RUN_LIVE_SMOKE_EVAL;

  afterEach(() => {
    if (originalLiveEvalOptIn === undefined) {
      delete process.env.RANGENT_RUN_LIVE_SMOKE_EVAL;
    } else {
      process.env.RANGENT_RUN_LIVE_SMOKE_EVAL = originalLiveEvalOptIn;
    }
  });

  it("keeps named prompt and evidence exports for tests", () => {
    expect(TEXTEDIT_SMOKE_PROMPT).toBe(textEditSmokeEval.prompt);
    expect(TEXTEDIT_SMOKE_EXPECTED_EVIDENCE).toBe(
      textEditSmokeEval.expectedEvidence
    );
  });

  it("uses only supported generic Mac bridge evidence methods", () => {
    expect(textEditSmokeEval.expectedEvidence).toEqual(
      expect.arrayContaining(["permissions.status", "verify.fileExists"])
    );

    const supportedMethods = new Set<string>(MAC_TOOL_METHODS);
    for (const method of textEditSmokeEval.expectedEvidence) {
      expect(supportedMethods.has(method), method).toBe(true);
    }
  });

  it("default-exports an Eve eval test function", () => {
    expect(textEditSmokeEvalDefinition.test).toEqual(expect.any(Function));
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
      textEditSmokeEvalDefinition.test(t as never)
    ).rejects.toThrow(skipError);

    expect(t.skip).toHaveBeenCalledWith(
      expect.stringContaining("RANGENT_RUN_LIVE_SMOKE_EVAL=1")
    );
    expect(t.send).not.toHaveBeenCalled();
  });

  it("sends the smoke prompt and asserts generic mac tool calls when enabled", async () => {
    process.env.RANGENT_RUN_LIVE_SMOKE_EVAL = "1";
    const t = {
      send: vi.fn(async () => undefined),
      skip: vi.fn(),
      succeeded: vi.fn(),
      noFailedActions: vi.fn(),
      calledTool: vi.fn()
    };

    await textEditSmokeEvalDefinition.test(t as never);

    expect(t.skip).not.toHaveBeenCalled();
    expect(t.send).toHaveBeenCalledWith(TEXTEDIT_SMOKE_PROMPT);
    expect(t.succeeded).toHaveBeenCalledOnce();
    expect(t.noFailedActions).toHaveBeenCalledOnce();
    for (const method of TEXTEDIT_SMOKE_EXPECTED_EVIDENCE) {
      expect(t.calledTool).toHaveBeenCalledWith("mac", { input: { method } });
    }
  });

  it("is covered by the Eve agent typecheck", () => {
    const tsconfigPath = path.join(process.cwd(), "tsconfig.json");
    const tsconfig = JSON.parse(fs.readFileSync(tsconfigPath, "utf8")) as {
      include?: string[];
    };

    expect(tsconfig.include).toContain("evals");
  });
});
