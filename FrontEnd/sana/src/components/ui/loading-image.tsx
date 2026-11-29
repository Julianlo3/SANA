"use client";

import { useState } from "react";
import Image, { type ImageProps } from "next/image";
import LoadingSpinner from "@/components/feedback/loading-spinner";

/** Props for the LoadingImage component */
type Props = ImageProps & {
  readonly showLoading?: boolean;
};

/**
 * Displays an image with a loading spinner.
 * @param param0 Props for the LoadingImage component
 * @returns JSX element representing the loading image
 */
export default function LoadingImage({
  src,
  alt,
  fill,
  className,
  onLoad,
  onError,
  showLoading = true,
  ...imageProps
}: Props) {
  const [loadedSource, setLoadedSource] = useState<ImageProps["src"] | null>(
    null,
  );
  const isLoaded = loadedSource === src;

  return (
    <span
      className={`overflow-hidden ${fill ? "absolute inset-0" : "relative inline-flex"}`}
    >
      {showLoading && !isLoaded && (
        <span
          aria-hidden
          className="pointer-events-none absolute inset-0 z-10 grid place-items-center bg-surface-muted"
        >
          <LoadingSpinner size="sm" />
        </span>
      )}
      <Image
        {...imageProps}
        src={src}
        alt={alt}
        fill={fill}
        className={className}
        onLoad={(event) => {
          setLoadedSource(src);
          onLoad?.(event);
        }}
        onError={(event) => {
          setLoadedSource(src);
          onError?.(event);
        }}
      />
    </span>
  );
}
