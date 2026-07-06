import { describe, expect, it } from "vitest";
import { formatDuration, summarizeEveEventTimings } from "../src/run-timing.js";

describe("summarizeEveEventTimings", () => {
  it("splits model wait, tool wait, final response, and mac method totals", () => {
    const summary = summarizeEveEventTimings([
      stepStarted(0, "turn_1", 0),
      actionsRequested(2_000, "turn_1", 0, [
        {
          callId: "call_1",
          toolName: "mac",
          input: { method: "mac.observe", params: {} }
        }
      ]),
      actionResult(2_125, "turn_1", 0, {
        callId: "call_1",
        toolName: "mac",
        output: { ok: true }
      }),
      stepCompleted(2_150, "turn_1", 0),
      stepStarted(2_200, "turn_1", 1),
      stepCompleted(4_700, "turn_1", 1)
    ]);

    expect(summary).toMatchObject({
      eventSpanMs: 4_700,
      stepCount: 2,
      modelWaitMs: 4_500,
      toolCallMs: 125,
      finalResponseMs: 2_500,
      macWaitRequestedMs: 0,
      toolTotals: {
        mac: { calls: 1, failed: 0, totalMs: 125 }
      },
      macMethodTotals: {
        "mac.observe": { calls: 1, failed: 0, totalMs: 125 }
      }
    });
  });

  it("tracks vision calls, failed tool calls, and deliberate mac waits", () => {
    const summary = summarizeEveEventTimings([
      stepStarted(0, "turn_1", 0),
      actionsRequested(1_000, "turn_1", 0, [
        {
          callId: "call_wait",
          toolName: "mac",
          input: { method: "mac.wait", params: { ms: 750 } }
        }
      ]),
      actionResult(
        1_800,
        "turn_1",
        0,
        {
          callId: "call_wait",
          toolName: "mac",
          output: { waitedMs: 750 },
          isError: true
        },
        "failed"
      ),
      stepStarted(1_900, "turn_1", 1),
      actionsRequested(2_200, "turn_1", 1, [
        {
          callId: "call_vision",
          toolName: "vision",
          input: { question: "What is visible?" }
        }
      ]),
      actionResult(5_200, "turn_1", 1, {
        callId: "call_vision",
        toolName: "vision",
        output: { answer: "A window." }
      })
    ]);

    expect(summary.toolTotals).toMatchObject({
      mac: { calls: 1, failed: 1, totalMs: 800 },
      vision: { calls: 1, failed: 0, totalMs: 3_000 }
    });
    expect(summary.macMethodTotals["mac.wait"]).toEqual({
      calls: 1,
      failed: 1,
      totalMs: 800
    });
    expect(summary.macWaitRequestedMs).toBe(750);
  });
});

describe("formatDuration", () => {
  it("formats missing, sub-second, and second-scale durations", () => {
    expect(formatDuration(undefined)).toBe("n/a");
    expect(formatDuration(42.3)).toBe("42ms");
    expect(formatDuration(1_250)).toBe("1.3s");
  });
});

function stepStarted(atMs: number, turnId: string, stepIndex: number) {
  return event("step.started", atMs, { turnId, stepIndex });
}

function stepCompleted(atMs: number, turnId: string, stepIndex: number) {
  return event("step.completed", atMs, { turnId, stepIndex });
}

function actionsRequested(
  atMs: number,
  turnId: string,
  stepIndex: number,
  actions: unknown[]
) {
  return event("actions.requested", atMs, { turnId, stepIndex, actions });
}

function actionResult(
  atMs: number,
  turnId: string,
  stepIndex: number,
  result: unknown,
  status: "completed" | "failed" = "completed"
) {
  return event("action.result", atMs, { turnId, stepIndex, status, result });
}

function event(type: string, atMs: number, data: Record<string, unknown>) {
  return {
    type,
    data,
    meta: { at: new Date(atMs).toISOString() }
  };
}
