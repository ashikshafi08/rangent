import fs from "node:fs";
import { readFile } from "node:fs/promises";
import os from "node:os";
import path from "node:path";
import { generateObject } from "ai";
import { z } from "zod";

export const DEFAULT_VISION_MODEL = "google/gemini-3.5-flash";

const VISION_TIMEOUT_MS = 30_000;
const PNG_MAGIC = Buffer.from([
  0x89, 0x50, 0x4e, 0x47, 0x0d, 0x0a, 0x1a, 0x0a
]);

// Gemini boxes are [ymin, xmin, ymax, xmax], integers normalized 0-1000.
const NormalizedCoordinate = z.number().int().min(0).max(1000);

const VisionElementSchema = z.object({
  label: z.string(),
  box: z.tuple([
    NormalizedCoordinate,
    NormalizedCoordinate,
    NormalizedCoordinate,
    NormalizedCoordinate
  ]),
  confidence: z.number().min(0).max(1)
});

const VisionInspectionSchema = z.object({
  answer: z.string(),
  elements: z.array(VisionElementSchema)
});

export type VisionElement = z.infer<typeof VisionElementSchema>;

export interface PixelBox {
  x: number;
  y: number;
  width: number;
  height: number;
}

export interface GroundedVisionElement extends VisionElement {
  pixelBox?: PixelBox;
  screenPointBox?: PixelBox;
  screenPointCenter?: { x: number; y: number };
}

export interface VisionInspection {
  answer: string;
  elements: GroundedVisionElement[];
  model: string;
  imagePath: string;
}

export interface InspectScreenshotInput {
  imagePath: string;
  question: string;
  pixelWidth?: number;
  pixelHeight?: number;
  scaleFactor?: number;
}

const VISION_SYSTEM_PROMPT = [
  "You analyze macOS UI screenshots. You only describe what is visible; you never decide actions.",
  "Answer the question directly, then list the UI elements that support your answer.",
  "Return bounding boxes as [ymin, xmin, ymax, xmax] with integer values normalized 0-1000.",
  "Confidence must be a number between 0 and 1.",
  "Never return masks. Limit to 25 elements.",
  "If an element appears multiple times, give each occurrence a unique label."
].join(" ");

export function screenshotsRootDirectory() {
  return path.join(
    os.homedir(),
    "Library",
    "Application Support",
    "Rangent",
    "evidence",
    "screenshots"
  );
}

export function assertScreenshotPathReadable(
  imagePath: string,
  screenshotsRoot = screenshotsRootDirectory()
): string {
  if (path.extname(imagePath).toLowerCase() !== ".png") {
    throw new Error(
      `Refusing to inspect ${imagePath}: only .png screenshot evidence may be uploaded`
    );
  }

  const resolvedRoot = fs.realpathSync(screenshotsRoot);
  const resolvedImage = fs.realpathSync(imagePath);
  const rootPrefix = resolvedRoot.endsWith(path.sep)
    ? resolvedRoot
    : `${resolvedRoot}${path.sep}`;

  // Hard upload boundary: only bridge-produced screenshots may leave the machine.
  if (!resolvedImage.startsWith(rootPrefix)) {
    throw new Error(
      `Refusing to inspect ${imagePath}: it resolves outside the Rangent screenshots directory`
    );
  }

  if (path.extname(resolvedImage).toLowerCase() !== ".png") {
    throw new Error(
      `Refusing to inspect ${imagePath}: resolved file is not .png screenshot evidence`
    );
  }

  assertPngMagicBytes(resolvedImage, imagePath);
  return resolvedImage;
}

function assertPngMagicBytes(resolvedImage: string, imagePath: string) {
  const header = Buffer.alloc(PNG_MAGIC.length);
  const file = fs.openSync(resolvedImage, "r");

  try {
    const bytesRead = fs.readSync(file, header, 0, PNG_MAGIC.length, 0);
    if (bytesRead !== PNG_MAGIC.length || !header.equals(PNG_MAGIC)) {
      throw new Error(
        `Refusing to inspect ${imagePath}: file is not a PNG image`
      );
    }
  } finally {
    fs.closeSync(file);
  }
}

export function groundElement(
  element: VisionElement,
  capture: { pixelWidth: number; pixelHeight: number; scaleFactor: number }
): GroundedVisionElement {
  const [yMin, xMin, yMax, xMax] = element.box;
  const top = Math.min(yMin, yMax);
  const bottom = Math.max(yMin, yMax);
  const left = Math.min(xMin, xMax);
  const right = Math.max(xMin, xMax);
  const pixelBox = {
    x: Math.round((left / 1000) * capture.pixelWidth),
    y: Math.round((top / 1000) * capture.pixelHeight),
    width: Math.round(((right - left) / 1000) * capture.pixelWidth),
    height: Math.round(((bottom - top) / 1000) * capture.pixelHeight)
  };
  const screenPointBox = {
    x: Math.round(pixelBox.x / capture.scaleFactor),
    y: Math.round(pixelBox.y / capture.scaleFactor),
    width: Math.round(pixelBox.width / capture.scaleFactor),
    height: Math.round(pixelBox.height / capture.scaleFactor)
  };

  return {
    ...element,
    pixelBox,
    screenPointBox,
    screenPointCenter: {
      x: screenPointBox.x + Math.round(screenPointBox.width / 2),
      y: screenPointBox.y + Math.round(screenPointBox.height / 2)
    }
  };
}

export async function inspectScreenshot(
  input: InspectScreenshotInput,
  screenshotsRoot = screenshotsRootDirectory()
): Promise<VisionInspection> {
  const imagePath = assertScreenshotPathReadable(input.imagePath, screenshotsRoot);

  const imageBytes = await readFile(imagePath);
  const model = resolveVisionModel();
  const { object } = await generateObject({
    model,
    schema: VisionInspectionSchema,
    abortSignal: AbortSignal.timeout(VISION_TIMEOUT_MS),
    system: VISION_SYSTEM_PROMPT,
    messages: [
      {
        role: "user",
        content: [
          { type: "text", text: input.question },
          { type: "image", image: imageBytes, mediaType: "image/png" }
        ]
      }
    ]
  });

  const capture = captureMetadata(input);

  return {
    answer: object.answer,
    elements:
      capture === undefined
        ? object.elements
        : object.elements.map((element) => groundElement(element, capture)),
    model,
    imagePath
  };
}

function captureMetadata(input: InspectScreenshotInput) {
  if (
    input.pixelWidth === undefined ||
    input.pixelWidth <= 0 ||
    input.pixelHeight === undefined ||
    input.pixelHeight <= 0 ||
    input.scaleFactor === undefined ||
    input.scaleFactor <= 0
  ) {
    return undefined;
  }

  return {
    pixelWidth: input.pixelWidth,
    pixelHeight: input.pixelHeight,
    scaleFactor: input.scaleFactor
  };
}

function resolveVisionModel() {
  const override = process.env.RANGENT_VISION_MODEL;
  return override === undefined || override.length === 0
    ? DEFAULT_VISION_MODEL
    : override;
}
