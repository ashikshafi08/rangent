import fs from "node:fs";
import os from "node:os";
import path from "node:path";
import { describe, expect, it } from "vitest";
import { createEvidenceLog, redactEvidence } from "../src/evidence-log.js";

describe("createEvidenceLog", () => {
  it("writes private JSONL events with increasing sequence numbers", () => {
    const tempRoot = fs.mkdtempSync(path.join(os.tmpdir(), "rangent-evidence-"));
    const logPath = path.join(tempRoot, "run.jsonl");
    const log = createEvidenceLog({ path: logPath, runId: "run_test" });

    log.write("run.started", { task: "open TextEdit" });
    log.write("run.completed", { status: "succeeded" });

    const lines = fs.readFileSync(logPath, "utf8").trim().split("\n");
    expect(lines).toHaveLength(2);
    expect(JSON.parse(lines[0] ?? "")).toMatchObject({
      schemaVersion: 1,
      runId: "run_test",
      seq: 1,
      event: "run.started",
      task: "open TextEdit"
    });
    expect(JSON.parse(lines[1] ?? "")).toMatchObject({
      seq: 2,
      event: "run.completed",
      status: "succeeded"
    });
    expect(fs.statSync(logPath).mode & 0o777).toBe(0o600);
  });

  it("redacts secret-looking values inside generic output strings", () => {
    const fakeVercelKey = `vc${"k"}_fakeFixtureTokenForRedactionTest`;
    const fakeCtx7Key = `ctx${"7"}sk-fake-fixture-token`;
    const fakeOidcToken = ["abc", "def", "ghi"].join(".");
    const redacted = redactEvidence({
      event: "eve.event",
      data: {
        result: {
          output:
            `AI_GATEWAY_API_KEY=${fakeVercelKey} and VERCEL_OIDC_TOKEN=${fakeOidcToken} and npm exec @upstash/context7-mcp --api-key ${fakeCtx7Key}`
        }
      }
    });

    const serialized = JSON.stringify(redacted);
    expect(serialized).not.toContain(fakeVercelKey);
    expect(serialized).not.toContain(fakeOidcToken);
    expect(serialized).not.toContain(fakeCtx7Key);
    expect(serialized).toContain("[redacted]");
  });
});
