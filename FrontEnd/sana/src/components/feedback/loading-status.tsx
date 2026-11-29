import LoadingSpinner from "@/components/feedback/loading-spinner";

/** Props for the LoadingStatus component */
type Props = {
  readonly label: string;
  readonly className?: string;
  readonly placement?: "inline" | "section" | "page";
};

/** Mapping of placement variants to their corresponding classes */
const placementClasses = {
  inline: "justify-start",
  section: "min-h-40 w-full justify-center text-center",
  page: "min-h-[60vh] w-full justify-center text-center",
} as const;

/**
 * Displays a loading status with a spinner and label.
 * @param param0 props for the loading status
 * @returns JSX element representing the loading status
 */
export default function LoadingStatus({
  label,
  className = "",
  placement = "section",
}: Props) {
  return (
    <output
      aria-live="polite"
      className={`flex items-center gap-2 text-sm text-text-muted ${placementClasses[placement]} ${className}`}
    >
      <LoadingSpinner size={placement === "inline" ? "sm" : "md"} />
      {label}
    </output>
  );
}
