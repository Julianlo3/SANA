import type { ReactNode } from "react";

type Props = {
  readonly email: string;
  readonly phone: string;
  readonly children?: ReactNode;
};

/** Displays consultant contact details with optional supplementary fields. */
export default function ConsultantContactCard({
  email,
  phone,
  children,
}: Props) {
  return (
    <div className="grid gap-4 rounded-2xl border border-border bg-surface p-6 sm:grid-cols-2">
      <div>
        <p className="text-xs font-semibold uppercase tracking-wider text-text-subtle">
          Correo
        </p>
        <p className="mt-1 text-sm text-text">{email}</p>
      </div>
      <div>
        <p className="text-xs font-semibold uppercase tracking-wider text-text-subtle">
          Teléfono
        </p>
        <p className="mt-1 text-sm text-text">{phone}</p>
      </div>
      {children}
    </div>
  );
}
