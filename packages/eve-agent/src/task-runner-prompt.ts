export function buildTaskRunnerPrompt(task: string) {
  return [
    "Run this one-shot Rangent Mac task using only generic mac tool primitives.",
    `User task: ${task}`,
    "If a harmless detail is omitted, choose a reasonable default and report the default you chose.",
    "Ask only when ambiguity affects safety, authority, irreversible changes, credentials, or user data loss.",
    "Observe before mutation, verify after mutation, and report bridge evidence."
  ].join("\n");
}
