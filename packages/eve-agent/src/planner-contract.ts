export const RANGENT_PRODUCT_LAW =
  "Tools own mechanics. The agent owns intent, target selection, sequencing, verification, and recovery.";

export const MAC_TOOL_METHODS = [
  "permissions.status",
  "apps.frontmost",
  "apps.listRunning",
  "apps.open",
  "apps.activate",
  "windows.list",
  "screen.capture",
  "ax.inspect",
  "mac.observe",
  "mac.wait",
  "input.click",
  "input.type",
  "input.hotkey",
  "files.read",
  "files.write",
  "files.list",
  "files.search",
  "verify.fileExists"
] as const;

export type MacToolMethod = (typeof MAC_TOOL_METHODS)[number];
