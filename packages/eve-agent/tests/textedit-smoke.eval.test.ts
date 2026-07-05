import fs from "node:fs";
import path from "node:path";
import { describe, expect, it } from "vitest";
import { textEditSmokeEval } from "../evals/textedit-smoke.eval.js";
import { MAC_TOOL_METHODS } from "../src/planner-contract.js";

describe("textEditSmokeEval", () => {
  it("uses only supported generic Mac bridge evidence methods", () => {
    expect(textEditSmokeEval.expectedEvidence).toEqual(
      expect.arrayContaining(["permissions.status", "verify.fileExists"])
    );

    const supportedMethods = new Set<string>(MAC_TOOL_METHODS);
    for (const method of textEditSmokeEval.expectedEvidence) {
      expect(supportedMethods.has(method), method).toBe(true);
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
