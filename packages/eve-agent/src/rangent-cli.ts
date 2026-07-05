import { spawn } from "node:child_process";
import { randomUUID } from "node:crypto";
import fs from "node:fs";
import path from "node:path";
import { fileURLToPath } from "node:url";
import { BridgeClient } from "./bridge-client.js";
import {
  RANGENT_TASK_EXPECT_MAC_TOOL_ENV,
  RANGENT_TASK_PROMPT_ENV,
  taskRunnerEval
} from "../evals/task-runner.eval.js";

const REPO_ROOT = path.resolve(
  path.dirname(fileURLToPath(import.meta.url)),
  "../../.."
);
const DEFAULT_ENV_FILE = path.join(REPO_ROOT, ".env");
const DEFAULT_BRIDGE_SOCKET = "/tmp/rangent-bridge.sock";
const EVE_COMMAND = [
  "corepack",
  "pnpm",
  "--filter",
  "@rangent/eve-agent",
  "exec",
  "eve",
  "eval",
  taskRunnerEval.name
] as const;

type RangentCliOptions =
  | { kind: "help" }
  | { kind: "run"; task: string; dryRun: boolean; expectMacTool: boolean }
  | { kind: "error"; message: string };

type CliEnv = NodeJS.ProcessEnv;

interface PermissionStatus {
  accessibilityTrusted?: unknown;
  screenRecordingGranted?: unknown;
}

export function parseRangentArgs(argv: readonly string[]): RangentCliOptions {
  let dryRun = false;
  let expectMacTool = true;
  let parseFlags = true;
  const taskParts: string[] = [];

  for (const arg of argv) {
    if (parseFlags && arg === "--") {
      parseFlags = false;
      continue;
    }

    if (parseFlags && (arg === "--help" || arg === "-h")) {
      return { kind: "help" };
    }

    if (parseFlags && arg === "--dry-run") {
      dryRun = true;
      continue;
    }

    if (parseFlags && arg === "--no-mac-tool-evidence") {
      expectMacTool = false;
      continue;
    }

    if (parseFlags && arg.startsWith("-")) {
      return { kind: "error", message: `Unknown option: ${arg}` };
    }

    taskParts.push(arg);
  }

  const task = taskParts.join(" ").trim();
  if (task.length === 0) {
    return {
      kind: "error",
      message: "Missing task. Example: pnpm rangent \"open TextEdit and write a note\""
    };
  }

  return { kind: "run", task, dryRun, expectMacTool };
}

export async function runRangentCli(
  argv: readonly string[],
  env: CliEnv = process.env
) {
  const parsed = parseRangentArgs(argv);

  if (parsed.kind === "help") {
    printHelp();
    return 0;
  }

  if (parsed.kind === "error") {
    console.error(parsed.message);
    printHelp();
    return 1;
  }

  const childEnv = buildTaskRunnerEnv(parsed.task, parsed.expectMacTool, env);

  if (parsed.dryRun) {
    printDryRun(parsed.task, childEnv);
    return 0;
  }

  if (!hasAiCredential(childEnv)) {
    console.error(
      "Missing AI credentials. Set AI_GATEWAY_API_KEY or VERCEL_OIDC_TOKEN in your shell or .env."
    );
    return 1;
  }

  const permissions = await readBridgePermissions(childEnv);
  if (
    permissions.accessibilityTrusted !== true ||
    permissions.screenRecordingGranted !== true
  ) {
    console.error(
      "Rangent bridge is reachable, but macOS permissions are not fully granted."
    );
    console.error(
      `Accessibility: ${formatBoolean(permissions.accessibilityTrusted)}`
    );
    console.error(
      `Screen Recording: ${formatBoolean(permissions.screenRecordingGranted)}`
    );
    console.error("Run scripts/rangent-doctor.sh for the full permission check.");
    return 1;
  }

  console.log("Rangent task runner");
  console.log(`task: ${parsed.task}`);
  console.log(
    `bridge: accessibility=${formatBoolean(
      permissions.accessibilityTrusted
    )} screenRecording=${formatBoolean(permissions.screenRecordingGranted)}`
  );
  console.log(`eve: ${formatEveCommand()}`);

  return runEveTask(childEnv);
}

export function buildTaskRunnerEnv(
  task: string,
  expectMacTool: boolean,
  env: CliEnv = process.env
): CliEnv {
  const nextEnv: CliEnv = { ...env };
  const envFile = nextEnv.RANGENT_ENV_FILE ?? DEFAULT_ENV_FILE;
  loadEnvFile(envFile, nextEnv);
  nextEnv[RANGENT_TASK_PROMPT_ENV] = task;
  nextEnv[RANGENT_TASK_EXPECT_MAC_TOOL_ENV] = expectMacTool ? "1" : "0";
  return nextEnv;
}

