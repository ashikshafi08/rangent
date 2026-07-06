export interface ToolTimingTotal {
  calls: number;
  failed: number;
  totalMs: number;
}

export interface EveEventTimingSummary {
  eventSpanMs?: number;
  stepCount: number;
  modelWaitMs: number;
  toolCallMs: number;
  finalResponseMs: number;
  macWaitRequestedMs: number;
  toolTotals: Record<string, ToolTimingTotal>;
  macMethodTotals: Record<string, ToolTimingTotal>;
}

interface PendingToolCall {
  toolName: string;
  requestedAtMs: number;
  macMethod?: string;
}

export function summarizeEveEventTimings(
  events: readonly unknown[]
): EveEventTimingSummary {
  const pendingCalls = new Map<string, PendingToolCall>();
  const stepStartedAt = new Map<string, number>();
  const stepsWithActionRequests = new Set<string>();
  const toolTotals: Record<string, ToolTimingTotal> = {};
  const macMethodTotals: Record<string, ToolTimingTotal> = {};
  let firstEventAtMs: number | undefined;
  let lastEventAtMs: number | undefined;
  let stepCount = 0;
  let modelWaitMs = 0;
  let toolCallMs = 0;
  let finalResponseMs = 0;
  let macWaitRequestedMs = 0;

  for (const event of events) {
    const atMs = eventAtMs(event);
    if (atMs !== undefined) {
      firstEventAtMs = minDefined(firstEventAtMs, atMs);
      lastEventAtMs = maxDefined(lastEventAtMs, atMs);
    }

    const type = eventType(event);
    const data = eventData(event);
    const stepKey = stepKeyFromData(data);

    if (type === "step.started" && atMs !== undefined && stepKey !== undefined) {
      stepStartedAt.set(stepKey, atMs);
      stepCount += 1;
      continue;
    }

    if (type === "actions.requested" && atMs !== undefined) {
      if (stepKey !== undefined) {
        if (!stepsWithActionRequests.has(stepKey)) {
          const startedAt = stepStartedAt.get(stepKey);
          if (startedAt !== undefined) {
            modelWaitMs += positiveDurationMs(startedAt, atMs);
          }
        }
        stepsWithActionRequests.add(stepKey);
      }

      for (const action of actionRequests(data)) {
        pendingCalls.set(action.callId, {
          toolName: action.toolName,
          requestedAtMs: atMs,
          macMethod: action.macMethod
        });

        if (action.macMethod === "mac.wait") {
          macWaitRequestedMs += action.macWaitMs ?? 0;
        }
      }
      continue;
    }

    if (type === "action.result" && atMs !== undefined) {
      const result = toolResult(data);
      const pending = result?.callId
        ? pendingCalls.get(result.callId)
        : undefined;
      if (result?.callId !== undefined) {
        pendingCalls.delete(result.callId);
      }

      const toolName = pending?.toolName ?? result?.toolName;
      if (toolName === undefined) {
        continue;
      }

      const elapsedMs =
        pending === undefined
          ? 0
          : positiveDurationMs(pending.requestedAtMs, atMs);
      const failed = actionFailed(data, result);
      addTimingTotal(toolTotals, toolName, elapsedMs, failed);
      toolCallMs += elapsedMs;

      const macMethod = pending?.macMethod;
      if (macMethod !== undefined) {
        addTimingTotal(macMethodTotals, macMethod, elapsedMs, failed);
      }
      continue;
    }

    if (type === "step.completed" && atMs !== undefined && stepKey !== undefined) {
      if (stepsWithActionRequests.has(stepKey)) {
        continue;
      }

      const startedAt = stepStartedAt.get(stepKey);
      if (startedAt !== undefined) {
        const elapsedMs = positiveDurationMs(startedAt, atMs);
        modelWaitMs += elapsedMs;
        finalResponseMs += elapsedMs;
      }
    }
  }

  return {
    eventSpanMs:
      firstEventAtMs === undefined || lastEventAtMs === undefined
        ? undefined
        : positiveDurationMs(firstEventAtMs, lastEventAtMs),
    stepCount,
    modelWaitMs: roundMs(modelWaitMs),
    toolCallMs: roundMs(toolCallMs),
    finalResponseMs: roundMs(finalResponseMs),
    macWaitRequestedMs: roundMs(macWaitRequestedMs),
    toolTotals: roundTimingTotals(toolTotals),
    macMethodTotals: roundTimingTotals(macMethodTotals)
  };
}

