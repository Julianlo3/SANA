import { Heart, Sparkles, Users, type LucideIcon } from "lucide-react";

type ImpactCard = {
  title: string;
  description: string;
  Icon: LucideIcon;
  stripe: string;
  badge: string;
};

const IMPACT_CARDS: ImpactCard[] = [
  {
    title: "Atención Terapéutica",
    description: "Consultas de psicología y apoyo emocional continuo.",
    Icon: Heart,
    stripe: "bg-primary",
    badge: "bg-primary-soft text-primary-dark",
  },
  {
    title: "Nutrición & Salud",
    description: "Refrigerios y seguimiento nutricional regular.",
    Icon: Sparkles,
    stripe: "bg-accent",
    badge: "bg-accent-soft text-accent-strong",
  },
  {
    title: "Talleres y Familia",
    description: "Acompañamiento a madres, padres y cuidadores.",
    Icon: Users,
    stripe: "bg-navy",
    badge: "bg-support-blue-soft text-navy",
  },
];

/**
 * Renders the cards that explain where donations go.
 * @returns Rendered component.
 */
export default function DonationImpactCards() {
  return (
    <ul className="grid grid-cols-1 gap-4 sm:grid-cols-3">
      {IMPACT_CARDS.map(({ title, description, Icon, stripe, badge }) => (
        <li
          key={title}
          className="relative flex h-full flex-col items-center overflow-hidden rounded-2xl border border-border bg-white px-4 pb-6 pt-7 text-center shadow-sm transition duration-300 hover:-translate-y-1 hover:shadow-md motion-reduce:transition-none motion-reduce:hover:translate-y-0"
        >
          <span aria-hidden className={`absolute inset-x-0 top-0 h-1.5 ${stripe}`} />

          <span
            aria-hidden
            className={`flex h-12 w-12 items-center justify-center rounded-full ${badge}`}
          >
            <Icon className="h-6 w-6" />
          </span>

          <h3 className="mt-4 text-sm font-bold text-text">{title}</h3>

          <p className="mt-1.5 text-xs leading-relaxed text-text-muted">
            {description}
          </p>
        </li>
      ))}
    </ul>
  );
}
