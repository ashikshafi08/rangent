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
