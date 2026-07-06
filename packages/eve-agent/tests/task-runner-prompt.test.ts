import { describe, expect, it } from "vitest";
import { buildTaskRunnerPrompt } from "../src/task-runner-prompt.js";

describe("buildTaskRunnerPrompt", () => {
  it("wraps a one-shot user task with Rangent's generic Mac agent policy", () => {
    const prompt = buildTaskRunnerPrompt("open TextEdit and write a note");

    expect(prompt).toContain("open TextEdit and write a note");
    expect(prompt).toContain("generic mac tool primitives");
    expect(prompt).toContain("choose a reasonable default");
    expect(prompt).toContain("Ask only");
    expect(prompt).toContain("Do not invent lease IDs");
    expect(prompt).toContain("verify mac.observe reports that target as frontmost");
    expect(prompt).toContain("recoverable signal");
    expect(prompt).toContain("vision");
    expect(prompt).toContain("accessibility tree");
    expect(prompt).toContain("For file and media questions");
    expect(prompt).toContain("files.list");
    expect(prompt).toContain("files.search");
    expect(prompt).toContain("Do not type shell scripts into Terminal");
    expect(prompt).toContain("bridge evidence");
  });
});
