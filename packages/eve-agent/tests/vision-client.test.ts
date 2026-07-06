import fs from "node:fs";
import os from "node:os";
import path from "node:path";
import { afterEach, describe, expect, it, vi } from "vitest";

const generateObjectMock = vi.hoisted(() => vi.fn());
vi.mock("ai", () => ({ generateObject: generateObjectMock }));

import {
  DEFAULT_VISION_MODEL,
  assertScreenshotPathReadable,
  groundElement,
  inspectScreenshot,
  screenshotsRootDirectory
} from "../src/vision-client.js";

const PNG_MAGIC = Buffer.from([
  0x89, 0x50, 0x4e, 0x47, 0x0d, 0x0a, 0x1a, 0x0a
]);
const originalVisionModel = process.env.RANGENT_VISION_MODEL;

afterEach(() => {
  if (originalVisionModel === undefined) {
    delete process.env.RANGENT_VISION_MODEL;
    return;
  }

  process.env.RANGENT_VISION_MODEL = originalVisionModel;
});

function pngFixtureBytes(suffix = "fixture") {
  return Buffer.concat([PNG_MAGIC, Buffer.from(suffix)]);
}

function makeScreenshotsRoot() {
  return fs.mkdtempSync(path.join(os.tmpdir(), "rangent-screenshots-"));
}

describe("assertScreenshotPathReadable", () => {
  it("accepts a real PNG that lives inside the screenshots root", () => {
    const root = makeScreenshotsRoot();
    const imagePath = path.join(root, "shot_1.png");
    fs.writeFileSync(imagePath, pngFixtureBytes());

    expect(() => assertScreenshotPathReadable(imagePath, root)).not.toThrow();
  });

  it("rejects paths outside the screenshots root", () => {
    const root = makeScreenshotsRoot();
    const outside = path.join(os.tmpdir(), `rangent-outside-${Date.now()}.png`);
    fs.writeFileSync(outside, pngFixtureBytes());

    expect(() => assertScreenshotPathReadable(outside, root)).toThrow(
      /outside the Rangent screenshots directory/
    );
  });

  it("rejects symlinks that escape the screenshots root", () => {
    const root = makeScreenshotsRoot();
    const outside = path.join(os.tmpdir(), `rangent-secret-${Date.now()}.png`);
    fs.writeFileSync(outside, pngFixtureBytes());
    const link = path.join(root, "shot_link.png");
    fs.symlinkSync(outside, link);

    expect(() => assertScreenshotPathReadable(link, root)).toThrow(
      /outside the Rangent screenshots directory/
    );
  });

  it("rejects symlinks to non-png files inside the screenshots root", () => {
    const root = makeScreenshotsRoot();
    const target = path.join(root, "run_1.jsonl");
    fs.writeFileSync(target, pngFixtureBytes());
    const link = path.join(root, "shot_link.png");
    fs.symlinkSync(target, link);

    expect(() => assertScreenshotPathReadable(link, root)).toThrow(
      /resolved file is not \.png screenshot evidence/
    );
  });

  it("rejects non-png extensions even inside the screenshots root", () => {
    const root = makeScreenshotsRoot();
    const logPath = path.join(root, "run_1.jsonl");
    fs.writeFileSync(logPath, pngFixtureBytes());

    expect(() => assertScreenshotPathReadable(logPath, root)).toThrow(
      /only \.png screenshot evidence/
    );
  });

  it("rejects files with a .png name but non-PNG contents", () => {
    const root = makeScreenshotsRoot();
    const fakePath = path.join(root, "shot_fake.png");
    fs.writeFileSync(fakePath, "not a png at all");

    expect(() => assertScreenshotPathReadable(fakePath, root)).toThrow(
      /not a PNG image/
    );
  });

  it("rejects missing files", () => {
    const root = makeScreenshotsRoot();

    expect(() =>
      assertScreenshotPathReadable(path.join(root, "missing.png"), root)
    ).toThrow();
  });

  it("defaults to the Rangent screenshots evidence directory", () => {
    expect(screenshotsRootDirectory()).toBe(
      path.join(
        os.homedir(),
        "Library",
        "Application Support",
        "Rangent",
        "evidence",
        "screenshots"
      )
    );
  });
});

