import net from "node:net";
import { BridgeResponseSchema, type BridgeRequest } from "@rangent/protocol";

const DEFAULT_SOCKET_PATH = "/tmp/rangent-bridge.sock";

export class BridgeClient {
  constructor(private readonly socketPath = DEFAULT_SOCKET_PATH) {}

  request(request: BridgeRequest): Promise<unknown> {
    return new Promise((resolve, reject) => {
      const socket = net.createConnection(this.socketPath);
      let buffer = "";
      let settled = false;

      const cleanup = () => {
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
        socket.end();
        settlePromise();
      };

      const onConnect = () => {
        socket.write(`${JSON.stringify(request)}\n`);
      };

      const onData = (chunk: Buffer) => {
        buffer += chunk.toString("utf8");
        const newline = buffer.indexOf("\n");

        if (newline === -1) {
          return;
        }

        const line = buffer.slice(0, newline);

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
        settle(() => reject(new Error("Bridge socket closed before a response")));
      };

      socket.once("connect", onConnect);
      socket.on("data", onData);
      socket.once("error", onError);
      socket.once("close", onClose);
    });
  }
}
