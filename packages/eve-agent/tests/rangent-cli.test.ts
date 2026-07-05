import { describe, expect, it } from "vitest";
import { EventEmitter } from "node:events";
import { afterEach, vi } from "vitest";
import { resolveEveServerPlan, stopManagedEveServer } from "../src/rangent-cli.js";

afterEach(() => {
  vi.useRealTimers();
});

describe("resolveEveServerPlan", () => {
  it("manages a local Eve server by default so .env credentials are inherited", () => {
    expect(resolveEveServerPlan({})).toEqual({ kind: "managed" });
  });

  it("connects to an explicit Eve host when provided", () => {
    expect(
      resolveEveServerPlan({ RANGENT_EVE_HOST: "http://127.0.0.1:55124" })
    ).toEqual({ kind: "external", host: "http://127.0.0.1:55124" });
  });

  it("waits for process exit after escalating managed Eve shutdown", async () => {
    vi.useFakeTimers();
    const child = new EventEmitter() as EventEmitter & {
      exitCode: number | null;
      signalCode: NodeJS.Signals | null;
      kill: ReturnType<typeof vi.fn>;
    };
    child.exitCode = null;
    child.signalCode = null;
    child.kill = vi.fn();

    let resolved = false;
    const stopped = stopManagedEveServer(child as never, 5).then(() => {
      resolved = true;
    });

    expect(child.kill).toHaveBeenCalledWith("SIGINT");
    await vi.advanceTimersByTimeAsync(5);
    expect(child.kill).toHaveBeenCalledWith("SIGTERM");
    expect(resolved).toBe(false);

    child.emit("exit");
    await stopped;
    expect(resolved).toBe(true);
  });
});
