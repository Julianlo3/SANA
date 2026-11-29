"use client";

import { useEffect, useState } from "react";
import InlineMessage from "@/components/feedback/inline-message";
import LoadingStatus from "@/components/feedback/loading-status";
import { ApiError } from "@/types/api-types";
import AppointmentInboxCard from "../components/appointment-inbox-card";
import { listAppointments } from "../services/appointments-service";
import type {
  Appointment,
  AppointmentState,
} from "../types/appointment-types";

/**
 * Defines the filter type.
 */
type Filter = AppointmentState | "todas";

/**
 * Defines the filters.
 */
const FILTERS: { value: Filter; label: string }[] = [
  { value: "pendiente", label: "Pendientes" },
  { value: "asignada", label: "Asignadas" },
  { value: "confirmada", label: "Confirmadas" },
  { value: "descartada", label: "Descartadas" },
  { value: "todas", label: "Todas" },
];

/**
 * Renders the assistant's appointment request inbox, ordered newest first.
 * Request cards omit the consultation reason.
 */
export default function AppointmentsInboxPage() {
  const [filter, setFilter] = useState<Filter>("pendiente");
  const [appointments, setAppointments] = useState<Appointment[]>([]);
  const [isLoading, setIsLoading] = useState(true);
  const [loadError, setLoadError] = useState<string | null>(null);

  useEffect(() => {
    const controller = new AbortController();

    listAppointments(filter === "todas" ? undefined : filter, controller.signal)
      .then((result) => setAppointments(result))
      .catch((error: unknown) => {
        if (controller.signal.aborted) return;
        setLoadError(
          error instanceof ApiError
            ? error.message
            : "No pudimos cargar las solicitudes. Intenta de nuevo.",
        );
      })
      .finally(() => {
        if (!controller.signal.aborted) setIsLoading(false);
      });

    return () => controller.abort();
  }, [filter]);

  function changeFilter(next: Filter) {
    if (next === filter) return;
    setFilter(next);
    setIsLoading(true);
    setLoadError(null);
  }

  return (
    <div className="mx-auto max-w-6xl">
      <h1 className="font-display text-3xl font-bold text-primary-dark">
        Solicitudes de cita
      </h1>
      <p className="mt-2 text-sm text-text-muted">
        Revisa las solicitudes que llegan desde el sitio web, asígnalas a un
        psicólogo y confirma la cita.
      </p>

      <div className="mt-6 flex flex-wrap gap-2">
        {FILTERS.map((option) => (
          <button
            key={option.value}
            type="button"
            onClick={() => changeFilter(option.value)}
            aria-pressed={filter === option.value}
            className={`cursor-pointer rounded-full border px-4 py-1.5 text-sm font-semibold transition ${
              filter === option.value
                ? "border-primary bg-primary text-white"
                : "border-border bg-surface text-text-muted hover:border-primary hover:text-primary"
            }`}
          >
            {option.label}
          </button>
        ))}
      </div>

      {loadError && (
        <div className="mt-6">
          <InlineMessage tone="error">{loadError}</InlineMessage>
        </div>
      )}

      {isLoading && (
        <LoadingStatus
          className="mt-8"
          label="Cargando solicitudes…"
          placement="section"
        />
      )}

      {!isLoading && !loadError && (
        <>
          {appointments.length === 0 ? (
            <p className="mt-6 rounded-2xl border border-border bg-surface px-5 py-10 text-center text-sm text-text-subtle">
              No hay solicitudes en este estado.
            </p>
          ) : (
            <div className="mt-6 grid gap-4 sm:grid-cols-2 lg:grid-cols-3">
              {appointments.map((appointment) => (
                <AppointmentInboxCard
                  key={appointment.appId}
                  appointment={appointment}
                  heading="Solicitud"
                  createdAtLabel="Recibida"
                />
              ))}
            </div>
          )}

          {appointments.length > 0 && (
            <p className="mt-4 text-xs text-text-subtle">
              Mostrando {appointments.length}{" "}
              {appointments.length === 1 ? "solicitud" : "solicitudes"}
            </p>
          )}
        </>
      )}
    </div>
  );
}