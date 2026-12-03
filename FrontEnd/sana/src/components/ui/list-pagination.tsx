"use client";

import { ChevronLeft, ChevronRight } from "lucide-react";

/** Props for the list pagination component */
type Props = {
  page: number;
  pageSize: number;
  totalItems: number;
  itemLabel: string;
  onPageChange: (page: number) => void;
};

/**
 * ListPagination component for paginating lists of items.
 * @param param0 - The props for the component, including page, pageSize, totalItems, itemLabel, and onPageChange callback.
 * @returns A React component that renders pagination controls for a list of items.
 */
export default function ListPagination({
  page,
  pageSize,
  totalItems,
  itemLabel,
  onPageChange,
}: Readonly<Props>) {
  if (totalItems === 0) return null;

  const pageCount = Math.ceil(totalItems / pageSize);
  const currentPage = Math.min(page, pageCount - 1);
  const firstItem = currentPage * pageSize + 1;
  const lastItem = Math.min((currentPage + 1) * pageSize, totalItems);

  return (
    <nav
      aria-label={`Paginación de ${itemLabel}`}
      className="mt-4 flex items-center justify-between gap-3 text-xs text-text-muted"
    >
      <span aria-live="polite">
        Mostrando {firstItem}–{lastItem} de {totalItems} {itemLabel}
      </span>
      {pageCount > 1 && (
        <div className="flex shrink-0 gap-2">
          <button
            type="button"
            aria-label="Página anterior"
            onClick={() => onPageChange(currentPage - 1)}
            disabled={currentPage === 0}
            className="rounded-full border border-border p-2.5 transition hover:border-primary disabled:cursor-not-allowed disabled:opacity-40"
          >
            <ChevronLeft size={18} aria-hidden />
          </button>
          <button
            type="button"
            aria-label="Página siguiente"
            onClick={() => onPageChange(currentPage + 1)}
            disabled={currentPage === pageCount - 1}
            className="rounded-full border border-border p-2.5 transition hover:border-primary disabled:cursor-not-allowed disabled:opacity-40"
          >
            <ChevronRight size={18} aria-hidden />
          </button>
        </div>
      )}
    </nav>
  );
}
