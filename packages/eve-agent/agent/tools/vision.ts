import { defineTool } from "eve/tools";
import { z } from "zod";
import { inspectScreenshot } from "../../src/vision-client.js";

const visionInputSchema = {
  type: "object",
  properties: {
    imagePath: { type: "string", minLength: 1 },
    question: { type: "string", minLength: 1 },
    pixelWidth: { type: "number", exclusiveMinimum: 0 },
    pixelHeight: { type: "number", exclusiveMinimum: 0 },
    scaleFactor: { type: "number", exclusiveMinimum: 0 }
  },
  required: ["imagePath", "question"],
  additionalProperties: false
} as const;

const VisionToolInputSchema = z.object({
  imagePath: z.string().min(1),
  question: z.string().min(1),
  pixelWidth: z.number().positive().optional(),
  pixelHeight: z.number().positive().optional(),
  scaleFactor: z.number().positive().optional()
});

export default defineTool({
  description:
    "Ask Gemini a grounded question about a screenshot produced by mac screen.capture. " +
    "Pass imagePath plus pixelWidth, pixelHeight, and scaleFactor from screen.capture so detected " +
    "elements come back with screenPointCenter coordinates for later input.click calls. " +
    "Vision is perception only: it reports what is visible with bounding boxes and confidence; " +
    "you decide what to do with it. Use it when the accessibility tree is empty, ambiguous, " +
    "or an AX-guided action had no visible effect.",
  inputSchema: visionInputSchema,
  async execute(input) {
    return inspectScreenshot(VisionToolInputSchema.parse(input));
  }
});
