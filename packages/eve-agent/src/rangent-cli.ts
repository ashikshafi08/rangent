import { spawn, type ChildProcess } from "node:child_process";
import { randomUUID } from "node:crypto";
import fs from "node:fs";
import net from "node:net";
import os from "node:os";
import path from "node:path";
import { performance } from "node:perf_hooks";
import { fileURLToPath } from "node:url";
import { BridgeClient } from "./bridge-client.js";
import {
  readEveHostRegistry,
  removeEveHostRegistry,
  resolveEveHostRegistryPath,
  writeEveHostRegistry
} from "./eve-host-registry.js";
import { createEvidenceLog } from "./evidence-log.js";
import {
  runEveSessionTask,
  type EveSessionTiming
} from "./eve-session-runner.js";
import { formatDuration } from "./run-timing.js";

const REPO_ROOT = path.resolve(
  path.dirname(fileURLToPath(import.meta.url)),
  "../../.."
);
const DEFAULT_ENV_FILE = path.join(REPO_ROOT, ".env");
const DEFAULT_BRIDGE_SOCKET = "/tmp/rangent-bridge.sock";
const EVE_HEALTH_TIMEOUT_MS = 30_000;
const EVE_SERVER_LOG_FILE = "eve-server.log";

type RangentCliOptions =
  | { kind: "help" }
  | { kind: "run"; task: string; dryRun: boolean; expectMacTool: boolean }
  | { kind: "error"; message: string };

type CliEnv = NodeJS.ProcessEnv;

interface PermissionStatus {
  accessibilityTrusted?: unknown;
  screenRecordingGranted?: unknown;
}

interface CliRunTiming {
  totalMs: number;
  envMs: number;
  bridgePermissionsMs?: number;
  eveStartupMs?: number;
  eveSession?: EveSessionTiming;
}

export type EveServerPlan =
  | { kind: "managed" }
  | { kind: "external"; host: string };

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
  const runStartedAt = performance.now();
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

  const envStartedAt = performance.now();
  const childEnv = buildTaskRunnerEnv(parsed.task, parsed.expectMacTool, env);
  const envMs = elapsedSince(envStartedAt);
  const eveServerPlan = resolveEveServerPlan(childEnv);

  if (parsed.dryRun) {
    printDryRun(parsed.task, childEnv, eveServerPlan);
    return 0;
  }

  if (!hasAiCredential(childEnv)) {
    console.error(
      "Missing AI credentials. Set AI_GATEWAY_API_KEY or VERCEL_OIDC_TOKEN in your shell or .env."
    );
    return 1;
  }

  const bridgePermissionsStartedAt = performance.now();
  const permissions = await readBridgePermissions(childEnv);
  const bridgePermissionsMs = elapsedSince(bridgePermissionsStartedAt);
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
  const evidenceLog = createEvidenceLog({
    path: childEnv.RANGENT_EVIDENCE_PATH
  });
  childEnv.RANGENT_EVIDENCE_PATH = evidenceLog.path;
  let eveServer: ActiveEveServer | undefined;
  let eveStartupMs: number | undefined;
  evidenceLog.write("run.started", {
    task: parsed.task,
    eveServer: eveServerPlan,
    expectMacTool: parsed.expectMacTool,
    timing: {
      envMs: Math.round(envMs),
      bridgePermissionsMs: Math.round(bridgePermissionsMs)
    }
  });
  evidenceLog.write("preflight.permissions", {
    result: permissions
  });
  console.log(`evidence: ${evidenceLog.path}`);

  try {
    const eveStartupStartedAt = performance.now();
    eveServer = await startEveServer(eveServerPlan, childEnv);
    eveStartupMs = elapsedSince(eveStartupStartedAt);
    console.log(
      `eve host: ${eveServer.host}${formatEveServerSource(eveServer)}`
    );
    evidenceLog.write("eve.server.ready", {
      host: eveServer.host,
      managed: eveServer.managed,
      reused: eveServer.reused,
      keepWarm: eveServer.keepWarm
    });

    const result = await runEveSessionTask({
      task: parsed.task,
      host: eveServer.host,
      expectMacTool: parsed.expectMacTool,
      evidenceLog
    });

    if (result.message !== undefined && result.message.length > 0) {
      console.log(result.message);
    }

    if (result.ok) {
      console.log(
        `completed: session=${result.sessionId} macToolCalls=${result.macToolCallCount} macToolFailures=${result.macToolFailureCount}`
      );
      const timing = buildRunTiming({
        runStartedAt,
        envMs,
        bridgePermissionsMs,
        eveStartupMs,
        eveSession: result.timing
      });
      evidenceLog.write("run.completed", {
        status: "succeeded",
        sessionId: result.sessionId,
        macToolCallCount: result.macToolCallCount,
        macToolFailureCount: result.macToolFailureCount,
        timing
      });
      printRunTiming(timing);
      return 0;
    }

    console.error(
      `failed: ${result.reason} session=${result.sessionId} macToolCalls=${result.macToolCallCount} macToolFailures=${result.macToolFailureCount}`
    );
    if (result.error !== undefined) {
      console.error(`${result.error.code}: ${result.error.message}`);
    }
    const timing = buildRunTiming({
      runStartedAt,
      envMs,
      bridgePermissionsMs,
      eveStartupMs,
      eveSession: result.timing
    });
    evidenceLog.write("run.completed", {
      status: "failed",
      reason: result.reason,
      sessionId: result.sessionId,
      macToolCallCount: result.macToolCallCount,
      macToolFailureCount: result.macToolFailureCount,
      error: result.error,
      timing
    });
    printRunTiming(timing, console.error);
    return 1;
  } catch (error) {
    const message = error instanceof Error ? error.message : String(error);
    console.error(`Failed to run Eve session: ${message}`);
    if (eveServerPlan.kind === "external") {
      console.error(
        "Make sure the Eve host is reachable or unset RANGENT_EVE_HOST to let Rangent manage a local Eve server."
      );
    }
    const timing = buildRunTiming({
      runStartedAt,
      envMs,
      bridgePermissionsMs,
      eveStartupMs
    });
    evidenceLog.write("run.completed", {
      status: "failed",
      reason: "eve_unreachable",
      error: { message },
      timing
    });
    printRunTiming(timing, console.error);
    return 1;
  } finally {
    await eveServer?.close();
  }
}

