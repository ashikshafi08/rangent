import net from "node:net";
import { BridgeResponseSchema, type BridgeRequest } from "@rangent/protocol";

const DEFAULT_SOCKET_PATH = "/tmp/rangent-bridge.sock";
const DEFAULT_RESPONSE_TIMEOUT_MS = 5_000;
const DEFAULT_MAX_RESPONSE_LINE_BYTES = 1_048_576;

export interface BridgeClientOptions {
  responseTimeoutMs?: number;
  maxResponseLineBytes?: number;
}

export class BridgeClient {
  private readonly responseTimeoutMs: number;
  private readonly maxResponseLineBytes: number;

  constructor(
    private readonly socketPath = DEFAULT_SOCKET_PATH,
    options: BridgeClientOptions = {}
  ) {
    this.responseTimeoutMs = positiveFiniteOrDefault(
      options.responseTimeoutMs,
      DEFAULT_RESPONSE_TIMEOUT_MS
    );
    this.maxResponseLineBytes = positiveFiniteOrDefault(
      options.maxResponseLineBytes,
      DEFAULT_MAX_RESPONSE_LINE_BYTES
    );
  }

  request(request: BridgeRequest): Promise<unknown> {
    return new Promise((resolve, reject) => {
      const socket = net.createConnection(this.socketPath);
      let buffer = Buffer.alloc(0);
      let settled = false;

      const cleanup = () => {
        clearTimeout(responseTimer);
        socket.off("connect", onConnect);
        socket.off("data", onData);
        socket.off("error", onError);
        socket.off("close", onClose);
      };

      const settle = (settlePromise: () => void) => {
        if (settled) {
          return;
        }

        settled = true;
        cleanup();
        socket.destroy();
        settlePromise();
      };

      const responseTimer = setTimeout(() => {
        settle(() =>
          reject(
            new Error(
              "Bridge response timed out before a newline-delimited JSON frame"
            )
          )
        );
      }, this.responseTimeoutMs);
      responseTimer.unref?.();

      const onConnect = () => {
        socket.write(`${JSON.stringify(request)}\n`);
      };

      const onData = (chunk: Buffer) => {
        buffer = Buffer.concat([buffer, chunk], buffer.length + chunk.length);
        const newline = buffer.indexOf(10);
        const responseLineBytes = newline === -1 ? buffer.length : newline;

        if (responseLineBytes > this.maxResponseLineBytes) {
          settle(() =>
            reject(
              new Error("Bridge response line exceeded the maximum frame size")
            )
          );
          return;
        }

        if (newline === -1) {
          return;
        }

        const line = buffer.subarray(0, newline).toString("utf8");

        try {
          const response = BridgeResponseSchema.parse(JSON.parse(line));

          if (response.ok) {
            settle(() => resolve(response.result));
            return;
          }

          settle(() =>
            reject(new Error(`${response.error.code}: ${response.error.message}`))
          );
        } catch (error) {
          settle(() => reject(error));
        }
      };

      const onError = (error: Error) => {
        settle(() => reject(error));
      };

      const onClose = () => {
        if (buffer.length > 0) {
          settle(() =>
            reject(
              new Error(
                "Bridge socket closed before a complete response frame"
              )
            )
          );
          return;
        }

        settle(() => reject(new Error("Bridge socket closed before a response")));
      };

      socket.once("connect", onConnect);
      socket.on("data", onData);
      socket.once("error", onError);
      socket.once("close", onClose);
    });
  }
}

function positiveFiniteOrDefault(value: number | undefined, fallback: number) {
  if (value === undefined || !Number.isFinite(value) || value <= 0) {
    return fallback;
  }

  return value;
}
