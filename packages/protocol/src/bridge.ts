import { z } from "zod";
import { JsonObjectSchema, JsonValueSchema } from "./json.js";

export const BridgeRequestSchema = z.object({
  id: z.string().min(1),
  method: z.string().min(1),
  leaseId: z.string().min(1).optional(),
  params: JsonObjectSchema.default({})
});

export const BridgeSuccessSchema = z.object({
  id: z.string().min(1),
  ok: z.literal(true),
  result: JsonValueSchema
});

export const BridgeFailureSchema = z.object({
  id: z.string().min(1),
  ok: z.literal(false),
  error: z.object({
    code: z.string().min(1),
    message: z.string().min(1),
    recoverable: z.boolean()
  })
});

export const BridgeResponseSchema = z.discriminatedUnion("ok", [
  BridgeSuccessSchema,
  BridgeFailureSchema
]);

export type BridgeRequest = z.infer<typeof BridgeRequestSchema>;
export type BridgeResponse = z.infer<typeof BridgeResponseSchema>;
