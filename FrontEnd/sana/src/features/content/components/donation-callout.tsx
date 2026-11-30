import Image from "@/components/ui/loading-image";
import Link from "next/link";
import { HOME_CONTENT } from "@/content/home";
import { NAVY_VEIL_CLASS } from "@/features/content/config/brand-veil";

const { donation } = HOME_CONTENT;

/**
 * Renders the home donation invitation as a portrait card over a veiled photo.
 * @returns Rendered component.
 */
export default function DonationCallout() {
  return (
    <section
      aria-labelledby="donation-callout-title"
      className="mx-auto max-w-6xl px-6 pb-20 pt-20"
    >
      <div className="relative mx-auto flex max-w-4xl flex-col justify-center overflow-hidden rounded-3xl shadow-lg">
        <Image
          src={donation.image.src}
          alt={donation.image.alt}
          fill
          sizes="(max-width: 960px) 100vw, 896px"
          className="object-cover"
        />

        <div aria-hidden className={`absolute inset-0 ${NAVY_VEIL_CLASS}`} />

        <div className="relative mx-auto max-w-3xl px-7 py-12 sm:py-14 text-center text-shadow-lg text-shadow-navy/60 sm:px-12">
          <h2
            id="donation-callout-title"
            className="text-balance font-display text-3xl font-extrabold text-white sm:text-4xl"
          >
            {donation.title}
          </h2>

          <p className="mt-5 text-sm font-medium leading-relaxed text-white text-pretty sm:text-base">
            {donation.description}
          </p>

          <p className="mt-5 font-display text-lg font-bold leading-snug text-white text-pretty sm:text-xl">
            {donation.closing}
          </p>

          <Link
            href="/donaciones"
            className="mt-8 inline-flex cursor-pointer items-center justify-center rounded-full bg-white px-8 py-3.5 font-bold text-navy shadow-md transition text-shadow-none hover:scale-105 hover:bg-white/95 active:scale-95 motion-reduce:transition-none motion-reduce:hover:scale-100"
          >
            {donation.action}
          </Link>
        </div>
      </div>
    </section>
  );
}
