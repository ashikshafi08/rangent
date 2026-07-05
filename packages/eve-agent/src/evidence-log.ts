import fs from "node:fs";
import os from "node:os";
import path from "node:path";
import { randomUUID } from "node:crypto";

const EVIDENCE_SCHEMA_VERSION = 1;

export interface EvidenceLog {
  readonly path: string;
  readonly runId: string;
  write(event: string, data?: Record<string, unknown>): void;
}

export interface EvidenceLogOptions {
  path?: string;
  runId?: string;
  now?: () => Date;
}

export function createEvidenceLog(options: EvidenceLogOptions = {}): EvidenceLog {
  const runId = options.runId ?? `run_${randomUUID()}`;
  const logPath = options.path ?? defaultEvidencePath(runId);
  const now = options.now ?? (() => new Date());
  let seq = 0;

  fs.mkdirSync(path.dirname(logPath), { mode: 0o700, recursive: true });
  if (!fs.existsSync(logPath)) {
    fs.closeSync(fs.openSync(logPath, "wx", 0o600));
  }
  fs.chmodSync(logPath, 0o600);

  return {
    path: logPath,
    runId,
    write(event, data = {}) {
      seq += 1;
      const record = {
        schemaVersion: EVIDENCE_SCHEMA_VERSION,
        runId,
        seq,
        ts: now().toISOString(),
        event,
        ...redactEvidenceRecord(data)
      };
      fs.appendFileSync(logPath, `${JSON.stringify(record)}\n`, {
        encoding: "utf8",
        mode: 0o600
      });
    }
  };
}

export function defaultEvidencePath(runId: string, now = new Date()) {
  const yyyyMmDd = now.toISOString().slice(0, 10);
  return path.join(
    os.homedir(),
    "Library",
    "Application Support",
    "Rangent",
    "evidence",
    "runs",
    yyyyMmDd,
    `${runId}.jsonl`
  );
}

export function redactEvidence(value: unknown): unknown {
  return JSON.parse(
    JSON.stringify(value, (key, nestedValue) => {
      const lowerKey = key.toLowerCase();
      if (
        lowerKey.includes("key") ||
        lowerKey.includes("token") ||
        lowerKey.includes("secret")
      ) {
        return typeof nestedValue === "string" && nestedValue.length > 0
          ? "[redacted]"
          : nestedValue;
      }

      if (typeof nestedValue === "string" && nestedValue.length > 500) {
        return `${redactSecretLikeString(nestedValue.slice(0, 500))}...`;
      }

      if (typeof nestedValue === "string") {
        return redactSecretLikeString(nestedValue);
      }

      return nestedValue;
    })
  );
}

function redactEvidenceRecord(value: Record<string, unknown>) {
  const redacted = redactEvidence(value);
  return redacted && typeof redacted === "object"
    ? (redacted as Record<string, unknown>)
    : {};
}

function redactSecretLikeString(value: string) {
  return value
    .replace(
      /\b(AI_GATEWAY_API_KEY|VERCEL_OIDC_TOKEN)\s*=\s*[^\s"'`]+/gu,
      "$1=[redacted]"
    )
    .replace(/--api-key\s+[^\s"'`]+/gu, "--api-key [redacted]")
    .replace(/\bctx7sk-[A-Za-z0-9_-]+/gu, "[redacted]")
    .replace(/\bvck_[A-Za-z0-9]+/gu, "[redacted]")
    .replace(/\bgh[opsu]_[A-Za-z0-9_]+/gu, "[redacted]");
}
