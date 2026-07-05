import net from "node:net";
import os from "node:os";
import path from "node:path";
import { afterEach, describe, expect, it } from "vitest";
import { BridgeClient } from "../src/bridge-client.js";

let server: net.Server | undefined;

afterEach(async () => {
  if (!server) {
    return;
  }

  await new Promise<void>((resolve, reject) => {
    server!.close((error) => {
      if (error) {
        reject(error);
        return;
      }

      resolve();
    });
  });
  server = undefined;
});

describe("BridgeClient", () => {
  it("sends one JSON request and parses one JSON success response", async () => {
    const socketPath = testSocketPath();
    let receivedRequest = "";

    await listenOnSocket(socketPath, (socket) => {
      socket.on("data", (chunk) => {
        receivedRequest += chunk.toString("utf8");

        if (!receivedRequest.includes("\n")) {
          return;
        }

        socket.write(
          `${JSON.stringify({ id: "req_1", ok: true, result: { status: "ok" } })}\n`
        );
      });
    });

    const result = await new BridgeClient(socketPath).request({
      id: "req_1",
      method: "bridge.health",
      params: {}
    });

    expect(result).toEqual({ status: "ok" });
    expect(receivedRequest).toBe(
      `${JSON.stringify({
        id: "req_1",
        method: "bridge.health",
        params: {}
      })}\n`
    );
  });

  it("rejects one JSON failure response with the bridge error", async () => {
    const socketPath = testSocketPath();

    await listenOnSocket(socketPath, (socket) => {
      socket.on("data", () => {
        socket.write(
          `${JSON.stringify({
            id: "req_2",
            ok: false,
            error: {
              code: "permission_denied",
              message: "Accessibility permission is required",
              recoverable: true
            }
          })}\n`
        );
      });
    });

    await expect(
      new BridgeClient(socketPath).request({
        id: "req_2",
        method: "permissions.check",
        params: {}
      })
    ).rejects.toThrow("permission_denied: Accessibility permission is required");
  });

  it("rejects malformed JSON responses", async () => {
    const socketPath = testSocketPath();

    await listenOnSocket(socketPath, (socket) => {
      socket.on("data", () => {
        socket.write("{not-json}\n");
      });
    });

    await expect(
      new BridgeClient(socketPath).request({
        id: "req_3",
        method: "bridge.health",
        params: {}
      })
    ).rejects.toThrow();
  });

  it("rejects when the socket closes before a response", async () => {
    const socketPath = testSocketPath();

    await listenOnSocket(socketPath, (socket) => {
      socket.on("data", () => {
        socket.end();
      });
    });

    await expect(
      new BridgeClient(socketPath).request({
        id: "req_4",
        method: "bridge.health",
        params: {}
      })
    ).rejects.toThrow("Bridge socket closed before a response");
  });
});

function testSocketPath() {
  return path.join(
    os.tmpdir(),
    `rangent-test-${process.pid}-${Math.random().toString(16).slice(2)}.sock`
  );
}

async function listenOnSocket(
  socketPath: string,
  onConnection: (socket: net.Socket) => void
) {
  server = net.createServer(onConnection);
  await new Promise<void>((resolve) => server!.listen(socketPath, resolve));
}
