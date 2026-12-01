"use client";

import { useEffect, useMemo, useState } from "react";
import {
  addMonths,
  eachDayOfInterval,
  endOfMonth,
  endOfWeek,
  format,
  isSameMonth,
  isToday,
  startOfMonth,
  startOfWeek,
  subMonths,
} from "date-fns";
import { es } from "date-fns/locale";
import { ChevronLeft, ChevronRight, Clock3 } from "lucide-react";
import InlineMessage from "@/components/feedback/inline-message";
import { ApiError } from "@/types/api-types";
import {
  formatMinutes,
  summarizeDays,
} from "@/features/schedule/lib/psychologist-calendar";
import { getPsychologistCalendar } from "@/features/schedule/services/psychologist-calendar-service";
import {
  colombiaToday,
  formatSlotTime,
} from "../lib/appointment-format";
import {
  APPOINTMENT_DURATION_MINUTES,
  keepFutureSlotsForDay,
  psychologistsForDay,
  slotsForPsychologist,
} from "../lib/availability-calendar";
import {
  buildSlotDateTime,
  findAvailability,
  findPublicAvailability,
} from "../services/appointments-service";
import type {
  AvailabilitySlot,
  PublicAvailabilitySlot,
} from "../types/appointment-types";

/**
 * Selected appointment slot and psychologist for assignment.
 */
export type SlotSelection = {
  /** Selected availability interval. */
  slot: AvailabilitySlot;
  /** Identifier of the psychologist assigned to the slot. */
  psychologistId: number;
  /** Appointment length in minutes. */
  duration: number;
  /** Marks a secretary-selected slot outside published availability. */
  allowExtraordinarySlot?: boolean;
};

/**
 * Props required by the appointment slot calendar.
 */
type Props = {
  /** Initial calendar date in YYYY-MM-DD format. */
  readonly defaultDate: string;
  /** Current slot and psychologist selection. */
  readonly selection: SlotSelection | null;
  /** Updates or clears the current selection. */
  readonly onSelect: (selection: SlotSelection | null) => void;
  /** Current patient-specific streaks, keyed by psychologist identifier. */
  readonly streakByPsychologistId?: ReadonlyMap<number, number>;
  /** Disables all calendar and selection interactions. */
  readonly disabled?: boolean;
  /** Restricts slot selection and calendar availability to a specific psychologist (e.g. for referrals). */
  readonly restrictedPsychologistId?: number | null;
  /** Name of the restricted psychologist, if any. */
  readonly restrictedPsychologistName?: string | null;
  /** Speciality of the restricted psychologist, if any. */
  readonly restrictedPsychologistSpeciality?: string | null;
};

/**
 * Parses a YYYY-MM-DD value as a local calendar date.
 * @param date Date string.
 * @returns The corresponding local date.
 */
function parseLocalDate(date: string): Date {
  const [year, month, day] = date.split("-").map(Number);
  return new Date(year, month - 1, day);
}

/**
 * Converts an API error into a user-facing message.
 * @param error Caught value.
 * @param fallback Message used for non-API errors.
 * @returns The API message or fallback text.
 */
function apiErrorMessage(error: unknown, fallback: string): string {
  return error instanceof ApiError ? error.message : fallback;
}

/**
 * Checks the slot in future condition.
 * @param slot slot input.
 * @param now now input.
 * @returns Whether the condition is satisfied.
 */
function isSlotInFuture(slot: PublicAvailabilitySlot, now: number): boolean {
  return new Date(buildSlotDateTime(slot.date, slot.startTime)).getTime() >= now;
}

/**
 * Returns the calendar status message for the current month query.
 * @param isLoading Whether the availability request is pending.
 * @param error Request error, if any.
 * @param slotCount Number of available slots returned.
 * @param isRestricted Whether the view is restricted to a target psychologist.
 * @returns The status message, or an empty string when an error is shown.
 */
function getMonthStatusText(
  isLoading: boolean,
  error: string | null,
  slotCount: number,
  isRestricted?: boolean,
): string {
  if (isLoading) return "Cargando disponibilidad…";
  if (error) return "";
  if (slotCount === 0) {
    return isRestricted
      ? "No hay disponibilidad para este psicólogo en este mes."
      : "No hay disponibilidad en este mes.";
  }
  return isRestricted
    ? "Los puntos indican días con disponibilidad de este psicólogo."
    : "Los puntos indican días con horarios disponibles.";
}

/**
 * Describes whose availability the calendar displays.
 * @param psychologistId Restricted psychologist identifier, if any.
 * @param psychologistName Restricted psychologist name, if available.
 * @param speciality Restricted psychologist speciality, if available.
 * @returns The calendar availability description.
 */