export function formatDuration(ms: number | undefined) {
  if (ms === undefined) {
    return "n/a";
  }

  if (ms < 1_000) {
    return `${Math.round(ms)}ms`;
  }

  return `${(ms / 1_000).toFixed(1)}s`;
}

function eventType(event: unknown) {
  const record = asRecord(event);
  return typeof record?.type === "string" ? record.type : undefined;
}

function eventData(event: unknown) {
  return asRecord(asRecord(event)?.data);
}

function eventAtMs(event: unknown) {
  const meta = asRecord(asRecord(event)?.meta);
  const at = meta?.at;
  if (typeof at !== "string") {
    return undefined;
  }

  const parsed = Date.parse(at);
  return Number.isFinite(parsed) ? parsed : undefined;
}

function stepKeyFromData(data: Record<string, unknown> | undefined) {
  const turnId = data?.turnId;
  const stepIndex = data?.stepIndex;
  if (typeof turnId !== "string" || typeof stepIndex !== "number") {
    return undefined;
  }

  return `${turnId}:${stepIndex}`;
}

function actionRequests(data: Record<string, unknown> | undefined) {
  const actions = Array.isArray(data?.actions) ? data.actions : [];

  return actions.flatMap((action): Array<{
    callId: string;
    toolName: string;
    macMethod?: string;
    macWaitMs?: number;
  }> => {
    const record = asRecord(action);
    if (record === undefined) {
      return [];
    }

    const callId = record?.callId;
    const toolName = record?.toolName;
    if (typeof callId !== "string" || typeof toolName !== "string") {
      return [];
    }

    const input = asRecord(record.input);
    const method = input?.method;
    const params = asRecord(input?.params);
    const macMethod =
      toolName === "mac" && typeof method === "string" ? method : undefined;
    const macWaitMs =
      macMethod === "mac.wait" && typeof params?.ms === "number"
        ? Math.max(0, params.ms)
        : undefined;

    return [{ callId, toolName, macMethod, macWaitMs }];
  });
}

function toolResult(data: Record<string, unknown> | undefined) {
  const result = asRecord(data?.result);
  const callId = result?.callId;
  const toolName = result?.toolName;
  return {
    callId: typeof callId === "string" ? callId : undefined,
    toolName: typeof toolName === "string" ? toolName : undefined,
    isError: result?.isError === true
  };
}

function actionFailed(
  data: Record<string, unknown> | undefined,
  result: { isError: boolean }
) {
  return data?.status !== "completed" || result.isError;
}

function addTimingTotal(
  totals: Record<string, ToolTimingTotal>,
  name: string,
  elapsedMs: number,
  failed: boolean
) {
  totals[name] ??= { calls: 0, failed: 0, totalMs: 0 };
  totals[name].calls += 1;
  totals[name].failed += failed ? 1 : 0;
  totals[name].totalMs += elapsedMs;
}

function roundTimingTotals(totals: Record<string, ToolTimingTotal>) {
  return Object.fromEntries(
    Object.entries(totals).map(([name, total]) => [
      name,
      {
        ...total,
        totalMs: roundMs(total.totalMs)
      }
    ])
  );
}

function asRecord(value: unknown): Record<string, unknown> | undefined {
  if (value === null || typeof value !== "object" || Array.isArray(value)) {
    return undefined;
  }

  return value as Record<string, unknown>;
}

function positiveDurationMs(startMs: number, endMs: number) {
  return Math.max(0, endMs - startMs);
}

function roundMs(ms: number) {
  return Math.round(ms);
}

function minDefined(current: number | undefined, next: number) {
  return current === undefined ? next : Math.min(current, next);
}

function maxDefined(current: number | undefined, next: number) {
  return current === undefined ? next : Math.max(current, next);
}
