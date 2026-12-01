"use client";

import { useState } from "react";
import InlineMessage from "@/components/feedback/inline-message";
import Button from "@/components/ui/button";
import { APPOINTMENT_DURATION_MINUTES } from "../lib/availability-calendar";
import { colombiaToday } from "../lib/appointment-format";
import { buildSlotDateTime } from "../services/appointments-service";
import type { PsychologistOption } from "../types/appointment-types";
import type { SlotSelection } from "./slot-picker";

type Props = {
  readonly defaultDate: string;
  readonly psychologistOptions: readonly PsychologistOption[];
  readonly restrictedPsychologistId?: number | null;
  readonly restrictedPsychologistName?: string | null;
  readonly restrictedPsychologistRole?: string;
  readonly selection: SlotSelection | null;
  readonly onSelect: (selection: SlotSelection | null) => void;
  readonly disabled?: boolean;
};

function getEndTime(startTime: string): string | null {
  const [hours, minutes] = startTime.split(":").map(Number);
  if (
    !Number.isInteger(hours) ||
    !Number.isInteger(minutes) ||
    hours < 0 ||
    hours > 23 ||
    minutes < 0 ||
    minutes > 59
  ) {
    return null;
  }

  const endMinutes = hours * 60 + minutes + APPOINTMENT_DURATION_MINUTES;
  if (endMinutes >= 24 * 60) return null;

  const endHours = Math.floor(endMinutes / 60);
  const endMinute = endMinutes % 60;
  return `${String(endHours).padStart(2, "0")}:${String(endMinute).padStart(2, "0")}:00`;
}

export default function ExtraordinarySlotPicker({
  defaultDate,
  psychologistOptions,
  restrictedPsychologistId,
  restrictedPsychologistName,
  restrictedPsychologistRole = "psicólogo",
  selection,
  onSelect,
  disabled = false,
}: Props) {
  const [date, setDate] = useState(defaultDate);
  const [startTime, setStartTime] = useState("");
  const [psychologistId, setPsychologistId] = useState(
    restrictedPsychologistId ? String(restrictedPsychologistId) : "",
  );
  const [validationError, setValidationError] = useState<string | null>(null);

  const eligiblePsychologists = restrictedPsychologistId
    ? psychologistOptions.filter(
        (psychologist) => psychologist.psyId === restrictedPsychologistId,
      )
    : psychologistOptions;

  function clearSelection() {
    onSelect(null);
    setValidationError(null);
  }

  function selectExtraordinarySlot() {
    const endTime = getEndTime(startTime);
    const psychologist = eligiblePsychologists.find(
      (option) => option.psyId === Number(psychologistId),
    );

    if (!date || !startTime || !psychologist || !endTime) {
      setValidationError(
        !endTime && startTime
          ? "La cita de 40 minutos no puede cruzar la medianoche."
          : "Completa la fecha, la hora y el psicólogo para continuar.",
      );
      return;
    }

    const appDate = buildSlotDateTime(date, startTime);
    if (!Number.isFinite(Date.parse(appDate)) || Date.parse(appDate) <= Date.now()) {
      setValidationError("La fecha y hora deben ser futuras en hora de Colombia.");
      return;
    }

    setValidationError(null);
    onSelect({
      slot: {
        date,
        startTime: `${startTime}:00`,
        endTime,
        psychologists: [
          {
            id: psychologist.psyId,
            name: psychologist.name,
            speciality: psychologist.speciality,
          },
        ],
      },
      psychologistId: psychologist.psyId,
      duration: APPOINTMENT_DURATION_MINUTES,
      allowExtraordinarySlot: true,
    });
  }

  const selectedPsychologist = selection?.slot.psychologists.find(
    (psychologist) => psychologist.id === selection.psychologistId,
  );

  return (
    <div className="space-y-4 rounded-xl border border-highlight/50 bg-highlight/10 p-4">
      <p className="text-sm text-text-muted">
        Usa esta opción solo para un horario extraordinario acordado. La cita
        durará {APPOINTMENT_DURATION_MINUTES} minutos; el sistema validará que
        no se cruce con otra ocupación.
      </p>

      <div className="grid gap-4 sm:grid-cols-3">
        <label className="block">
          <span className="text-sm font-medium text-text">Fecha</span>
          <input
            type="date"
            min={colombiaToday()}
            value={date}
            onChange={(event) => {
              setDate(event.target.value);
              clearSelection();
            }}
            disabled={disabled}
            className="mt-2 w-full rounded-xl border border-border bg-surface px-3 py-2.5 text-sm text-text focus:outline-none focus:ring-2 focus:ring-primary/40"
          />
        </label>

        <label className="block">
          <span className="text-sm font-medium text-text">Hora de inicio</span>
          <input
            type="time"
            value={startTime}
            onChange={(event) => {
              setStartTime(event.target.value);
              clearSelection();
            }}
            disabled={disabled}
            className="mt-2 w-full rounded-xl border border-border bg-surface px-3 py-2.5 text-sm text-text focus:outline-none focus:ring-2 focus:ring-primary/40"
          />
        </label>

        {restrictedPsychologistId ? (
          <div className="rounded-xl bg-surface px-3 py-2.5 text-sm text-text">
            <span className="block text-xs font-medium text-text-muted">
              {restrictedPsychologistRole}
            </span>
            <span className="mt-1 block font-semibold">
              {restrictedPsychologistName ??
                eligiblePsychologists[0]?.name ??
                "No disponible"}
            </span>
          </div>
        ) : (
          <label className="block">
            <span className="text-sm font-medium text-text">Psicólogo</span>
            <select
              value={psychologistId}
              onChange={(event) => {
                setPsychologistId(event.target.value);
                clearSelection();
              }}
              disabled={disabled || eligiblePsychologists.length === 0}
              className="mt-2 w-full rounded-xl border border-border bg-surface px-3 py-2.5 text-sm text-text focus:outline-none focus:ring-2 focus:ring-primary/40"
            >
              <option value="">Selecciona un psicólogo</option>
              {eligiblePsychologists.map((psychologist) => (
                <option key={psychologist.psyId} value={psychologist.psyId}>
                  {psychologist.name}
                </option>
              ))}
            </select>
          </label>
        )}
      </div>

      {eligiblePsychologists.length === 0 && (
        <InlineMessage tone="error">
          {restrictedPsychologistId
            ? `El ${restrictedPsychologistRole} no está disponible para asignación.`
            : "No hay psicólogos activos disponibles para asignar."}
        </InlineMessage>
      )}
      {validationError && (
        <p role="alert" className="text-sm text-danger">
          {validationError}
        </p>
      )}
      {selection?.allowExtraordinarySlot && (
        <p className="rounded-lg bg-surface px-3 py-2 text-sm text-text">
          Franja seleccionada: {selection.slot.date} ·{" "}
          {selection.slot.startTime.slice(0, 5)}–{selection.slot.endTime.slice(0, 5)}{" "}
          con {selectedPsychologist?.name ?? "el psicólogo"}.
        </p>
      )}
      <Button
        variant="secondary"
        onClick={selectExtraordinarySlot}
        disabled={disabled || eligiblePsychologists.length === 0}
      >
        Seleccionar horario extraordinario
      </Button>
    </div>
  );
}
