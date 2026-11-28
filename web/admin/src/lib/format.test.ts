import { describe, expect, it } from "vitest";
import { formatDateTime, formatDuration, formatPercent, shortID } from "./format";

describe("format helpers", () => {
  it("formats operational values for the admin UI", () => {
    expect(formatPercent(0.987)).toBe("98.7%");
    expect(formatDuration(0)).toBe("<1 ms");
    expect(formatDuration(1250)).toBe("1.25 s");
    expect(shortID("task_12345678901234567890")).toBe("task_123…7890");
    expect(formatDateTime(null)).toBe("—");
  });
});
