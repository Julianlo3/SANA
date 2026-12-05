"use client";

import { useSearchParams } from "next/navigation";
import Link from "next/link";
import { ArrowLeft, CheckCircle2, UserRound } from "lucide-react";
import PublicHeader from "@/components/navigation/public-header";
import PublicFooter from "@/components/navigation/public-footer";
import { REQUEST_CONTENT } from "@/content/consultation-request";

/**
 * Defines the success.
 */
const { success } = REQUEST_CONTENT;

/** Formats the booked slot date in Colombia time. */
const SLOT_DATE_FORMAT = new Intl.DateTimeFormat("es-CO", {
  timeZone: "America/Bogota",
  weekday: "long",
  day: "numeric",
  month: "long",
});

/** Formats the booked slot time in Colombia time. */
const SLOT_TIME_FORMAT = new Intl.DateTimeFormat("es-CO", {
  timeZone: "America/Bogota",
  hour: "numeric",
  minute: "2-digit",
});

/**
 * Formats the booked slot received from the request form.
 * @param value ISO datetime of the slot.
 * @returns The date and time ending in a period, or null when the value is
 * missing or invalid.
 */
function formatBookedSlot(value: string | null): string | null {
  if (!value) return null;
  const date = new Date(value);
  if (Number.isNaN(date.getTime())) return null;
  const time = SLOT_TIME_FORMAT.format(date);
  const slot = `${SLOT_DATE_FORMAT.format(date)} ${time.startsWith("1:") ? "a la" : "a las"} ${time}`;
  return slot.endsWith(".") ? slot : `${slot}.`;
}

/**
 * Renders the success screen after a request is submitted.
 * A request with a booked slot is already confirmed; one without a slot
 * stays pending until the assistant schedules it.
 */
export default function RequestConfirmationPage() {
  const searchParams = useSearchParams();
  const referenceNumber = searchParams.get("radicado");
  const bookedSlot = formatBookedSlot(searchParams.get("horario"));
  const title = bookedSlot ? success.confirmedTitle : success.title;
  const description = bookedSlot
    ? `${success.confirmedDescriptionPrefix} ${bookedSlot} ${success.confirmedDescriptionSuffix}`
    : success.description;

  return (
    <div className="flex min-h-full flex-col">
      <PublicHeader />

      <main className="relative flex-1 overflow-hidden">
        <div className="relative z-10 mx-auto max-w-md px-6 py-20 text-center">
          <span className="mx-auto flex h-16 w-16 items-center justify-center rounded-full bg-primary-soft text-primary">
            <CheckCircle2 size={32} aria-hidden />
          </span>

          <h1 className="mt-6 font-display text-3xl font-extrabold text-primary-dark">
            {title}
          </h1>

          <p className="mt-4 leading-relaxed text-text-muted">
            {description}
          </p>

          {referenceNumber && (
            <div className="mt-8 rounded-2xl border border-border bg-surface p-6">
              <p className="text-xs font-semibold uppercase tracking-wider text-text-subtle">
                {success.referenceLabel}
              </p>
              <p className="mt-2 font-display text-2xl font-bold tracking-wide text-primary">
                {referenceNumber}
              </p>
              <p className="mt-2 text-xs text-text-subtle">
                {success.referenceHint}
              </p>
            </div>
          )}

          <div className="mt-10 flex flex-col items-center gap-3 sm:flex-row sm:justify-center">
            <Link
              href="/iniciar-sesion"
              className="inline-flex items-center gap-2 rounded-full bg-primary px-6 py-3 text-sm font-semibold text-white transition hover:bg-primary-dark"
            >
              <UserRound size={16} aria-hidden />
              Entrar a mi cuenta
            </Link>

            <Link
              href="/"
              className="inline-flex items-center gap-2 rounded-full border border-border bg-surface px-6 py-3 text-sm font-semibold text-text-muted transition hover:border-primary hover:text-primary"
            >
              <ArrowLeft size={16} aria-hidden />
              {success.backHome}
            </Link>
          </div>
        </div>
      </main>

      <PublicFooter />
    </div>
  );
}