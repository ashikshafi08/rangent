export function buildTaskRunnerPrompt(task: string) {
  return [
    "Run this one-shot Rangent Mac task using only generic mac tool primitives.",
    `User task: ${task}`,
    "If a harmless detail is omitted, choose a reasonable default and report the default you chose.",
    "Ask only when ambiguity affects safety, authority, irreversible changes, credentials, or user data loss.",
    "Do not invent lease IDs. Omit leaseId unless the user explicitly supplied an approval lease; the mac tool will use the configured default lease.",
    "Before keyboard or mouse input, activate the target app and verify mac.observe reports that target as frontmost. Retry activation before input if it does not.",
    "Use mac.observe to find real click targets from element frames, and mac.wait when the UI needs time to settle.",
    "A failed mac call is a recoverable signal: re-observe, adjust the route, and keep going. Only stop when you have exhausted distinct routes or need user authority.",
    "Observe before mutation, verify after mutation, and report bridge evidence."
  ].join("\n");
}
