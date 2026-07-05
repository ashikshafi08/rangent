import { defineHook } from "eve/hooks";

export function redactToolPayload(payload: unknown) {
  if (!payload || typeof payload !== "object") return payload;
  return JSON.parse(
    JSON.stringify(payload, (_key, value) => {
      if (typeof value === "string" && value.length > 120) {
        return `${value.slice(0, 120)}...`;
      }

      return value;
    })
  );
}

export default defineHook({
  events: {
    "action.result"(event, _ctx) {
      console.info(
        "rangent.eve.action_result",
        redactToolPayload({
          result: event.data.result,
          status: event.data.status
        })
      );
    }
  }
});
