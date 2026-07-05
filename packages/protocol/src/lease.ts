import { z } from "zod";

export const LeaseModeSchema = z.enum(["normal", "sudo"]);

export const LeaseSchema = z.object({
  id: z.string().min(1),
  mode: LeaseModeSchema,
  subject: z.string().min(1),
  intent: z.string().min(1),
  allowedMethods: z.array(z.string().min(1)),
  allowedApps: z.array(z.string().min(1)).default([]),
  allowedPathRoots: z.array(z.string().min(1)).default([]),
  createdFromTranscript: z.string().min(1),
  expiresAt: z.string().datetime(),
  revoked: z.boolean().default(false)
});

export type Lease = z.infer<typeof LeaseSchema>;
