"use client";

import LoadState from "@/components/feedback/load-state";
import FilterChips from "@/components/ui/filter-chips";
import MyAppointmentCard from "../components/my-appointment-card";
import { useMyAppointments } from "../hooks/use-my-appointments";
import type { MyAppointmentState } from "../types/my-appointments-types";

/**
 * Defines the filters.
 */
const FILTERS: { value: MyAppointmentState; label: string }[] = [
  { value: "confirmada", label: "Próximas" },
  { value: "realizada", label: "Realizadas" },
  { value: "cancelada", label: "Canceladas" },
  { value: "no_asistio", label: "No asistieron" },
];

/**
 * Defines the empty text.
 */
const EMPTY_TEXT: Record<MyAppointmentState, string> = {
  confirmada: "No tienes citas confirmadas por atender.",
  realizada: "Todavía no has realizado citas.",
  cancelada: "No tienes citas canceladas.",
  no_asistio: "No tienes citas registradas como inasistencia.",
};

/** Renders psychologist appointments as cards with direct access to care records. */
export default function MyAppointmentsPage() {
  const { filter, changeFilter, appointments, isLoading, loadError, reload } =
    useMyAppointments();

  const isReady = !isLoading && !loadError;

  return (
    <div className="mx-auto max-w-6xl">
      <h1 className="font-display text-3xl font-bold text-primary-dark">
        Mis citas
      </h1>
      <p className="mt-2 text-sm text-text-muted">
        Revisa las citas que tienes asignadas y registra la atención cuando las
        realices.
      </p>

      <div className="mt-6">
        <FilterChips options={FILTERS} value={filter} onChange={changeFilter} />
      </div>

      <LoadState
        isLoading={isLoading}
        error={loadError}
        loadingText="Cargando tus citas…"
      />

      {isReady && appointments.length === 0 && (
        <p className="mt-6 rounded-2xl border border-border bg-surface px-5 py-10 text-center text-sm text-text-subtle">
          {EMPTY_TEXT[filter]}
        </p>
      )}

      {isReady && appointments.length > 0 && (
        <div className="mt-6 grid gap-4 sm:grid-cols-2 lg:grid-cols-3">
          {appointments.map((appointment) => (
            <MyAppointmentCard
              key={appointment.appId}
              appointment={appointment}
              onNoShowComplete={reload}
            />
          ))}
        </div>
      )}
    </div>
  );
}