describe("groundElement", () => {
  it("converts a normalized Gemini box to image pixels and screen points", () => {
    const grounded = groundElement(
      { label: "Save button", box: [100, 250, 200, 500], confidence: 0.9 },
      { pixelWidth: 5120, pixelHeight: 2880, scaleFactor: 2 }
    );

    // Gemini boxes are [ymin, xmin, ymax, xmax] normalized 0-1000.
    expect(grounded.pixelBox).toEqual({
      x: 1280,
      y: 288,
      width: 1280,
      height: 288
    });
    expect(grounded.screenPointBox).toEqual({
      x: 640,
      y: 144,
      width: 640,
      height: 144
    });
    expect(grounded.screenPointCenter).toEqual({ x: 960, y: 216 });
  });

  it("normalizes inverted model boxes before grounding", () => {
    const grounded = groundElement(
      { label: "Save button", box: [200, 500, 100, 250], confidence: 0.9 },
      { pixelWidth: 5120, pixelHeight: 2880, scaleFactor: 2 }
    );

    expect(grounded.pixelBox).toEqual({
      x: 1280,
      y: 288,
      width: 1280,
      height: 288
    });
  });
});

describe("inspectScreenshot", () => {
  afterEach(() => {
    generateObjectMock.mockReset();
  });

  it("sends the PNG bytes and question to the configured Gemini model", async () => {
    const root = makeScreenshotsRoot();
    const imagePath = path.join(root, "shot_1.png");
    const pngBytes = pngFixtureBytes();
    fs.writeFileSync(imagePath, pngBytes);
    generateObjectMock.mockResolvedValue({
      object: { answer: "TextEdit is frontmost", elements: [] }
    });

    const result = await inspectScreenshot(
      { imagePath, question: "What app is visible?" },
      root
    );

    expect(result.answer).toBe("TextEdit is frontmost");
    const call = generateObjectMock.mock.calls[0][0];
    expect(call.model).toBe(DEFAULT_VISION_MODEL);
    const content = call.messages[0].content;
    expect(content[0]).toEqual({ type: "text", text: "What app is visible?" });
    expect(content[1].type).toBe("image");
    expect(content[1].mediaType).toBe("image/png");
    expect(Buffer.from(content[1].image).equals(pngBytes)).toBe(true);
  });

  it("grounds elements to screen points when capture metadata is provided", async () => {
    const root = makeScreenshotsRoot();
    const imagePath = path.join(root, "shot_1.png");
    fs.writeFileSync(imagePath, pngFixtureBytes());
    generateObjectMock.mockResolvedValue({
      object: {
        answer: "found it",
        elements: [
          { label: "Save button", box: [100, 250, 200, 500], confidence: 0.9 }
        ]
      }
    });

    const result = await inspectScreenshot(
      {
        imagePath,
        question: "Where is the Save button?",
        pixelWidth: 5120,
        pixelHeight: 2880,
        scaleFactor: 2
      },
      root
    );

    expect(result.elements[0]?.screenPointCenter).toEqual({ x: 960, y: 216 });
  });

  it("returns the resolved screenshot path after validation", async () => {
    const root = makeScreenshotsRoot();
    const target = path.join(root, "shot_target.png");
    fs.writeFileSync(target, pngFixtureBytes());
    const link = path.join(root, "shot_link.png");
    fs.symlinkSync(target, link);
    generateObjectMock.mockResolvedValue({
      object: { answer: "ok", elements: [] }
    });

    const result = await inspectScreenshot(
      { imagePath: link, question: "What is visible?" },
      root
    );

    expect(result.imagePath).toBe(fs.realpathSync(target));
  });

  it("refuses to upload files from outside the screenshots root", async () => {
    const root = makeScreenshotsRoot();
    const outside = path.join(os.tmpdir(), `rangent-outside-${Date.now()}.png`);
    fs.writeFileSync(outside, pngFixtureBytes());

    await expect(
      inspectScreenshot({ imagePath: outside, question: "?" }, root)
    ).rejects.toThrow(/outside the Rangent screenshots directory/);
    expect(generateObjectMock).not.toHaveBeenCalled();
  });

  it("honors RANGENT_VISION_MODEL", async () => {
    const root = makeScreenshotsRoot();
    const imagePath = path.join(root, "shot_1.png");
    fs.writeFileSync(imagePath, pngFixtureBytes());
    process.env.RANGENT_VISION_MODEL = "google/gemini-3.1-flash-lite";
    generateObjectMock.mockResolvedValue({
      object: { answer: "ok", elements: [] }
    });

    await inspectScreenshot({ imagePath, question: "?" }, root);

    expect(generateObjectMock.mock.calls[0][0].model).toBe(
      "google/gemini-3.1-flash-lite"
    );
  });
});
