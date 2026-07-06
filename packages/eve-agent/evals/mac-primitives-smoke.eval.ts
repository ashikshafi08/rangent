import { defineEval } from "eve/evals";
import { MAC_TOOL_METHODS } from "../src/planner-contract.js";

export const MAC_PRIMITIVES_SMOKE_PROMPT =
  "Using only the mac tool and the default lease, run a generic Mac primitive smoke test. " +
  "Call permissions.status, apps.frontmost, apps.listRunning, screen.capture (report the returned imagePath), and ax.inspect. " +
  "Then open TextEdit with apps.open using bundleIdentifier com.apple.TextEdit, activate it with apps.activate, press command+a with input.hotkey using keys ['command','a'], click at x 320 y 320 with input.click, and type 'Rangent primitive coverage' with input.type. " +
  "Write 'Rangent primitive coverage' to ~/RangentDemo/primitive-smoke.txt with files.write, read the same path with files.read, list ~/RangentDemo with files.list, search ~/RangentDemo with files.search using extension txt, nameContains primitive, and maxDepth 0, and verify it exists with verify.fileExists. " +
  "Stop after reporting the bridge evidence.";

export const MAC_PRIMITIVES_SMOKE_EXPECTED_EVIDENCE = MAC_TOOL_METHODS;

export const macPrimitivesSmokeEval = {
  name: "mac-primitives-smoke",
  prompt: MAC_PRIMITIVES_SMOKE_PROMPT,
  expectedEvidence: MAC_PRIMITIVES_SMOKE_EXPECTED_EVIDENCE
};

export default defineEval({
  description:
    "Opt-in live smoke coverage for every exposed generic Rangent Mac bridge method.",
  async test(t) {
    if (process.env.RANGENT_RUN_LIVE_SMOKE_EVAL !== "1") {
      t.skip(
        "Set RANGENT_RUN_LIVE_SMOKE_EVAL=1 to run the live Mac primitives smoke eval."
      );
    }

    await t.send(MAC_PRIMITIVES_SMOKE_PROMPT);
    t.succeeded();
    t.noFailedActions();

    for (const method of MAC_PRIMITIVES_SMOKE_EXPECTED_EVIDENCE) {
      t.calledTool("mac", { input: { method } });
    }
  }
});
