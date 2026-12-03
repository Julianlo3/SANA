import Image from "@/components/ui/loading-image";
import Link from "next/link";
import { Mail, MapPin, Phone, type LucideIcon } from "lucide-react";
import { FOOTER_CONTENT } from "@/content/footer";

/**
 * Defines module-level values for brand and contact and links and credits and legal links and notice and legal.
 */
const { brand, contact, links, credits, legalLinks, notice, legal } = FOOTER_CONTENT;

/** Brand colors cycled across the credit markers */
const CREDIT_COLORS = [
  "var(--color-primary)",
  "var(--color-accent)",
  "var(--color-support-blue)",
  "var(--color-support-pink)",
];

/**
 * Renders the LinkedIn mark.
 * @returns SVG icon.
 */
function LinkedinIcon() {
  return (
    <svg viewBox="0 0 24 24" width={14} height={14} fill="currentColor" aria-hidden>
      <path d="M20.45 20.45h-3.55v-5.57c0-1.33-.03-3.04-1.85-3.04-1.85 0-2.14 1.45-2.14 2.94v5.67H9.36V9h3.41v1.56h.05c.48-.9 1.64-1.85 3.37-1.85 3.6 0 4.27 2.37 4.27 5.46v6.28ZM5.34 7.43a2.06 2.06 0 1 1 0-4.12 2.06 2.06 0 0 1 0 4.12ZM7.12 20.45H3.56V9h3.56v11.45ZM22.22 0H1.77C.79 0 0 .77 0 1.73v20.54C0 23.23.79 24 1.77 24h20.45c.98 0 1.78-.77 1.78-1.73V1.73C24 .77 23.2 0 22.22 0Z" />
    </svg>
  );
}

/** Mapping of contact icon names to their corresponding Lucide icons */
const CONTACT_ICONS: Record<(typeof contact.items)[number]["icon"], LucideIcon> = {
  location: MapPin,
  email: Mail,
  phone: Phone,
};

/** Title class for footer columns */
const COLUMN_TITLE =
  "mb-3 font-display text-sm font-extrabold uppercase tracking-[0.06em] text-navy";

/**
 * Displays an email address with a soft break before the @ symbol.
 * @param param0 The email address to display.
 * @returns JSX element representing the email address.
 */
function EmailText({ email }: Readonly<{ email: string }>) {
  const [user, domain] = email.split("@");
  if (!domain) return email;

  return (
    <>
      {user}
      <wbr />@{domain}
    </>
  );
}

/**
 * Renders the public footer component.
 * @returns Rendered component.
 */
