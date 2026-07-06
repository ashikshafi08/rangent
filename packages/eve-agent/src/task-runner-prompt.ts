export function buildTaskRunnerPrompt(task: string) {
  return [
    "Run this one-shot Rangent Mac task using only generic mac tool primitives.",
    `User task: ${task}`,
    "If a harmless detail is omitted, choose a reasonable default and report the default you chose.",
    "Ask only when ambiguity affects safety, authority, irreversible changes, credentials, or user data loss.",
    "Do not invent lease IDs. Omit leaseId unless the user explicitly supplied an approval lease; the mac tool will use the configured default lease.",
    "For file and media questions, use files.search, files.list, files.read, and verify.fileExists before opening Finder or other UI. Sort recent-file questions with sortBy modifiedAt, a small limit, and maxDepth 0 unless recursive search was requested.",
    "Do not type shell scripts into Terminal to compensate for missing primitives; use bridge file primitives or report the missing capability.",
    "Before keyboard or mouse input, activate the target app and verify mac.observe reports that target as frontmost. Retry activation before input if it does not.",
    "Use mac.observe to find real click targets from element frames, and mac.wait when the UI needs time to settle.",
    "AX first: prefer accessibility element frames for targets. When the accessibility tree is empty or ambiguous, or an AX-guided action had no visible effect, capture with screen.capture and ask the vision tool a pointed question, passing pixelWidth, pixelHeight, and scaleFactor so answers come back as clickable screenPointCenter coordinates.",
    "A failed mac call is a recoverable signal: re-observe, adjust the route, and keep going. Only stop when you have exhausted distinct routes or need user authority.",
    "Observe before mutation, verify after mutation, and report bridge evidence."
  ].join("\n");
}
