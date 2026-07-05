import { Client, type HandleMessageStreamEvent, type MessageResult } from "eve/client";
import type { EvidenceLog } from "./evidence-log.js";
import { buildTaskRunnerPrompt } from "./task-runner-prompt.js";

export interface EveTaskRunnerOptions {
  task: string;
  host: string;
  expectMacTool: boolean;
  evidenceLog?: EvidenceLog;
}

export type EveTaskRunResult =
  | {
      ok: true;
      status: "completed" | "waiting";
      message?: string;
      sessionId: string;
      macToolCallCount: number;
      macToolFailureCount: number;
    }
  | {
      ok: false;
      status: "failed" | "waiting";
      reason:
        | "eve_failed"
        | "mac_tool_failed"
        | "missing_mac_evidence"
        | "needs_input";
      message?: string;
      sessionId: string;
      macToolCallCount: number;
      macToolFailureCount: number;
      error?: { code: string; message: string };
    };

export async function runEveSessionTask(
  options: EveTaskRunnerOptions
): Promise<EveTaskRunResult> {
  const client = new Client({ host: options.host });
  await client.health();

  const prompt = buildTaskRunnerPrompt(options.task);
  const session = client.session();
  const response = await session.send({ message: prompt });

  options.evidenceLog?.write("eve.session.started", {
    host: options.host,
    sessionId: response.sessionId,
    continuationToken: response.continuationToken
  });

  const result = await response.result();
  for (const event of result.events) {
    options.evidenceLog?.write("eve.event", event as unknown as Record<string, unknown>);
  }

  const summary = summarizeTaskResult(result, options.expectMacTool);
  options.evidenceLog?.write("eve.session.completed", summary);
  return summary;
}

export function summarizeTaskResult(
  result: MessageResult,
  expectMacTool: boolean
): EveTaskRunResult {
  const macToolCallCount = countMacToolResults(result.events);
  const macToolFailureCount = countFailedMacToolResults(result.events);
  const failure = findFailure(result.events);

  if (result.status === "failed") {
    return {
      ok: false,
      status: "failed",
      reason: "eve_failed",
      message: result.message,
      sessionId: result.sessionId,
      macToolCallCount,
      macToolFailureCount,
      error: failure
    };
  }

  // Failed mac calls are recoverable signals the agent is expected to handle
  // (retry, re-route, or ask). Only an unrecovered failure — the session ending
  // on a failed mac call — fails the run.
  if (lastMacToolResultFailed(result.events)) {
    return {
      ok: false,
      status: "failed",
      reason: "mac_tool_failed",
      message: result.message,
      sessionId: result.sessionId,
      macToolCallCount,
      macToolFailureCount
    };
  }

  if (result.status === "waiting" && hasInputRequest(result)) {
    return {
      ok: false,
      status: "waiting",
      reason: "needs_input",
      message: result.message,
      sessionId: result.sessionId,
      macToolCallCount,
      macToolFailureCount
    };
  }

  if (expectMacTool && macToolCallCount === 0) {
    return {
      ok: false,
      status: "failed",
      reason: "missing_mac_evidence",
      message: result.message,
      sessionId: result.sessionId,
      macToolCallCount,
      macToolFailureCount
    };
  }

  return {
    ok: true,
    status: result.status,
    message: result.message,
    sessionId: result.sessionId,
    macToolCallCount,
    macToolFailureCount
  };
}

function countMacToolResults(events: readonly HandleMessageStreamEvent[]) {
  return events.filter((event) => {
    if (event.type !== "action.result") {
      return false;
    }

    const result = event.data.result;
    return result.kind === "tool-result" && result.toolName === "mac";
  }).length;
}

function countFailedMacToolResults(events: readonly HandleMessageStreamEvent[]) {
  return events.filter(isFailedMacToolResult).length;
}

function lastMacToolResultFailed(events: readonly HandleMessageStreamEvent[]) {
  let lastMacResult: HandleMessageStreamEvent | undefined;
  for (let index = events.length - 1; index >= 0; index -= 1) {
    const event = events[index];
    if (event.type !== "action.result") {
      continue;
    }

    const result = event.data.result;
    if (result.kind === "tool-result" && result.toolName === "mac") {
      lastMacResult = event;
      break;
    }
  }

  return lastMacResult !== undefined && isFailedMacToolResult(lastMacResult);
}

function isFailedMacToolResult(event: HandleMessageStreamEvent) {
  if (event.type !== "action.result") {
    return false;
  }

  const result = event.data.result;
  return (
    result.kind === "tool-result" &&
    result.toolName === "mac" &&
    (event.data.status !== "completed" || result.isError === true)
  );
}

function findFailure(events: readonly HandleMessageStreamEvent[]) {
  const failure = events.find(
    (event) =>
      event.type === "session.failed" ||
      event.type === "turn.failed" ||
      event.type === "step.failed"
  );

  if (failure === undefined) {
    return undefined;
  }

  return {
    code: failure.data.code,
    message: failure.data.message
  };
}

function hasInputRequest(result: MessageResult) {
  return (
    result.inputRequests.length > 0 ||
    result.events.some((event) => event.type === "input.requested")
  );
}
