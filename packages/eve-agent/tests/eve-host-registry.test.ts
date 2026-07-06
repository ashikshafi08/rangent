import fs from "node:fs";
import os from "node:os";
import path from "node:path";
import { afterEach, describe, expect, it } from "vitest";
import {
  readEveHostRegistry,
  removeEveHostRegistry,
  resolveEveHostRegistryPath,
  writeEveHostRegistry
} from "../src/eve-host-registry.js";

const tempRoots: string[] = [];

afterEach(() => {
  for (const root of tempRoots.splice(0)) {
    fs.rmSync(root, { recursive: true, force: true });
  }
});

describe("eve host registry", () => {
  it("round-trips a host record with owner-only permissions", () => {
    const repoRoot = "/repo/rangent";
    const registryPath = tempRegistryPath();

    writeEveHostRegistry(registryPath, {
      host: "http://127.0.0.1:12345",
      pid: 123,
      repoRoot,
      startedAt: "2026-07-06T00:00:00.000Z",
      logPath: "/tmp/rangent.log"
    });

    expect(readEveHostRegistry(registryPath, repoRoot)).toEqual({
      host: "http://127.0.0.1:12345",
      pid: 123,
      repoRoot,
      startedAt: "2026-07-06T00:00:00.000Z",
      logPath: "/tmp/rangent.log"
    });
    expect(fs.statSync(registryPath).mode & 0o777).toBe(0o600);
  });

  it("ignores malformed records and records from another checkout", () => {
    const registryPath = tempRegistryPath();
    fs.mkdirSync(path.dirname(registryPath), { recursive: true });
    fs.writeFileSync(registryPath, "{\"host\":42}");

    expect(readEveHostRegistry(registryPath, "/repo/rangent")).toBeUndefined();

    writeEveHostRegistry(registryPath, {
      host: "http://127.0.0.1:12345",
      repoRoot: "/other/repo",
      startedAt: "2026-07-06T00:00:00.000Z"
    });

    expect(readEveHostRegistry(registryPath, "/repo/rangent")).toBeUndefined();
  });

  it("resolves overrides and removes stale records", () => {
    const registryPath = tempRegistryPath();
    writeEveHostRegistry(registryPath, {
      host: "http://127.0.0.1:12345",
      repoRoot: "/repo/rangent",
      startedAt: "2026-07-06T00:00:00.000Z"
    });

    expect(
      resolveEveHostRegistryPath({ RANGENT_EVE_HOST_FILE: registryPath })
    ).toBe(registryPath);

    removeEveHostRegistry(registryPath);
    expect(fs.existsSync(registryPath)).toBe(false);
  });
});

function tempRegistryPath() {
  const root = fs.mkdtempSync(path.join(os.tmpdir(), "rangent-eve-host-"));
  tempRoots.push(root);
  return path.join(root, "Application Support", "Rangent", "eve-host.json");
}