function getAvailabilityDescription(
  psychologistId: number | null | undefined,
  psychologistName: string | null | undefined,
  speciality: string | null | undefined,
): string {
  if (!psychologistId) {
    return "El calendario resume los días con disponibilidad general. Al elegir un día podrás ver los psicólogos y sus franjas libres de 40 minutos.";
  }

  const name = psychologistName || "este psicólogo";
  const specialityText = speciality ? ` (${speciality})` : "";
  return `El calendario muestra únicamente la disponibilidad de ${name}${specialityText}. Elige un día para ver sus franjas libres.`;
}

/**
 * Renders the availability calendar and the psychologist/slot assignment flow.
 * When a restricted psychologist is passed, scopes queries and slot selections
 * exclusively to that professional.
 * @param props Calendar date, current selection, selection handler, and optional restrictions.
 * @returns The interactive appointment availability picker.
 */
export default function SlotPicker({
  defaultDate,
  selection,
  onSelect,
  streakByPsychologistId,
  disabled = false,
  restrictedPsychologistId,
  restrictedPsychologistName,
  restrictedPsychologistSpeciality,
}: Props) {
  const today = colombiaToday();
  const [currentMonth, setCurrentMonth] = useState(() =>
    startOfMonth(parseLocalDate(defaultDate)),
  );
  const [monthSlots, setMonthSlots] = useState<PublicAvailabilitySlot[]>([]);
  const [isLoadingMonth, setIsLoadingMonth] = useState(true);
  const [monthError, setMonthError] = useState<string | null>(null);
  const [monthReload, setMonthReload] = useState(0);

  const [selectedDay, setSelectedDay] = useState<string | null>(null);
  const [daySlots, setDaySlots] = useState<AvailabilitySlot[] | null>(null);
  const [isLoadingDay, setIsLoadingDay] = useState(false);
  const [dayError, setDayError] = useState<string | null>(null);
  const [dayReload, setDayReload] = useState(0);
  const [selectedPsychologistId, setSelectedPsychologistId] = useState<
    number | null
  >(restrictedPsychologistId ?? null);

  const calendarDays = useMemo(() => {
    const start = startOfWeek(startOfMonth(currentMonth), { weekStartsOn: 1 });
    const end = endOfWeek(endOfMonth(currentMonth), { weekStartsOn: 1 });
    return eachDayOfInterval({ start, end });
  }, [currentMonth]);

  const availableDays = useMemo(
    () => new Set(monthSlots.map((slot) => slot.date.slice(0, 10))),
    [monthSlots],
  );

  const psychologists = useMemo(
    () => psychologistsForDay(daySlots ?? []),
    [daySlots],
  );

  const effectivePsychologistId =
    restrictedPsychologistId ?? selectedPsychologistId;

  const psychologistSlots = useMemo(
    () =>
      daySlots && effectivePsychologistId !== null
        ? slotsForPsychologist(daySlots, effectivePsychologistId)
        : [],
    [daySlots, effectivePsychologistId],
  );

  useEffect(() => {
    const controller = new AbortController();
    const firstDay = startOfMonth(currentMonth);
    const lastDay = endOfMonth(currentMonth);
    const monthStart = format(firstDay, "yyyy-MM-dd");
    const monthEnd = format(lastDay, "yyyy-MM-dd");

    // When restricted to a specific psychologist (e.g. for referrals),
    // query their individual calendar directly to extract their free days.
    if (restrictedPsychologistId) {
      getPsychologistCalendar(restrictedPsychologistId, controller.signal)
        .then((calendar) => {
          if (controller.signal.aborted) return;
          const summaries = summarizeDays(calendar, firstDay, lastDay);
          const slots: PublicAvailabilitySlot[] = [];
          for (const [day, summary] of summaries.entries()) {
            if (day < monthStart || day > monthEnd || day < today) continue;
            for (const range of summary.free) {
              slots.push({
                date: day,
                startTime: formatMinutes(range.start),
                endTime: formatMinutes(range.end),
              });
            }
          }
          setMonthSlots(slots);
        })
        .catch((error: unknown) => {
          if (controller.signal.aborted) return;
          setMonthSlots([]);
          setMonthError(
            apiErrorMessage(
              error,
              "No pudimos cargar la disponibilidad del psicólogo.",
            ),
          );
        })
        .finally(() => {
          if (!controller.signal.aborted) setIsLoadingMonth(false);
        });

      return () => controller.abort();
    }

    const queries = [
      findPublicAvailability(
        {
          appointmentStart: buildSlotDateTime(monthStart, "00:00"),
          duration: APPOINTMENT_DURATION_MINUTES,
          delayHours: 720,
        },
        controller.signal,
      ),
    ];

    if (lastDay.getDate() - firstDay.getDate() + 1 > 30) {
      queries.push(
        findPublicAvailability(
          {
            appointmentStart: buildSlotDateTime(monthEnd, "00:00"),
            duration: APPOINTMENT_DURATION_MINUTES,
            delayHours: 24,
          },
          controller.signal,
        ),
      );
    }

    Promise.all(queries)
      .then((results) => {
        if (controller.signal.aborted) return;
        const now = Date.now();
        const uniqueSlots = new Map<string, PublicAvailabilitySlot>();

        for (const slot of results.flat()) {
          const day = slot.date.slice(0, 10);
          if (
            day < monthStart ||
            day > monthEnd ||
            day < today ||
            !isSlotInFuture(slot, now)
          ) {
            continue;
          }

          uniqueSlots.set(
            `${day}|${slot.startTime}|${slot.endTime}`,
            { ...slot, date: day },
          );
        }

        setMonthSlots([...uniqueSlots.values()]);
      })
      .catch((error: unknown) => {
        if (controller.signal.aborted) return;
        setMonthSlots([]);
        setMonthError(
          apiErrorMessage(
            error,
            "No pudimos cargar la disponibilidad del calendario.",
          ),
        );
      })
      .finally(() => {
        if (!controller.signal.aborted) setIsLoadingMonth(false);
      });

    return () => controller.abort();
  }, [currentMonth, monthReload, restrictedPsychologistId, today]);

  useEffect(() => {
    if (!selectedDay) return;

    const controller = new AbortController();

    findAvailability(
      {
        appointmentStart:
          selectedDay === today
            ? new Date().toISOString()
            : buildSlotDateTime(selectedDay, "00:00"),
        duration: APPOINTMENT_DURATION_MINUTES,
        delayHours: 24,
        psychologistIds: restrictedPsychologistId
          ? [restrictedPsychologistId]
          : undefined,
      },
      controller.signal,
    )
      .then((result) => {
        if (controller.signal.aborted) return;
        const slots = keepFutureSlotsForDay(result, selectedDay);
        setDaySlots(slots);
        if (restrictedPsychologistId) {
          setSelectedPsychologistId(restrictedPsychologistId);
        }
      })
      .catch((error: unknown) => {
        if (controller.signal.aborted) return;
        setDaySlots([]);
        setDayError(
          apiErrorMessage(
            error,
            "No pudimos cargar los psicólogos disponibles para este día.",
          ),
        );
      })
      .finally(() => {
        if (!controller.signal.aborted) setIsLoadingDay(false);
      });

    return () => controller.abort();
  }, [dayReload, restrictedPsychologistId, selectedDay, today]);

  /**
   * Selects an available date and starts its psychologist lookup.
   * @param day Date selected in the calendar.
   * @returns Nothing.
   */
  function selectDay(day: Date) {
    const key = format(day, "yyyy-MM-dd");
    if (disabled || isLoadingMonth || !availableDays.has(key)) return;
    setSelectedDay(key);
    setSelectedPsychologistId(restrictedPsychologistId ?? null);
    setDaySlots(null);
    setDayError(null);
    setIsLoadingDay(true);
    onSelect(null);
  }

  /**
   * Selects a psychologist and clears a slot from another psychologist.
   * @param id Selected psychologist identifier.
   * @returns Nothing.
   */
  function selectPsychologist(id: number) {
    if (disabled || restrictedPsychologistId) return;
    setSelectedPsychologistId(id);
    if (selection?.psychologistId !== id) onSelect(null);
  }

  /**
   * Changes the visible month and clears the previous date selection.
   * @param month New month to display.
   * @returns Nothing.
   */
  function changeMonth(month: Date) {
    if (disabled) return;
    setIsLoadingMonth(true);
    setMonthError(null);
    setMonthSlots([]);
    setSelectedDay(null);
    setSelectedPsychologistId(restrictedPsychologistId ?? null);
    setDaySlots(null);
    setDayError(null);
    setIsLoadingDay(false);
    onSelect(null);
    setCurrentMonth(startOfMonth(month));
  }

  /**
   * Retries the availability request for the visible month.
   * @returns Nothing.
   */
  function retryMonth() {
    setIsLoadingMonth(true);
    setMonthError(null);
    setMonthSlots([]);
    setSelectedDay(null);
    setSelectedPsychologistId(restrictedPsychologistId ?? null);
    setDaySlots(null);
    setDayError(null);
    setIsLoadingDay(false);
    onSelect(null);
    setMonthReload((value) => value + 1);
  }

  return (
    <div className="space-y-5">
      <p className="text-xs text-text-subtle">
        {getAvailabilityDescription(
          restrictedPsychologistId,
          restrictedPsychologistName,
          restrictedPsychologistSpeciality,
        )}
      </p>

      <section
        aria-label="Calendario de disponibilidad"
        className="mx-auto max-w-md rounded-xl border border-border bg-surface p-4"
      >
        <div className="mb-3 flex items-center justify-between">
          <button
            type="button"
            onClick={() => changeMonth(subMonths(currentMonth, 1))}
            disabled={
              disabled ||
              format(currentMonth, "yyyy-MM") <=
                format(startOfMonth(parseLocalDate(today)), "yyyy-MM")
            }
            aria-label="Mes anterior"
            className="rounded-lg p-2 text-text-muted transition hover:bg-surface-muted hover:text-primary disabled:cursor-not-allowed disabled:opacity-30"
          >
            <ChevronLeft size={18} aria-hidden />
          </button>
          <h3 className="text-sm font-semibold capitalize text-text">
            {format(currentMonth, "MMMM yyyy", { locale: es })}
          </h3>
          <button
            type="button"
            onClick={() => changeMonth(addMonths(currentMonth, 1))}
            disabled={disabled}
            aria-label="Mes siguiente"
            className="rounded-lg p-2 text-text-muted transition hover:bg-surface-muted hover:text-primary disabled:cursor-not-allowed disabled:opacity-30"
          >
            <ChevronRight size={18} aria-hidden />
          </button>
        </div>

        <div className="grid grid-cols-7 text-center">
          {["Lu", "Ma", "Mi", "Ju", "Vi", "Sa", "Do"].map((weekday) => (
            <span
              key={weekday}
              className="pb-2 text-xs font-semibold text-text-subtle"
            >
              {weekday}
            </span>
          ))}

          {calendarDays.map((day) => {
            const key = format(day, "yyyy-MM-dd");
            const inMonth = isSameMonth(day, currentMonth);
            const hasAvailability = availableDays.has(key);
            const selected = selectedDay === key;
            const isPast = key < today;

            return (
              <button
                key={key}
                type="button"
                disabled={
                  disabled ||
                  !inMonth ||
                  isPast ||
                  !hasAvailability ||
                  isLoadingMonth ||
                  Boolean(monthError)
                }
                onClick={() => selectDay(day)}
                aria-pressed={selected}
                aria-label={
                  hasAvailability
                    ? `Disponibilidad el ${format(day, "d 'de' MMMM", { locale: es })}`
                    : format(day, "d 'de' MMMM", { locale: es })
                }
                className={[
                  "relative mx-auto flex h-10 w-10 items-center justify-center rounded-full text-sm transition",
                  !inMonth && "invisible",
                  inMonth &&
                    !hasAvailability &&
                    "cursor-not-allowed text-text-subtle opacity-40",
                  inMonth &&
                    hasAvailability &&
                    !selected &&
                    "cursor-pointer font-medium text-primary hover:bg-primary/10",
                  selected && "bg-primary font-semibold text-white shadow-sm",
                  isToday(day) && !selected && "ring-1 ring-primary/50",
                ]
                  .filter(Boolean)
                  .join(" ")}
              >
                {format(day, "d")}
                {hasAvailability && !selected && (
                  <span className="absolute bottom-1 left-1/2 h-1 w-1 -translate-x-1/2 rounded-full bg-primary" />
                )}
              </button>
            );
          })}
        </div>

        <output
          aria-live="polite"
          className="mt-3 block min-h-5 text-center text-xs text-text-subtle"
        >
          {getMonthStatusText(
            isLoadingMonth,
            monthError,
            monthSlots.length,
            Boolean(restrictedPsychologistId),
          )}
        </output>
      </section>

      {monthError && (
        <InlineMessage tone="error">
          <span>{monthError} </span>
          <button
            type="button"
            onClick={retryMonth}
            className="font-semibold underline"
          >
            Reintentar
          </button>
        </InlineMessage>
      )}

      {selectedDay && (
        <section className="space-y-3">
          <h3 className="flex items-center gap-2 text-sm font-semibold capitalize text-text">
            <Clock3 size={16} aria-hidden />
            {format(parseLocalDate(selectedDay), "EEEE d 'de' MMMM", {
              locale: es,
            })}
          </h3>

          {isLoadingDay && (
            <output aria-live="polite" className="text-sm text-text-muted">
              Buscando horarios disponibles…
            </output>
          )}

          {dayError && (
            <InlineMessage tone="error">
              <span>{dayError} </span>
              <button
                type="button"
                onClick={() => {
                  setIsLoadingDay(true);
                  setDayError(null);
                  setDayReload((value) => value + 1);
                }}
                className="font-semibold underline"
              >
                Reintentar
              </button>
            </InlineMessage>
          )}

          {!isLoadingDay && !dayError && daySlots?.length === 0 && (
            <output
              aria-live="polite"
              className="rounded-xl border border-border bg-surface-muted px-4 py-3 text-sm text-text-muted"
            >
              {restrictedPsychologistName ?? "Este psicólogo"} ya no tiene horarios disponibles para este día. Elige otra fecha.
            </output>
          )}

          {daySlots && daySlots.length > 0 && (
            <div className="space-y-4">
              <div>
                <p className="mb-2 text-xs font-semibold uppercase tracking-wide text-text-muted">
                  {restrictedPsychologistId
                    ? "Psicólogo objetivo de la remisión"
                    : "Psicólogos disponibles"}
                </p>

                {restrictedPsychologistId ? (
                  <div className="inline-flex items-center gap-2 rounded-xl border border-primary bg-primary px-4 py-2.5 text-left text-sm text-white shadow-sm">
                    <span className="font-semibold">
                      {restrictedPsychologistName || psychologists[0]?.name || "Psicólogo asignado"}
                    </span>
                    {(restrictedPsychologistSpeciality || psychologists[0]?.speciality) && (
                      <span className="text-xs text-white/80">
                        · {restrictedPsychologistSpeciality || psychologists[0]?.speciality}
                      </span>
                    )}
                  </div>
                ) : (
                  <div className="flex flex-wrap gap-2">
                    {psychologists.map((psychologist) => {
                      const selected = selectedPsychologistId === psychologist.id;

                      return (
                        <button
                          key={psychologist.id}
                          type="button"
                          disabled={disabled}
                          aria-pressed={selected}
                          onClick={() => selectPsychologist(psychologist.id)}
                          className={`rounded-full border px-4 py-2 text-left text-sm transition disabled:cursor-not-allowed ${
                            selected
                              ? "border-primary bg-primary text-white"
                              : "border-border bg-surface text-text hover:border-primary hover:text-primary"
                          }`}
                        >
                          <span className="font-semibold">{psychologist.name}</span>{" "}
                          {psychologist.speciality && (
                            <span className="ml-1 text-xs opacity-80">
                              · {psychologist.speciality}
                            </span>
                          )}
                          {streakByPsychologistId?.has(psychologist.id) && (
                            <span className="ml-1 text-xs opacity-80">
                              · racha{" "}
                              {streakByPsychologistId.get(psychologist.id)}
                            </span>
                          )}
                        </button>
                      );
                    })}
                  </div>
                )}
              </div>

              {effectivePsychologistId !== null && (
                <div>
                  <p className="mb-2 text-xs font-semibold uppercase tracking-wide text-text-muted">
                    Horarios disponibles · 40 minutos
                  </p>
                  {psychologistSlots.length > 0 ? (
                    <div className="flex flex-wrap gap-2">
                      {psychologistSlots.map((slot) => {
                        const selected =
                          selection?.psychologistId === effectivePsychologistId &&
                          selection.slot.date === slot.date &&
                          selection.slot.startTime === slot.startTime;

                        return (
                          <button
                            key={`${slot.date}|${slot.startTime}`}
                            type="button"
                            disabled={disabled}
                            aria-pressed={selected}
                            onClick={() =>
                              onSelect({
                                slot,
                                psychologistId: effectivePsychologistId,
                                duration: APPOINTMENT_DURATION_MINUTES,
                              })
                            }
                            className={`rounded-lg border px-4 py-2 text-sm font-semibold transition disabled:cursor-not-allowed ${
                              selected
                                ? "border-primary bg-primary text-white"
                                : "border-border bg-surface text-text hover:border-primary hover:text-primary"
                            }`}
                          >
                            {formatSlotTime(slot.startTime)} –{" "}
                            {formatSlotTime(slot.endTime)}
                          </button>
                        );
                      })}
                    </div>
                  ) : (
                    <p className="text-sm text-text-muted">
                      {restrictedPsychologistName ?? "Este psicólogo"} ya no tiene horarios disponibles para el
                      día elegido.
                    </p>
                  )}
                </div>
              )}
            </div>
          )}
        </section>
      )}
    </div>
  );
}
