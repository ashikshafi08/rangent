import { afterEach, describe, expect, it } from "vitest";
import { resolveMacCallLeaseId } from "../agent/tools/mac.js";

const originalDefaultLeaseId = process.env.RANGENT_DEFAULT_LEASE_ID;

afterEach(() => {
  if (originalDefaultLeaseId === undefined) {
    delete process.env.RANGENT_DEFAULT_LEASE_ID;
    return;
  }

  process.env.RANGENT_DEFAULT_LEASE_ID = originalDefaultLeaseId;
});

describe("resolveMacCallLeaseId", () => {
  it("uses the explicit lease id before the environment default", () => {
    process.env.RANGENT_DEFAULT_LEASE_ID = "dev-smoke";

    expect(resolveMacCallLeaseId("explicit-lease")).toBe("explicit-lease");
  });

  it("uses the environment default when no explicit lease id is provided", () => {
    process.env.RANGENT_DEFAULT_LEASE_ID = "dev-smoke";

    expect(resolveMacCallLeaseId(undefined)).toBe("dev-smoke");
  });

  it("omits the lease id when neither explicit nor environment default is present", () => {
    delete process.env.RANGENT_DEFAULT_LEASE_ID;

    expect(resolveMacCallLeaseId(undefined)).toBeUndefined();
  });
});
