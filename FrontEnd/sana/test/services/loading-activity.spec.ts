import { describe, expect, it } from "vitest";
import {
  beginLoadingActivity,
  getActiveLoadingCount,
  withLoadingActivity,
} from "../../src/services/api/loading-activity";

describe("loading activity", () => {
  it("tracks overlapping work and completes each activity only once", () => {
    const finishFirst = beginLoadingActivity();
    const finishSecond = beginLoadingActivity();

    expect(getActiveLoadingCount()).toBe(2);

    finishFirst();
    finishFirst();
    expect(getActiveLoadingCount()).toBe(1);

    finishSecond();
    expect(getActiveLoadingCount()).toBe(0);
  });

  it("clears the activity when asynchronous work rejects", async () => {
    await expect(
      withLoadingActivity(async () => {
        throw new Error("Request failed");
      }),
    ).rejects.toThrow("Request failed");

    expect(getActiveLoadingCount()).toBe(0);
  });
});
