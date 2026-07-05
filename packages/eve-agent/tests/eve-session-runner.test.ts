import type { HandleMessageStreamEvent, MessageResult } from "eve/client";
import { describe, expect, it } from "vitest";
import { summarizeTaskResult } from "../src/eve-session-runner.js";

describe("summarizeTaskResult", () => {
  it("succeeds when the session completes and mac evidence was observed", () => {
    const summary = summarizeTaskResult(
      result("completed", [
        actionResult("completed", {
          kind: "tool-result",
          toolName: "mac",
          callId: "call_1",
          output: { opened: true }
        }),
        { type: "session.completed" }
      ]),
      true
    );

    expect(summary).toMatchObject({
      ok: true,
      status: "completed",
      macToolCallCount: 1
    });
  });

  it("fails when mac evidence is required but absent", () => {
    const summary = summarizeTaskResult(
      result("completed", [{ type: "session.completed" }]),
      true
    );

    expect(summary).toMatchObject({
      ok: false,
      status: "failed",
      reason: "missing_mac_evidence"
    });
  });

  it("treats normal session waiting as success after mac evidence", () => {
    const summary = summarizeTaskResult(
      result("waiting", [
        actionResult("completed", {
          kind: "tool-result",
          toolName: "mac",
          callId: "call_1",
          output: { typed: true }
        }),
        { type: "session.waiting", data: { wait: "next-user-message" } }
      ]),
      true
    );

    expect(summary).toMatchObject({
      ok: true,
      status: "waiting",
      macToolCallCount: 1
    });
  });

  it("fails when the session ends on an unrecovered mac failure", () => {
    const summary = summarizeTaskResult(
      result("waiting", [
        actionResult("failed", {
          kind: "tool-result",
          toolName: "mac",
          callId: "call_1",
          output: "authority_denied: lease is expired",
          isError: true
        }),
        { type: "session.waiting", data: { wait: "next-user-message" } }
      ]),
      true
    );

    expect(summary).toMatchObject({
      ok: false,
      status: "failed",
      reason: "mac_tool_failed",
      macToolCallCount: 1,
      macToolFailureCount: 1
    });
  });

  it("succeeds when the agent recovers from a failed mac call", () => {
    const summary = summarizeTaskResult(
      result("completed", [
        actionResult("failed", {
          kind: "tool-result",
          toolName: "mac",
          callId: "call_1",
          output: "app_not_frontmost: activation raced with user input",
          isError: true
        }),
        actionResult("completed", {
          kind: "tool-result",
          toolName: "mac",
          callId: "call_2",
          output: { activated: true }
        }),
        actionResult("completed", {
          kind: "tool-result",
          toolName: "mac",
          callId: "call_3",
          output: { typed: true }
        }),
        { type: "session.completed" }
      ]),
      true
    );

    expect(summary).toMatchObject({
      ok: true,
      status: "completed",
      macToolCallCount: 3,
      macToolFailureCount: 1
    });
  });

  it("reports a waiting session as needing input instead of success", () => {
    const summary = summarizeTaskResult(
      result("waiting", [
        {
          type: "input.requested",
          data: { requests: [], sequence: 1, stepIndex: 0, turnId: "turn_1" }
        },
        { type: "session.waiting", data: { wait: "next-user-message" } }
      ]),
      false
    );

    expect(summary).toMatchObject({
      ok: false,
      status: "waiting",
      reason: "needs_input"
    });
  });

  it("reports Eve failures with their stable error code and message", () => {
    const summary = summarizeTaskResult(
      result("failed", [
        {
          type: "session.failed",
          data: {
            code: "model_error",
            message: "model failed",
            sessionId: "ses_1"
          }
        }
      ]),
      false
    );

    expect(summary).toMatchObject({
      ok: false,
      status: "failed",
      reason: "eve_failed",
      error: { code: "model_error", message: "model failed" }
    });
  });
});

function result(
  status: MessageResult["status"],
  events: HandleMessageStreamEvent[]
): MessageResult {
  return {
    data: undefined,
    events,
    inputRequests: [],
    message: "done",
    sessionId: "ses_1",
    status
  };
}

function actionResult(
  status: "completed" | "failed" | "rejected",
  result: unknown
): HandleMessageStreamEvent {
  return {
    type: "action.result",
    data: {
      result,
      sequence: 1,
      stepIndex: 0,
      status,
      turnId: "turn_1"
    }
  } as HandleMessageStreamEvent;
}
