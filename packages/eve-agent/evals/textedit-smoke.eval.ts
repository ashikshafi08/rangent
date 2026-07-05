import { defineEval } from "eve/evals";
import type { MacToolMethod } from "../src/planner-contract.js";

export const TEXTEDIT_SMOKE_PROMPT =
  "Open TextEdit, type 'Rangent can control the Mac', write the same text to ~/RangentDemo/textedit-smoke.txt, and verify the file exists.";

export const TEXTEDIT_SMOKE_EXPECTED_EVIDENCE = [
  "permissions.status",
  "apps.open",
  "apps.activate",
  "input.type",
  "files.write",
  "verify.fileExists"
] as const satisfies readonly MacToolMethod[];

export const textEditSmokeEval = {
  name: "textedit-smoke",
  prompt: TEXTEDIT_SMOKE_PROMPT,
  expectedEvidence: TEXTEDIT_SMOKE_EXPECTED_EVIDENCE
};

export default defineEval({
  description:
    "Opt-in live smoke coverage for Rangent generic Mac bridge tool calls.",
  async test(t) {
    if (process.env.RANGENT_RUN_LIVE_SMOKE_EVAL !== "1") {
      t.skip(
        "Set RANGENT_RUN_LIVE_SMOKE_EVAL=1 to run the live TextEdit smoke eval."
      );
    }

    await t.send(TEXTEDIT_SMOKE_PROMPT);
    t.succeeded();
    t.noFailedActions();

    for (const method of TEXTEDIT_SMOKE_EXPECTED_EVIDENCE) {
      t.calledTool("mac", { input: { method } });
    }
  }
});
