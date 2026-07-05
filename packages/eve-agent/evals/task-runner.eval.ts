import { defineEval } from "eve/evals";
import { buildTaskRunnerPrompt } from "../src/task-runner-prompt.js";

export const RANGENT_TASK_PROMPT_ENV = "RANGENT_TASK_PROMPT";
export const RANGENT_TASK_EXPECT_MAC_TOOL_ENV =
  "RANGENT_TASK_EXPECT_MAC_TOOL";

export const taskRunnerEval = {
  name: "task-runner",
  promptEnv: RANGENT_TASK_PROMPT_ENV,
  expectMacToolEnv: RANGENT_TASK_EXPECT_MAC_TOOL_ENV
};

export default defineEval({
  description:
    "One-shot generic task runner for sending user intent through the Rangent Eve agent.",
  async test(t) {
    const prompt = process.env[RANGENT_TASK_PROMPT_ENV]?.trim();

    if (prompt === undefined || prompt.length === 0) {
      t.skip(`Set ${RANGENT_TASK_PROMPT_ENV} to run a one-shot Rangent task.`);
      return;
    }

    await t.send(buildTaskRunnerPrompt(prompt));
    t.succeeded();

    if (process.env[RANGENT_TASK_EXPECT_MAC_TOOL_ENV] !== "0") {
      t.calledTool("mac");
    }
  }
});
