import { z } from "zod";
import { JsonObjectSchema } from "./json.js";

export const ToolStatusSchema = z.enum(["executed", "denied", "failed", "needs_permission"]);

export const ToolResultSchema = z.object({
  requestId: z.string().min(1),
  leaseId: z.string().min(1),
  method: z.string().min(1),
  status: ToolStatusSchema,
  before: JsonObjectSchema.default({}),
  action: JsonObjectSchema.default({}),
  after: JsonObjectSchema.default({}),
  confidence: z.number().min(0).max(1),
  error: z.object({
    code: z.string().min(1),
    message: z.string().min(1),
    recoverable: z.boolean()
  }).nullable(),
  auditEventHash: z.string().min(1).nullable()
});

export type ToolResult = z.infer<typeof ToolResultSchema>;
