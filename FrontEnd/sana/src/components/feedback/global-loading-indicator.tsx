"use client";

import { useSyncExternalStore } from "react";
import LoadingSpinner from "@/components/feedback/loading-spinner";
import {
  getActiveLoadingCount,
  subscribeToLoadingActivity,
} from "@/services/api/loading-activity";

/**
 * Displays a global loading indicator when there are active loading operations.
 * @returns JSX element representing the global loading indicator
 */
export default function GlobalLoadingIndicator() {
  const activeCount = useSyncExternalStore(
    subscribeToLoadingActivity,
    getActiveLoadingCount,
    () => 0,
  );
  const isLoading = activeCount > 0;

  return (
    <div
      aria-hidden={!isLoading}
      className={`pointer-events-none fixed right-4 top-4 z-[100] rounded-full border border-border bg-surface/95 px-3 py-2 text-xs font-medium text-text-muted shadow-lg backdrop-blur transition-opacity duration-150 ${
        isLoading ? "opacity-100" : "opacity-0"
      }`}
      style={{ transitionDelay: isLoading ? "120ms" : "0ms" }}
    >
      <LoadingSpinner label="Cargando..." size="sm" />
    </div>
  );
}