export default function PublicFooter() {
  const year = new Date().getFullYear();

  return (
    <footer id="contact" className="border-t border-border bg-sidebar">
      <div className="mx-auto grid max-w-6xl justify-items-center gap-10 px-6 py-14 text-center sm:grid-cols-2 lg:grid-cols-[repeat(4,auto)] lg:justify-between lg:justify-items-stretch lg:text-left">
        <div className="flex flex-col items-center sm:col-span-2 lg:col-span-1 lg:items-start">
          <div className="flex flex-col items-center gap-3 lg:flex-row">
            <Image
              src={brand.logo.src}
              alt={brand.logo.alt}
              width={44}
              height={44}
              className="h-14 w-14 object-contain"
            />
            <span className="font-display font-bold leading-tight text-primary-dark">
              {brand.name}
            </span>
          </div>

          <p className="mt-4 max-w-[34ch] text-sm leading-relaxed text-text-muted">
            {brand.description}
          </p>
        </div>

        <div>
          <h3 className={COLUMN_TITLE}>{contact.title}</h3>
          <ul className="flex flex-col items-center text-sm text-text-muted lg:items-start lg:gap-2.5">
            {contact.items.map((item) => {
              const Icon = CONTACT_ICONS[item.icon];

              return (
                <li key={item.icon} className="flex min-h-11 items-center justify-center gap-2.5 lg:min-h-0 lg:justify-start">
                  <span className="grid h-8 w-8 shrink-0 place-items-center rounded-[10px] bg-surface text-primary-dark">
                    <Icon size={16} aria-hidden />
                  </span>
                  {"href" in item ? (
                    <a
                      href={item.href}
                      className={`inline-flex min-h-11 items-center hover:text-primary lg:min-h-0 ${
                        item.icon === "phone" ? "whitespace-nowrap" : ""
                      }`}
                    >
                      <span>
                        {item.icon === "email" ? <EmailText email={item.label} /> : item.label}
                      </span>
                    </a>
                  ) : (
                    <span>{item.label}</span>
                  )}
                </li>
              );
            })}
          </ul>
        </div>

        <div>
          <h3 className={COLUMN_TITLE}>{links.title}</h3>
          <ul className="flex flex-col items-center text-sm text-text-muted lg:items-start lg:gap-2.5">
            {[...links.items, ...legalLinks].map((link) => (
              <li key={link.href}>
                <Link href={link.href} className="inline-flex min-h-11 items-center hover:text-primary lg:min-h-0">
                  {link.label}
                </Link>
              </li>
            ))}
          </ul>
        </div>

        <div className="w-full sm:col-span-2 lg:col-span-1">
          <h3 className={COLUMN_TITLE}>{credits.title}</h3>
          <ul className="mx-auto grid w-full max-w-xs gap-1 sm:max-w-xl sm:grid-cols-2 sm:gap-x-6 lg:mx-0 lg:max-w-none lg:grid-cols-1 lg:gap-1.5">
            {credits.people.map((person, index) => (
              <li key={person.name} className="group relative flex items-center gap-2 pl-3.5 text-left lg:gap-0.5 lg:pl-3">
                <span
                  aria-hidden
                  className="absolute inset-y-2 left-0 w-[3px] scale-y-75 rounded-full transition-[transform,opacity] duration-300 ease-out group-hover:scale-y-100 lg:w-0.5 lg:opacity-40 lg:group-hover:opacity-100"
                  style={{ backgroundColor: CREDIT_COLORS[index % CREDIT_COLORS.length] }}
                />
                <div className="min-w-0 flex-1 lg:flex-none">
                  <p className="text-sm font-semibold leading-tight text-navy lg:font-normal lg:text-text-muted">
                    {person.name}
                  </p>
                  <p className="text-xs leading-snug text-text-muted lg:text-text-subtle">{person.role}</p>
                </div>
                <a
                  href={person.linkedin}
                  target="_blank"
                  rel="noopener noreferrer"
                  aria-label={`LinkedIn de ${person.name}`}
                  title={`LinkedIn de ${person.name}`}
                  className="grid h-11 w-11 shrink-0 place-items-center rounded-[10px] lg:h-7 lg:w-7 lg:self-start"
                >
                  <span className="grid h-7 w-7 place-items-center rounded-[9px] bg-surface text-primary-dark transition-colors duration-200 group-hover:bg-primary group-hover:text-white lg:h-5 lg:w-5 lg:bg-transparent lg:text-text-subtle lg:group-hover:bg-transparent lg:group-hover:text-primary">
                    <LinkedinIcon />
                  </span>
                </a>
              </li>
            ))}
          </ul>
        </div>
      </div>

      <div className="border-t border-border px-6 py-6">
        <p className="mx-auto max-w-3xl text-center text-xs leading-relaxed text-text-muted">
          {notice.beforeEmail}{" "}
          <a href={`mailto:${notice.email}`} className="font-semibold text-primary-dark hover:underline">
            <EmailText email={notice.email} />
          </a>
          {notice.afterEmail}{" "}
          <Link
            href={notice.policyLink.href}
            className="font-semibold text-primary-dark hover:underline"
          >
            {notice.policyLink.label}
          </Link>
          .
        </p>
      </div>

      <div className="border-t border-border px-6 py-5 text-center text-xs text-text-subtle">
        © {year} {brand.name} · {legal}
      </div>
    </footer>
  );
}
