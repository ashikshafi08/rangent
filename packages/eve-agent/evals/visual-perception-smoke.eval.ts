import { defineEval } from "eve/evals";

export const VISUAL_PERCEPTION_SMOKE_PROMPT =
  "Using the default lease, run a visual perception smoke test with the mac tool and grounded screenshot inspection. " +
  "Open TextEdit with apps.open using bundleIdentifier com.apple.TextEdit and verify it is frontmost with mac.observe. " +
  "Capture the screen with screen.capture. " +
  "Then call the vision tool with the returned imagePath, pixelWidth, pixelHeight, and scaleFactor and the question " +
  "'Which app is frontmost and where is its close (red traffic light) button?'. " +
  "Report the vision answer, the detected element labels, and their screenPointCenter coordinates as bridge evidence. " +
  "Do not click anything based on the vision result.";

export const visualPerceptionSmokeEval = {
  name: "visual-perception-smoke",
  prompt: VISUAL_PERCEPTION_SMOKE_PROMPT
};

export default defineEval({
  description:
    "Opt-in live smoke for pixel perception: capture real screenshot evidence and ground it with Gemini.",
  async test(t) {
    if (process.env.RANGENT_RUN_LIVE_SMOKE_EVAL !== "1") {
      t.skip(
        "Set RANGENT_RUN_LIVE_SMOKE_EVAL=1 to run the live visual perception smoke eval."
      );
    }

    await t.send(VISUAL_PERCEPTION_SMOKE_PROMPT);
    t.succeeded();
    t.noFailedActions();
    t.calledTool("mac", { input: { method: "screen.capture" } });
    t.calledTool("vision");
  }
});
