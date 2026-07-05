export function buildTaskRunnerPrompt(task: string) {
  return [
    "Run this one-shot Rangent Mac task using only generic mac tool primitives.",
    `User task: ${task}`,
    "If a harmless detail is omitted, choose a reasonable default and report the default you chose.",
    "Ask only when ambiguity affects safety, authority, irreversible changes, credentials, or user data loss.",
    "Do not invent lease IDs. Omit leaseId unless the user explicitly supplied an approval lease; the mac tool will use the configured default lease.",
    "Before keyboard or mouse input, activate the target app and verify apps.frontmost or ax.inspect reports that target as frontmost. Retry activation before input if it does not.",
    "Observe before mutation, verify after mutation, and report bridge evidence."
  ].join("\n");
}
