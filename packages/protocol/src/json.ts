import { z } from "zod";

export type JsonObject = { [key: string]: JsonValue };

export type JsonValue =
  | string
  | number
  | boolean
  | null
  | JsonValue[]
  | JsonObject;

export function isJsonValue(value: unknown): value is JsonValue {
  try {
    return isJsonValueInCurrentPath(value, new WeakSet<object>());
  } catch {
    return false;
  }
}

export function isJsonObject(value: unknown): value is JsonObject {
  return isPlainObject(value) && isJsonValue(value);
}

export const JsonValueSchema: z.ZodType<JsonValue> = z.custom<JsonValue>(isJsonValue, {
  message: "Expected JSON value"
});

export const JsonObjectSchema: z.ZodType<JsonObject> = z.custom<JsonObject>(isJsonObject, {
  message: "Expected JSON object"
});

function isJsonValueInCurrentPath(value: unknown, seen: WeakSet<object>): value is JsonValue {
  if (
    typeof value === "string" ||
    typeof value === "boolean" ||
    value === null
  ) {
    return true;
  }

  if (typeof value === "number") {
    return Number.isFinite(value);
  }

  if (Array.isArray(value)) {
    return isJsonArray(value, seen);
  }

  if (isPlainObject(value)) {
    return isJsonPlainObject(value, seen);
  }

  return false;
}

function isJsonArray(value: unknown[], seen: WeakSet<object>): value is JsonValue[] {
  if (seen.has(value)) {
    return false;
  }

  if (hasEnumerableSymbolKeys(value) || hasExtraEnumerableArrayKeys(value)) {
    return false;
  }

  seen.add(value);

  for (let index = 0; index < value.length; index += 1) {
    if (
      !Object.prototype.hasOwnProperty.call(value, index) ||
      !isJsonValueInCurrentPath(value[index], seen)
    ) {
      seen.delete(value);
      return false;
    }
  }

  seen.delete(value);
  return true;
}

function isJsonPlainObject(value: object, seen: WeakSet<object>): value is JsonObject {
  if (seen.has(value)) {
    return false;
  }

  if (hasEnumerableSymbolKeys(value)) {
    return false;
  }

  seen.add(value);

  for (const key of Object.keys(value)) {
    if (!isJsonValueInCurrentPath((value as Record<string, unknown>)[key], seen)) {
      seen.delete(value);
      return false;
    }
  }

  seen.delete(value);
  return true;
}

function isPlainObject(value: unknown): value is Record<string, unknown> {
  if (typeof value !== "object" || value === null) {
    return false;
  }

  const prototype = Object.getPrototypeOf(value);
  return prototype === Object.prototype || prototype === null;
}

function hasEnumerableSymbolKeys(value: object) {
  return Object.getOwnPropertySymbols(value).some((symbol) =>
    Object.prototype.propertyIsEnumerable.call(value, symbol)
  );
}

function hasExtraEnumerableArrayKeys(value: unknown[]) {
  return Object.keys(value).some((key) =>
    !Number.isInteger(Number(key)) ||
    Number(key) < 0 ||
    Number(key) >= value.length ||
    String(Number(key)) !== key
  );
}
