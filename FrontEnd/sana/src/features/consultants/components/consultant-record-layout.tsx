import type { ReactNode } from "react";
import Link from "next/link";
import { ArrowLeft } from "lucide-react";
import InlineMessage from "@/components/feedback/inline-message";
import LoadingStatus from "@/components/feedback/loading-status";
import ConsultantHeader from "./consultant-header";
import type { ConsultantSummary } from "../types/consultant-types";

type Props = {
  readonly consultant: ConsultantSummary | null;
  readonly isLoading: boolean;
  readonly loadError: string | null;
  readonly contactDetails?: ReactNode;
  readonly children?: ReactNode;
};

/** Provides the shared shell for role-specific consultant record pages. */
export default function ConsultantRecordLayout({
  consultant,
  isLoading,
  loadError,
  contactDetails,
  children,
}: Props) {
  return (
    <div className="mx-auto max-w-3xl">
      <Link
        href="/consultantes"
        className="inline-flex items-center gap-2 text-sm text-text-muted transition hover:text-primary"
      >
        <ArrowLeft size={16} aria-hidden />
        Volver al listado
      </Link>

      {isLoading && (
        <LoadingStatus
          className="mt-8"
          label="Cargando ficha…"
          placement="section"
        />
      )}

      {loadError && (
        <div className="mt-8">
          <InlineMessage tone="error">{loadError}</InlineMessage>
        </div>
      )}

      {consultant && (
        <div className="mt-6 space-y-6">
          <ConsultantHeader
            fullName={consultant.fullName}
            identityDocument={consultant.identityDocument}
          />

          <div className="grid gap-4 rounded-2xl border border-border bg-surface p-6 sm:grid-cols-2">
            <div>
              <p className="text-xs font-semibold uppercase tracking-wider text-text-subtle">
                Correo
              </p>
              <p className="mt-1 text-sm text-text">{consultant.email}</p>
            </div>
            <div>
              <p className="text-xs font-semibold uppercase tracking-wider text-text-subtle">
                Teléfono
              </p>
              <p className="mt-1 text-sm text-text">{consultant.phone}</p>
            </div>
            {contactDetails}
          </div>

          {children}
        </div>
      )}
    </div>
  );
}
