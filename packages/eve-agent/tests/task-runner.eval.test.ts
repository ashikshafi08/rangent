import { afterEach, describe, expect, it, vi } from "vitest";
import taskRunnerEvalDefinition, {
  RANGENT_TASK_EXPECT_MAC_TOOL_ENV,
  RANGENT_TASK_PROMPT_ENV,
  taskRunnerEval
} from "../evals/task-runner.eval.js";
import { buildTaskRunnerPrompt } from "../src/task-runner-prompt.js";

describe("taskRunnerEval", () => {
  const originalPrompt = process.env[RANGENT_TASK_PROMPT_ENV];
  const originalExpectMacTool = process.env[RANGENT_TASK_EXPECT_MAC_TOOL_ENV];

  afterEach(() => {
    restoreEnv(RANGENT_TASK_PROMPT_ENV, originalPrompt);
    restoreEnv(RANGENT_TASK_EXPECT_MAC_TOOL_ENV, originalExpectMacTool);
  });

  it("keeps named task-runner metadata for the CLI", () => {
    expect(taskRunnerEval.name).toBe("task-runner");
    expect(taskRunnerEval.promptEnv).toBe(RANGENT_TASK_PROMPT_ENV);
  });

  it("wraps one-shot tasks so harmless missing details do not park the run", () => {
    const prompt = buildTaskRunnerPrompt("open TextEdit and write a note");

    expect(prompt).toContain("open TextEdit and write a note");
    expect(prompt).toContain("harmless detail");
    expect(prompt).toContain("choose a reasonable default");
    expect(prompt).toContain("Ask only");
  });

  it("skips before sending when no task prompt is provided", async () => {
    delete process.env[RANGENT_TASK_PROMPT_ENV];
    const skipError = new Error("skip");
    const t = {
      send: vi.fn(),
      skip: vi.fn(() => {
        throw skipError;
      })
    };

    await expect(
      taskRunnerEvalDefinition.test(t as never)
    ).rejects.toThrow(skipError);

    expect(t.skip).toHaveBeenCalledWith(
      expect.stringContaining(RANGENT_TASK_PROMPT_ENV)
    );
    expect(t.send).not.toHaveBeenCalled();
  });

  it("sends the user task and requires mac tool evidence by default", async () => {
    process.env[RANGENT_TASK_PROMPT_ENV] = "open TextEdit and write a note";
    delete process.env[RANGENT_TASK_EXPECT_MAC_TOOL_ENV];
    const t = {
      send: vi.fn(async () => undefined),
      skip: vi.fn(),
      succeeded: vi.fn(),
      calledTool: vi.fn()
    };

    await taskRunnerEvalDefinition.test(t as never);

    expect(t.skip).not.toHaveBeenCalled();
    expect(t.send).toHaveBeenCalledWith(
      buildTaskRunnerPrompt("open TextEdit and write a note")
    );
    expect(t.succeeded).toHaveBeenCalledOnce();
    expect(t.calledTool).toHaveBeenCalledWith("mac");
  });

  it("can disable the mac tool evidence assertion for non-mac prompts", async () => {
    process.env[RANGENT_TASK_PROMPT_ENV] = "say hello";
    process.env[RANGENT_TASK_EXPECT_MAC_TOOL_ENV] = "0";
    const t = {
      send: vi.fn(async () => undefined),
      skip: vi.fn(),
      succeeded: vi.fn(),
      calledTool: vi.fn()
    };

    await taskRunnerEvalDefinition.test(t as never);

    expect(t.succeeded).toHaveBeenCalledOnce();
    expect(t.calledTool).not.toHaveBeenCalled();
  });
});

function restoreEnv(name: string, value: string | undefined) {
  if (value === undefined) {
    delete process.env[name];
    return;
  }

  process.env[name] = value;
}
