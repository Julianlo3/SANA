import LoadingSpinner from "@/components/feedback/loading-spinner";

/** Props for the LoadingScreen component */
type Props = {
  readonly label: string;
};

/**
 * Displays a loading screen with a spinner and label.
 * @param param0 loading label
 * @returns JSX element representing the loading screen
 */
export default function LoadingScreen({ label }: Props) {
  return (
    <main className="flex min-h-[70vh] w-full flex-1 items-center justify-center p-8">
      <LoadingSpinner label={label} size="lg" />
    </main>
  );
}
