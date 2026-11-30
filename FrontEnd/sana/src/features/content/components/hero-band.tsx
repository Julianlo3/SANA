import Link from "next/link";
import { CalendarCheck, HeartHandshake } from "lucide-react";
import { HOME_CONTENT } from "@/content/home";
import { PINK_VEIL_CLASS } from "@/features/content/config/brand-veil";

const { hero } = HOME_CONTENT;

const ACTION_CLASS =
  "inline-flex items-center justify-center gap-2 rounded-full border-2 border-white px-4 py-3 text-center text-xs font-bold uppercase tracking-wide text-white transition hover:bg-white hover:text-accent sm:px-6 sm:tracking-wider";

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

        <div className="mx-auto mt-4 grid max-w-xs gap-3 [grid-auto-rows:1fr] sm:flex sm:max-w-none sm:justify-center">
          <Link href="/donaciones" className={ACTION_CLASS}>
            <HeartHandshake size={16} className="shrink-0" aria-hidden />
            {hero.donateAction}
          </Link>

          <Link href="/solicitar-cita" className={ACTION_CLASS}>
            <CalendarCheck size={16} className="shrink-0" aria-hidden />
            {hero.appointmentAction}
          </Link>
        </div>
      </div>
    </div>
  );
}
