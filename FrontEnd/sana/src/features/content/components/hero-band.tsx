import Link from "next/link";
import { CalendarCheck } from "lucide-react";
import { HOME_CONTENT } from "@/content/home";
import { PINK_VEIL_CLASS } from "@/features/content/config/brand-veil";

const { hero } = HOME_CONTENT;

/**
 * Renders the translucent pink band with the hero text over the carousel.
 * @returns Rendered component.
 */
export default function HeroBand() {
  return (
    <div
      className={`relative my-8 w-full self-center sm:my-0 ${PINK_VEIL_CLASS} px-11 py-5 text-center sm:px-24 sm:py-6.5`}
    >
      <div className="mx-auto max-w-3xl">
        <p className="font-display text-xs font-bold uppercase tracking-wide text-white sm:text-lg">
          {hero.eyebrow}
        </p>

        <h1 className="mt-1 font-display text-2xl font-extrabold uppercase leading-tight text-white min-[400px]:text-3xl sm:text-5xl">
          {hero.title}
        </h1>

        <p className="mt-3 text-balance font-display text-sm font-bold leading-snug tracking-wide text-white sm:text-xl">
          {hero.slogan}
        </p>

        <Link
          href="/solicitar-cita"
          className="mt-4 inline-flex items-center gap-2 rounded-full border-2 border-white px-5 py-3 text-xs font-bold uppercase tracking-wider text-white transition hover:bg-white hover:text-accent sm:px-6"
        >
          <CalendarCheck size={16} aria-hidden />
          {hero.primaryAction}
        </Link>
      </div>
    </div>
  );
}
