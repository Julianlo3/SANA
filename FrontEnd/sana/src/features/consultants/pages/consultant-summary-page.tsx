"use client";

import { Lock } from "lucide-react";
import { formatRelativeDate } from "@/lib/format/date-time";
import ConsultantRecordLayout from "../components/consultant-record-layout";
import { useConsultantRecord } from "../hooks/use-consultant-record";
import { getConsultantForAssistant } from "../services/consultants-service";
import type { ConsultantSummary } from "../types/consultant-types";

/**
 * Defines the props type.
 */
type Props = {
  consultantId: number;
};

/**
 * Renders the assistant-facing consultant summary.
 * Consultation reasons and clinical notes are excluded from `ConsultantSummary`
 * and are never returned by this endpoint.
 * @param props Component properties.
 */
export default function ConsultantSummaryPage({ consultantId }: Props) {
  const { record: consultant, isLoading, loadError } = useConsultantRecord<
    ConsultantSummary
  >(
    consultantId,
    getConsultantForAssistant,
    "No pudimos cargar la ficha. Intenta de nuevo.",
  );

  return (
    <ConsultantRecordLayout
      consultant={consultant}
      isLoading={isLoading}
      loadError={loadError}
      contactDetails={
        consultant && (
          <>
            <div>
              <p className="text-xs font-semibold uppercase tracking-wider text-text-subtle">
                Profesional asignado
              </p>
              <p className="mt-1 text-sm text-text">
                {consultant.assignedPsychologistName ?? "Sin asignar"}
              </p>
            </div>
            <div>
              <p className="text-xs font-semibold uppercase tracking-wider text-text-subtle">
                Última cita
              </p>
              <p className="mt-1 text-sm text-text">
                {consultant.lastAppointmentAt
                  ? formatRelativeDate(consultant.lastAppointmentAt)
                  : "Sin citas registradas"}
              </p>
            </div>
          </>
        )
      }
    >
      {consultant && (
        <>
          <div className="flex items-start gap-2 rounded-2xl border border-dashed border-border bg-surface-muted p-4 text-xs text-text-subtle">
            <Lock size={16} className="mt-0.5 shrink-0" aria-hidden />
            El motivo de consulta y las observaciones de la atención son
            visibles únicamente para el profesional tratante.
          </div>
        </>
      )}
    </ConsultantRecordLayout>
  );
}