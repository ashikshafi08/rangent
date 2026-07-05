import { defineEval } from "eve/evals";

export const RANGENT_TASK_PROMPT_ENV = "RANGENT_TASK_PROMPT";
export const RANGENT_TASK_EXPECT_MAC_TOOL_ENV =
  "RANGENT_TASK_EXPECT_MAC_TOOL";

export const taskRunnerEval = {
  name: "task-runner",
  promptEnv: RANGENT_TASK_PROMPT_ENV,
  expectMacToolEnv: RANGENT_TASK_EXPECT_MAC_TOOL_ENV
};

export function buildTaskRunnerPrompt(task: string) {
  return [
    "Run this one-shot Rangent Mac task using only generic mac tool primitives.",
    `User task: ${task}`,
    "If a harmless detail is omitted, choose a reasonable default and report the default you chose.",
    "Ask only when ambiguity affects safety, authority, irreversible changes, credentials, or user data loss.",
    "Observe before mutation, verify after mutation, and report bridge evidence."
  ].join("\n");
}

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
