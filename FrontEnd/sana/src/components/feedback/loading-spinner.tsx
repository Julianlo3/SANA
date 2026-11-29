/** Props for the LoadingSpinner component */
type Props = {
  readonly label?: string;
  readonly size?: "sm" | "md" | "lg";
};

/** Mapping of size variants to their corresponding classes */
const sizes = {
  sm: "h-4 w-4 border-2",
  md: "h-6 w-6 border-2",
  lg: "h-10 w-10 border-[3px]",
} as const;

/**
 * Displays a loading spinner with an optional label.
 * @param param0 props for the loading spinner
 * @returns JSX element representing the loading spinner
 */
export default function LoadingSpinner({ label, size = "md" }: Props) {
  return (
    <span
      role={label ? "status" : undefined}
      aria-live={label ? "polite" : undefined}
      aria-hidden={label ? undefined : true}
      className="inline-flex items-center gap-2"
    >
      <span
        className={`inline-block shrink-0 animate-spin rounded-full border-current border-r-transparent text-primary motion-reduce:animate-none ${sizes[size]}`}
      />
      {label && <span>{label}</span>}
    </span>
  );
}
