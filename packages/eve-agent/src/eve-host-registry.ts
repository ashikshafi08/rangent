import fs from "node:fs";
import os from "node:os";
import path from "node:path";

export interface EveHostRegistryRecord {
  host: string;
  pid?: number;
  repoRoot: string;
  startedAt: string;
  logPath?: string;
}

export function defaultEveHostRegistryPath() {
  return path.join(
    os.homedir(),
    "Library",
    "Application Support",
    "Rangent",
    "eve-host.json"
  );
}

export function readEveHostRegistry(
  registryPath: string,
  expectedRepoRoot: string
): EveHostRegistryRecord | undefined {
  if (!fs.existsSync(registryPath)) {
    return undefined;
  }

  try {
    const parsed = JSON.parse(fs.readFileSync(registryPath, "utf8"));
    if (!isEveHostRegistryRecord(parsed)) {
      return undefined;
    }

    return parsed.repoRoot === expectedRepoRoot ? parsed : undefined;
  } catch {
    return undefined;
  }
}

export function writeEveHostRegistry(
  registryPath: string,
  record: EveHostRegistryRecord
) {
  fs.mkdirSync(path.dirname(registryPath), { recursive: true, mode: 0o700 });
  fs.writeFileSync(registryPath, `${JSON.stringify(record, null, 2)}\n`, {
    encoding: "utf8",
    mode: 0o600
  });
  fs.chmodSync(registryPath, 0o600);
}

export function removeEveHostRegistry(registryPath: string) {
  try {
    fs.rmSync(registryPath, { force: true });
  } catch {
    // A stale registry is best-effort cleanup; startup can still continue.
  }
}

export function resolveEveHostRegistryPath(env: NodeJS.ProcessEnv) {
  const override = env.RANGENT_EVE_HOST_FILE?.trim();
  return override === undefined || override.length === 0
    ? defaultEveHostRegistryPath()
    : override;
}

function isEveHostRegistryRecord(value: unknown): value is EveHostRegistryRecord {
  if (value === null || typeof value !== "object" || Array.isArray(value)) {
    return false;
  }

  const record = value as Record<string, unknown>;
  return (
    typeof record.host === "string" &&
    record.host.length > 0 &&
    typeof record.repoRoot === "string" &&
    record.repoRoot.length > 0 &&
    typeof record.startedAt === "string" &&
    record.startedAt.length > 0 &&
    (record.pid === undefined || typeof record.pid === "number") &&
    (record.logPath === undefined || typeof record.logPath === "string")
  );
}