export function loadEnvFile(envFile: string, env: CliEnv) {
  if (!fs.existsSync(envFile)) {
    return;
  }

  for (const rawLine of fs.readFileSync(envFile, "utf8").split(/\r?\n/u)) {
    const line = rawLine.trim();
    if (line.length === 0 || line.startsWith("#")) {
      continue;
    }

    const match = /^(?:export\s+)?([A-Za-z_][A-Za-z0-9_]*)=(.*)$/u.exec(line);
    if (match === null) {
      continue;
    }

    const [, key, rawValue] = match;
    if (env[key] !== undefined && env[key] !== "") {
      continue;
    }

    env[key] = stripEnvQuotes(rawValue.trim());
  }
}

function stripEnvQuotes(value: string) {
  if (value.length < 2) {
    return value;
  }

  const quote = value[0];
  if ((quote !== "\"" && quote !== "'") || value.at(-1) !== quote) {
    return value;
  }

  const unquoted = value.slice(1, -1);
  if (quote === "'") {
    return unquoted;
  }

  return unquoted
    .replaceAll("\\n", "\n")
    .replaceAll("\\\"", "\"")
    .replaceAll("\\\\", "\\");
}

async function readBridgePermissions(env: CliEnv): Promise<PermissionStatus> {
  const client = new BridgeClient(env.RANGENT_BRIDGE_SOCKET ?? DEFAULT_BRIDGE_SOCKET);
  const result = await client.request({
    id: `rangent-cli-${randomUUID()}`,
    method: "permissions.status",
    params: {}
  });

  if (result === null || typeof result !== "object") {
    throw new Error("Bridge permissions.status returned a non-object result");
  }

  return result as PermissionStatus;
}

function runEveTask(env: CliEnv) {
  return new Promise<number>((resolve) => {
    const [command, ...args] = EVE_COMMAND;
    const child = spawn(command, args, {
      cwd: REPO_ROOT,
      env,
      stdio: "inherit"
    });

    child.once("error", (error) => {
      console.error(`Failed to start Eve task runner: ${error.message}`);
      resolve(1);
    });

    child.once("exit", (code, signal) => {
      if (signal !== null) {
        console.error(`Eve task runner exited from signal ${signal}.`);
        resolve(1);
        return;
      }

      resolve(code ?? 1);
    });
  });
}

function printDryRun(task: string, env: CliEnv) {
  console.log("Rangent task dry run");
  console.log(`task: ${task}`);
  console.log(`eve: ${formatEveCommand()}`);
  console.log(
    `env: AI_GATEWAY_API_KEY=${formatSet(env.AI_GATEWAY_API_KEY)} VERCEL_OIDC_TOKEN=${formatSet(
      env.VERCEL_OIDC_TOKEN
    )}`
  );
  console.log("bridge: skipped");
}

function printHelp() {
  console.log(`Usage: pnpm rangent [options] "task"

Options:
  --dry-run                Print the Eve dispatch without running it.
  --no-mac-tool-evidence   Do not require a mac tool call in the task eval.
  -h, --help               Show this help.

Examples:
  pnpm rangent "open TextEdit and write a note"
  pnpm rangent --dry-run "open TextEdit and write a note"`);
}

function hasAiCredential(env: CliEnv) {
  return hasValue(env.AI_GATEWAY_API_KEY) || hasValue(env.VERCEL_OIDC_TOKEN);
}

function hasValue(value: string | undefined) {
  return value !== undefined && value.trim().length > 0;
}

function formatSet(value: string | undefined) {
  return hasValue(value) ? "set" : "unset";
}

function formatBoolean(value: unknown) {
  return value === true ? "true" : value === false ? "false" : "unknown";
}

function formatEveCommand() {
  return EVE_COMMAND.join(" ");
}

function isDirectInvocation() {
  const invokedPath = process.argv[1];
  if (invokedPath === undefined) {
    return false;
  }

  return path.resolve(invokedPath) === fileURLToPath(import.meta.url);
}

if (isDirectInvocation()) {
  runRangentCli(process.argv.slice(2)).then(
    (exitCode) => {
      process.exitCode = exitCode;
    },
    (error: unknown) => {
      console.error(error instanceof Error ? error.message : String(error));
      process.exitCode = 1;
    }
  );
}
