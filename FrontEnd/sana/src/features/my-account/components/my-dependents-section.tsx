"use client";

import { useState } from "react";
import { CalendarPlus, UserRoundPlus, UsersRound } from "lucide-react";
import Button from "@/components/ui/button";
import InlineMessage from "@/components/feedback/inline-message";
import LoadingStatus from "@/components/feedback/loading-status";
import { openDependentCarePackage } from "@/features/care-packages/lib/dependent-package-navigation";
import NewDependentRequestDialog from "./new-dependent-request-dialog";
import { useMyDependents } from "../hooks/use-my-dependents";
import { useOwnProfile } from "../hooks/use-own-profile";
import { getDependentBlockingMessage } from "../hooks/use-dependent-appointment-request";
import { MY_REQUESTS_UPDATED_EVENT } from "../lib/my-requests-events";
import type { DependentRequestMode } from "../hooks/use-dependent-appointment-request";

/** State for the dependent request dialog */
type DialogState = {
  mode: DependentRequestMode;
  dependentId: number | null;
};

/**
 * Renders the section for managing dependents and their appointment requests.
 * @returns JSX element with the dependents management interface.
 */
export default function MyDependentsSection() {
  const dependentsState = useMyDependents();
  const profile = useOwnProfile();
  const [dialog, setDialog] = useState<DialogState | null>(null);

  function openDialog(mode: DependentRequestMode, dependentId: number | null) {
    setDialog({ mode, dependentId });
  }

  function handleCreated() {
    dependentsState.reload();
    window.dispatchEvent(new Event(MY_REQUESTS_UPDATED_EVENT));
    setDialog(null);
  }

  function handleOpenDependentPackage(
    dependentId: number,
    dependentName: string,
    bookingMode: "active" | "follow-up",
  ) {
    openDependentCarePackage({ dependentId, dependentName, bookingMode });
    setDialog(null);
  }

  return (
    <>
      <section
        id="mis-dependientes"
        aria-labelledby="my-dependents-heading"
        className="scroll-mt-6 rounded-3xl border border-border bg-surface p-5 shadow-sm sm:p-7"
      >
        <header className="flex flex-col gap-4 sm:flex-row sm:items-center sm:justify-between">
          <div className="flex items-start gap-3">
            <span className="flex h-10 w-10 shrink-0 items-center justify-center rounded-xl bg-primary-soft text-primary-dark">
              <UsersRound size={20} aria-hidden />
            </span>
            <div>
              <h2
                id="my-dependents-heading"
                className="font-display text-2xl font-bold text-primary-dark"
              >
                Mis dependientes
              </h2>
              <p className="mt-1 text-sm leading-relaxed text-text-muted">
                Administra dependientes y solicita sus valoraciones según su
                elegibilidad.
              </p>
            </div>
          </div>
          <div className="flex flex-wrap gap-2">
            <Button
              variant="brand-outline"
              onClick={() =>
                openDialog(
                  "existing",
                  dependentsState.dependents[0]?.depId ?? null,
                )
              }
            >
              <CalendarPlus size={16} aria-hidden />
              Solicitar valoración
            </Button>
            <Button
              variant="brand-primary"
              onClick={() => openDialog("new", null)}
            >
              <UserRoundPlus size={16} aria-hidden />
              Agregar dependiente
            </Button>
          </div>
        </header>

        {dependentsState.isLoading && (
          <LoadingStatus
            className="mt-5"
            label="Cargando dependientes…"
            placement="section"
          />
        )}
        {dependentsState.loadError && (
          <div className="mt-5 flex flex-wrap items-center gap-3">
            <InlineMessage tone="error">
              {dependentsState.loadError}
            </InlineMessage>
            <Button
              variant="secondary"
              onClick={dependentsState.reload}
              disabled={dependentsState.isLoading}
            >
              Reintentar
            </Button>
          </div>
        )}
        {!dependentsState.isLoading &&
          !dependentsState.loadError &&
          dependentsState.dependents.length === 0 && (
            <p className="mt-5 rounded-2xl border border-dashed border-border bg-surface px-5 py-8 text-center text-sm text-text-subtle">
              Aún no has registrado dependientes.
            </p>
          )}
        {dependentsState.dependents.length > 0 && (
          <ul className="mt-5 grid gap-3 md:grid-cols-2">
            {dependentsState.dependents.map((dependent) => {
              const restriction = getDependentBlockingMessage(dependent);
              const blockingReason = dependent.eligibility.blockingReason;
              let actionLabel = "Ver estado";
              if (blockingReason === "ACTIVE_CARE_PACKAGE_EXISTS") {
                actionLabel = "Agendar citas";
              } else if (
                blockingReason ===
                "FOLLOW_UP_VALUATION_REQUIRED_WITH_TREATING_PSYCHOLOGIST"
              ) {
                actionLabel = "Agendar continuidad";
              } else if (dependent.eligibility.canRequestValuation) {
                actionLabel = "Solicitar valoración";
              }

              return (
                <li
                  key={dependent.depId}
                  className="rounded-2xl border border-border bg-surface-muted/50 p-4"
                >
                  <div className="flex flex-col gap-3 sm:flex-row sm:items-start sm:justify-between">
                    <div className="min-w-0">
                      <h3 className="font-semibold text-text">
                        {dependent.name}
                      </h3>
                      <p className="mt-1 text-xs text-text-muted">
                        {dependent.relationshipDescription ??
                          "Parentesco no especificado"}
                        {" · "}
                        Nacimiento: {dependent.birthdate.slice(0, 10)}
                      </p>
                      <p
                        className={`mt-2 text-xs ${
                          restriction ? "text-text-muted" : "font-semibold text-success"
                        }`}
                      >
                        {restriction ?? "Puede solicitar una valoración"}
                      </p>
                    </div>
                    <Button
                      variant="brand-outline"
                      onClick={() => {
                        if (blockingReason === "ACTIVE_CARE_PACKAGE_EXISTS") {
                          handleOpenDependentPackage(
                            dependent.depId,
                            dependent.name,
                            "active",
                          );
                        } else if (
                          blockingReason ===
                          "FOLLOW_UP_VALUATION_REQUIRED_WITH_TREATING_PSYCHOLOGIST"
                        ) {
                          handleOpenDependentPackage(
                            dependent.depId,
                            dependent.name,
                            "follow-up",
                          );
                        } else {
                          openDialog("existing", dependent.depId);
                        }
                      }}
                    >
                      {actionLabel}
                    </Button>
                  </div>
                </li>
              );
            })}
          </ul>
        )}
      </section>

      {dialog && (
        <NewDependentRequestDialog
          profile={profile.profile}
          profileIsLoading={profile.isLoading}
          profileLoadError={profile.loadError}
          dependents={dependentsState.dependents}
          isDependentsLoading={dependentsState.isLoading}
          dependentsLoadError={dependentsState.loadError}
          reloadDependents={dependentsState.reload}
          initialMode={dialog.mode}
          initialDependentId={dialog.dependentId}
          onDependentRegistered={dependentsState.reload}
          onCreated={handleCreated}
          onOpenFollowUpPackage={(dependentId, dependentName) =>
            handleOpenDependentPackage(
              dependentId,
              dependentName,
              "follow-up",
            )
          }
          onClose={() => setDialog(null)}
        />
      )}
    </>
  );
}
