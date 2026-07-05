import { spawnSync } from "node:child_process";
import fs from "node:fs";
import os from "node:os";
import path from "node:path";
import { describe, expect, it } from "vitest";

const repoRoot = path.resolve(process.cwd(), "../..");

describe("Rangent operational scripts", () => {
  it("root package exposes pnpm rangent as the generic task runner", () => {
    const rootPackageJson = JSON.parse(
      fs.readFileSync(path.join(repoRoot, "package.json"), "utf8")
    ) as { scripts?: Record<string, string> };

    expect(rootPackageJson.scripts?.rangent ?? "").toContain(
      "packages/eve-agent/src/rangent-cli.ts"
    );
  });

  it("pnpm rangent dry-runs a user task without leaking credentials", () => {
    const result = spawnSync(
      "corepack",
      ["pnpm", "rangent", "--dry-run", "open TextEdit and write a note"],
      {
        cwd: repoRoot,
        encoding: "utf8",
        env: {
          ...process.env,
          AI_GATEWAY_API_KEY: "secret-dry-run-key",
          RANGENT_BRIDGE_SOCKET: "/tmp/rangent-dry-run.sock"
        }
      }
    );

    expect(result.status, result.stderr).toBe(0);
    expect(result.stdout).toContain("Rangent task dry run");
    expect(result.stdout).toContain("open TextEdit and write a note");
    expect(result.stdout).toContain("eve host:");
    expect(result.stdout).not.toContain("eve eval task-runner");
    expect(result.stdout).not.toContain("secret-dry-run-key");
  });

  it("package script has valid shell syntax", () => {
    const result = spawnSync("bash", ["-n", scriptPath("package-rangent-app.sh")], {
      encoding: "utf8"
    });

    expect(result.status, result.stderr).toBe(0);
  });

  it("package script dry-run shows the repeatable app lifecycle without secrets", () => {
    const result = spawnSync(scriptPath("package-rangent-app.sh"), [], {
      cwd: repoRoot,
      encoding: "utf8",
      env: {
        ...process.env,
        RANGENT_DRY_RUN: "1",
        RANGENT_APP_PATH: "/tmp/RangentDryRun.app",
        RANGENT_CODESIGN_IDENTITY: "Apple Development: Test",
        RANGENT_ENV_FILE: "/tmp/rangent-missing.env"
      }
    });

    expect(result.status, result.stderr).toBe(0);
    expect(result.stdout).toContain("swift build");
    expect(result.stdout).toContain("codesign identity: Apple Development: Test");
    expect(result.stdout).toContain("lsregister");
    expect(result.stdout).toContain("waiting for bridge permissions.status");
    expect(result.stdout).toContain("permissions.status");
    expect(result.stdout).not.toContain("AI_GATEWAY_API_KEY=");
  });

  it("doctor script has valid shell syntax", () => {
    const result = spawnSync("bash", ["-n", scriptPath("rangent-doctor.sh")], {
      encoding: "utf8"
    });

    expect(result.status, result.stderr).toBe(0);
  });

  it("doctor script can report a missing app without failing in non-strict mode", () => {
    const result = spawnSync(scriptPath("rangent-doctor.sh"), [], {
      cwd: repoRoot,
      encoding: "utf8",
      env: {
        ...process.env,
        // Blank out any real key inherited from the developer's shell; the
        // doctor script treats empty as unset and the test asserts "unset".
        AI_GATEWAY_API_KEY: "",
        RANGENT_APP_PATH: "/tmp/RangentMissing.app",
        RANGENT_BRIDGE_SOCKET: "/tmp/rangent-missing.sock",
        RANGENT_ENV_FILE: "/tmp/rangent-missing.env",
        RANGENT_DOCTOR_SKIP_LAUNCHCTL: "1",
        RANGENT_DOCTOR_STRICT: "0"
      }
    });

    expect(result.status, result.stderr).toBe(0);
    expect(result.stdout).toContain("Rangent Doctor");
    expect(result.stdout).toContain("app path: /tmp/RangentMissing.app");
    expect(result.stdout).toContain("app exists: no");
    expect(result.stdout).toContain("socket alive: no");
    expect(result.stdout).toContain("AI_GATEWAY_API_KEY: unset");
  });

  it("doctor script parses noisy codesign output without pipefail exits", () => {
    const tempRoot = fs.mkdtempSync(path.join(os.tmpdir(), "rangent-doctor-"));
    const fakeBin = path.join(tempRoot, "bin");
    const appPath = path.join(tempRoot, "Rangent.app");
    const contentsPath = path.join(appPath, "Contents");
    fs.mkdirSync(fakeBin, { recursive: true });
    fs.mkdirSync(contentsPath, { recursive: true });
    fs.writeFileSync(
      path.join(contentsPath, "Info.plist"),
      `<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0"><dict><key>CFBundleIdentifier</key><string>dev.rangent.mac</string></dict></plist>
`
    );
    const fakeCodesign = path.join(fakeBin, "codesign");
    fs.writeFileSync(
      fakeCodesign,
      `#!/usr/bin/env bash
for i in $(seq 1 10000); do
  echo "Authority=Apple Development: Fake"
done
`
    );
    fs.chmodSync(fakeCodesign, 0o755);

    const result = spawnSync(scriptPath("rangent-doctor.sh"), [], {
      cwd: repoRoot,
      encoding: "utf8",
      env: {
        ...process.env,
        PATH: `${fakeBin}:${process.env.PATH ?? ""}`,
        RANGENT_APP_PATH: appPath,
        RANGENT_BRIDGE_SOCKET: path.join(tempRoot, "missing.sock"),
        RANGENT_ENV_FILE: path.join(tempRoot, "missing.env"),
        RANGENT_DOCTOR_SKIP_LAUNCHCTL: "1",
        RANGENT_DOCTOR_STRICT: "0"
      }
    });

    expect(result.status, result.stderr).toBe(0);
    expect(result.stdout).toContain(
      "codesign authority: Apple Development: Fake"
    );
  });
});

function scriptPath(name: string) {
  return path.join(repoRoot, "scripts", name);
}
