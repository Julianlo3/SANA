import { describe, expect, it } from "vitest";
import {
  dayStatus,
  summarizeDays,
} from "../../../src/features/schedule/lib/psychologist-calendar";
import type { PsychologistCalendar } from "../../../src/features/schedule/types/psychologist-calendar-types";

describe("summarizeDays", () => {
  it("keeps availability when a free interval is exactly 40 minutes", () => {
    const calendar: PsychologistCalendar = {
      availability: [
        {
          id: 1,
          date: "2026-07-14",
          startTime: "09:00:00",
          endTime: "09:40:00",
          appointmentId: null,
        },
        {
          id: 2,
          date: "2026-07-15",
          startTime: "09:00:00",
          endTime: "09:39:00",
          appointmentId: null,
        },
      ],
      occupancy: [],
      recurring: [],
    };

    const days = summarizeDays(
      calendar,
      new Date(2026, 6, 14),
      new Date(2026, 6, 15),
    );

    expect(days.get("2026-07-14")?.free).toEqual([
      { start: 540, end: 580 },
    ]);
    expect(days.get("2026-07-15")?.free).toEqual([]);
  });

  it("expands recurring availability in range and merges overlapping blocks", () => {
    const calendar: PsychologistCalendar = {
      availability: [
        {
          id: 1,
          date: "2026-07-14",
          startTime: "12:00:00",
          endTime: "14:00:00",
          appointmentId: null,
        },
      ],
      occupancy: [
        {
          id: 2,
          date: "2026-07-14",
          startTime: "10:00:00",
          endTime: "11:00:00",
          sourceType: "appointment",
          appointmentId: 3,
        },
      ],
      recurring: [
        {
          id: 4,
          dayOfWeek: 2,
          startTime: "09:00:00",
          endTime: "13:00:00",
          validFrom: "2026-07-14",
          validUntil: "2026-07-21",
          active: true,
        },
      ],
    };

    const days = summarizeDays(
      calendar,
      new Date(2026, 6, 14),
      new Date(2026, 6, 21),
    );

    expect([...days.keys()]).toEqual(["2026-07-14", "2026-07-21"]);
    expect(days.get("2026-07-14")?.blocks).toEqual([
      { start: 540, end: 840 },
    ]);
    expect(days.get("2026-07-14")?.free).toEqual([
      { start: 540, end: 600 },
      { start: 660, end: 840 },
    ]);
    expect(dayStatus(days.get("2026-07-21"))).toBe("free");
  });
});
