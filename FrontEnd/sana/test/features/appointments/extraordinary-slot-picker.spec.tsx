// @vitest-environment jsdom

import { cleanup, fireEvent, render, screen } from "@testing-library/react";
import { afterEach, describe, expect, it, vi } from "vitest";
import ExtraordinarySlotPicker from "@/features/appointments/components/extraordinary-slot-picker";
import type { PsychologistOption } from "@/features/appointments/types/appointment-types";

const psychologist: PsychologistOption = {
  psyId: 7,
  name: "Dra. Laura",
  speciality: "Clínica",
  licenseNumber: 123,
};

describe("extraordinary slot picker", () => {
  afterEach(() => {
    cleanup();
  });

  it("creates a 40-minute extraordinary selection with the chosen psychologist", () => {
    const onSelect = vi.fn();
    render(
      <ExtraordinarySlotPicker
        defaultDate="2099-01-05"
        psychologistOptions={[psychologist]}
        selection={null}
        onSelect={onSelect}
      />,
    );

    fireEvent.change(screen.getByLabelText("Hora de inicio"), {
      target: { value: "14:00" },
    });
    fireEvent.change(screen.getByLabelText("Psicólogo"), {
      target: { value: "7" },
    });
    fireEvent.click(
      screen.getByRole("button", {
        name: "Seleccionar horario extraordinario",
      }),
    );

    expect(onSelect).toHaveBeenLastCalledWith(
      expect.objectContaining({
        psychologistId: 7,
        duration: 40,
        allowExtraordinarySlot: true,
        slot: expect.objectContaining({
          date: "2099-01-05",
          startTime: "14:00:00",
          endTime: "14:40:00",
        }),
      }),
    );
  });

  it("rejects an appointment that would cross midnight", () => {
    const onSelect = vi.fn();
    render(
      <ExtraordinarySlotPicker
        defaultDate="2099-01-05"
        psychologistOptions={[psychologist]}
        selection={null}
        onSelect={onSelect}
      />,
    );

    fireEvent.change(screen.getByLabelText("Hora de inicio"), {
      target: { value: "23:30" },
    });
    fireEvent.change(screen.getByLabelText("Psicólogo"), {
      target: { value: "7" },
    });
    fireEvent.click(
      screen.getByRole("button", {
        name: "Seleccionar horario extraordinario",
      }),
    );

    expect(screen.getByRole("alert").textContent).toContain(
      "no puede cruzar la medianoche",
    );
    expect(
      onSelect.mock.calls.some(
        ([selection]) => selection?.allowExtraordinarySlot === true,
      ),
    ).toBe(false);
  });
});