export function buildTaskRunnerEnv(
  task: string,
  expectMacTool: boolean,
  env: CliEnv = process.env
): CliEnv {
  const nextEnv: CliEnv = { ...env };
  const envFile = nextEnv.RANGENT_ENV_FILE ?? DEFAULT_ENV_FILE;
  loadEnvFile(envFile, nextEnv);
  nextEnv.RANGENT_TASK_PROMPT = task;
  nextEnv.RANGENT_TASK_EXPECT_MAC_TOOL = expectMacTool ? "1" : "0";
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

export function resolveEveServerPlan(env: CliEnv): EveServerPlan {
  const host = env.RANGENT_EVE_HOST?.trim();
  return host === undefined || host.length === 0
    ? { kind: "managed" }
    : { kind: "external", host };
}

function printDryRun(task: string, env: CliEnv, eveServerPlan: EveServerPlan) {
  console.log("Rangent task dry run");
  console.log(`task: ${task}`);
  console.log(
    `eve host: ${
      eveServerPlan.kind === "external"
        ? eveServerPlan.host
        : "managed local dev server"
    }`
  );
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

function buildRunTiming(input: {
  runStartedAt: number;
  envMs: number;
  bridgePermissionsMs?: number;
  eveStartupMs?: number;
  eveSession?: EveSessionTiming;
}): CliRunTiming {
  return {
    totalMs: Math.round(elapsedSince(input.runStartedAt)),
    envMs: Math.round(input.envMs),
    bridgePermissionsMs: roundOptionalMs(input.bridgePermissionsMs),
    eveStartupMs: roundOptionalMs(input.eveStartupMs),
    eveSession: input.eveSession
  };
}

function printRunTiming(
  timing: CliRunTiming,
  write: (message: string) => void = console.log
) {
  write(formatRunTiming(timing));
}

function formatRunTiming(timing: CliRunTiming) {
  const events = timing.eveSession?.events;
  const toolTotals = events?.toolTotals ?? {};
  const parts = [
    `total=${formatDuration(timing.totalMs)}`,
    `preflight=${formatDuration(timing.bridgePermissionsMs)}`,
    `eveStart=${formatDuration(timing.eveStartupMs)}`
  ];

  if (timing.eveSession !== undefined) {
    parts.push(`eveSession=${formatDuration(timing.eveSession.totalMs)}`);
    parts.push(`modelWait=${formatDuration(events?.modelWaitMs)}`);
    parts.push(`toolCalls=${formatDuration(events?.toolCallMs)}`);
    parts.push(`mac=${formatDuration(toolTotals.mac?.totalMs)}`);
    parts.push(`vision=${formatDuration(toolTotals.vision?.totalMs)}`);
    parts.push(`intentionalWait=${formatDuration(events?.macWaitRequestedMs)}`);
    parts.push(`steps=${String(events?.stepCount ?? 0)}`);
  }

  return `timing: ${parts.join(" · ")}`;
}

function elapsedSince(startMs: number) {
  return performance.now() - startMs;
}

function roundOptionalMs(value: number | undefined) {
  return value === undefined ? undefined : Math.round(value);
}

interface ActiveEveServer {
  host: string;
  managed: boolean;
  reused: boolean;
  keepWarm: boolean;
  close(): Promise<void>;
}

async function startEveServer(
  plan: EveServerPlan,
  env: CliEnv
): Promise<ActiveEveServer> {
  if (plan.kind === "external") {
    return {
      host: plan.host,
      managed: false,
      reused: true,
      keepWarm: false,
      close: async () => undefined
    };
  }

  const reusableServer = await findReusableEveServer(env);
  if (reusableServer !== undefined) {
    return reusableServer;
  }

  if (shouldKeepEveWarm(env)) {
    return startWarmManagedEveServer(env);
  }

  return startEphemeralManagedEveServer(env);
}

async function findReusableEveServer(
  env: CliEnv
): Promise<ActiveEveServer | undefined> {
  const registryPath = resolveEveHostRegistryPath(env);
  const record = readEveHostRegistry(registryPath, REPO_ROOT);
  if (record === undefined) {
    return undefined;
  }

  if (!(await isEveHostHealthy(record.host))) {
    removeEveHostRegistry(registryPath);
    return undefined;
  }

  return {
    host: record.host,
    managed: true,
    reused: true,
    keepWarm: true,
    close: async () => undefined
  };
}

async function startWarmManagedEveServer(env: CliEnv): Promise<ActiveEveServer> {
  const port = await getAvailablePort();
  const host = `http://127.0.0.1:${port}`;
  const logPath = defaultEveServerLogPath();
  fs.mkdirSync(path.dirname(logPath), { recursive: true, mode: 0o700 });
  const logFd = fs.openSync(logPath, "a", 0o600);
  const child = spawnManagedEveServer({
    port,
    env,
    detached: true,
    stdio: ["ignore", logFd, logFd]
  });
  fs.closeSync(logFd);
  child.process.unref();

  try {
    await waitForEveHealth(
      host,
      child.process,
      () => ` See ${logPath} for Eve server logs.`,
      () => child.spawnError
    );
  } catch (error) {
    removeEveHostRegistry(resolveEveHostRegistryPath(env));
    throw error;
  }

  writeEveHostRegistry(resolveEveHostRegistryPath(env), {
    host,
    pid: child.process.pid ?? undefined,
    repoRoot: REPO_ROOT,
    startedAt: new Date().toISOString(),
    logPath
  });

  return {
    host,
    managed: true,
    reused: false,
    keepWarm: true,
    close: async () => undefined
  };
}

async function startEphemeralManagedEveServer(
  env: CliEnv
): Promise<ActiveEveServer> {
  const port = await getAvailablePort();
  const host = `http://127.0.0.1:${port}`;
  const child = spawnManagedEveServer({
    port,
    env,
    detached: false,
    stdio: ["ignore", "pipe", "pipe"]
  });

  let recentOutput = "";
  const rememberOutput = (chunk: Buffer) => {
    recentOutput = `${recentOutput}${chunk.toString("utf8")}`.slice(-4_000);
    if (env.RANGENT_EVE_SERVER_LOGS === "1") {
      process.stderr.write(chunk);
    }
  };
  child.process.stdout?.on("data", rememberOutput);
  child.process.stderr?.on("data", rememberOutput);

  try {
    await waitForEveHealth(
      host,
      child.process,
      () => recentOutput,
      () => child.spawnError
    );
  } catch (error) {
    await stopManagedEveServer(child.process);
    throw error;
  }

  return {
    host,
    managed: true,
    reused: false,
    keepWarm: false,
    close: () => stopManagedEveServer(child.process)
  };
}

interface ManagedEveSpawn {
  process: ChildProcess;
  spawnError?: Error;
}

function spawnManagedEveServer(options: {
  port: number;
  env: CliEnv;
  detached: boolean;
  stdio: ["ignore", "pipe", "pipe"] | ["ignore", number, number];
}): ManagedEveSpawn {
  const child = spawn(
    "corepack",
    [
      "pnpm",
      "--filter",
      "@rangent/eve-agent",
      "exec",
      "eve",
      "dev",
      "--no-ui",
      "--port",
      String(options.port)
    ],
    {
      cwd: REPO_ROOT,
      env: options.env,
      detached: options.detached,
      stdio: options.stdio
    }
  );

  const managed: ManagedEveSpawn = { process: child };
  child.once("error", (error) => {
    managed.spawnError = error;
  });

  return managed;
}

function getAvailablePort() {
  return new Promise<number>((resolve, reject) => {
    const server = net.createServer();
    server.once("error", reject);
    server.listen(0, "127.0.0.1", () => {
      const address = server.address();
      if (address === null || typeof address === "string") {
        server.close(() => reject(new Error("Could not allocate an Eve port")));
        return;
      }

      server.close(() => resolve(address.port));
    });
  });
}

async function waitForEveHealth(
  host: string,
  child: ChildProcess,
  recentOutput: () => string,
  childError: () => Error | undefined
) {
  const deadline = Date.now() + EVE_HEALTH_TIMEOUT_MS;

  while (Date.now() < deadline) {
    const startupError = childError();
    if (startupError !== undefined) {
      throw new Error(
        `Managed Eve server failed to start: ${
          startupError.message
        }.${formatRecentOutput(recentOutput())}`
      );
    }

    if (child.exitCode !== null) {
      throw new Error(
        `Managed Eve server exited before health check passed.${formatRecentOutput(
          recentOutput()
        )}`
      );
    }

    try {
      const response = await fetch(`${host}/eve/v1/health`);
      if (response.ok) {
        return;
      }
    } catch {
      // Server is still starting.
    }

    await delay(250);
  }

  throw new Error(
    `Timed out waiting for managed Eve server at ${host}.${formatRecentOutput(
      recentOutput()
    )}`
  );
}

async function isEveHostHealthy(host: string) {
  try {
    const response = await fetch(`${host}/eve/v1/health`, {
      signal: AbortSignal.timeout(1_000)
    });
    return response.ok;
  } catch {
    return false;
  }
}

export function stopManagedEveServer(
  child: ChildProcess,
  escalationMs = 2_000,
  forceKillMs = 2_000
) {
  return new Promise<void>((resolve) => {
    if (child.exitCode !== null || child.signalCode !== null) {
      resolve();
      return;
    }

    let settled = false;
    const timers: NodeJS.Timeout[] = [];
    const settle = () => {
      if (settled) {
        return;
      }

      settled = true;
      for (const timer of timers) {
        clearTimeout(timer);
      }
      child.off("exit", settle);
      child.off("error", settle);
      resolve();
    };

    const sigtermTimer = setTimeout(() => {
      child.kill("SIGTERM");
    }, escalationMs);
    const sigkillTimer = setTimeout(() => {
      child.kill("SIGKILL");
      settle();
    }, escalationMs + forceKillMs);
    timers.push(sigtermTimer, sigkillTimer);
    sigtermTimer.unref?.();
    sigkillTimer.unref?.();
    child.once("exit", settle);
    child.once("error", settle);
    child.kill("SIGINT");
  });
}

function delay(ms: number) {
  return new Promise((resolve) => setTimeout(resolve, ms));
}

function shouldKeepEveWarm(env: CliEnv) {
  return env.RANGENT_EVE_KEEP_WARM !== "0";
}

function defaultEveServerLogPath() {
  return path.join(
    os.homedir(),
    "Library",
    "Application Support",
    "Rangent",
    "logs",
    EVE_SERVER_LOG_FILE
  );
}

function formatEveServerSource(server: ActiveEveServer) {
  if (!server.managed) {
    return "";
  }

  if (server.reused) {
    return " (warm)";
  }

  return server.keepWarm ? " (managed warm)" : " (managed)";
}

function formatRecentOutput(output: string) {
  return output.length === 0 ? "" : ` Recent Eve output:\n${output}`;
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
