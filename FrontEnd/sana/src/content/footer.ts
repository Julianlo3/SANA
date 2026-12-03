import { FEATURES } from "@/config/features";
import { GENERAL_NOTICE, LEGAL_CONTACT, LEGAL_LINKS } from "./legal";

/**
 * Public footer content.
 */

export const FOOTER_CONTENT = {
  brand: {
    logo: {
      src: "/brand/isotipo.png",
      alt: "",
    },
    name: "Fundación Dejando Huellas Felices",
    description:
      "Acompañamiento psicológico y prevención para niñas, niños y adolescentes.",
  },

  contact: {
    title: "Contacto",
    items: [
      { icon: "location", label: LEGAL_CONTACT.city },
      {
        icon: "email",
        label: LEGAL_CONTACT.email,
        href: `mailto:${LEGAL_CONTACT.email}`,
      },
      {
        icon: "phone",
        label: `+57 ${LEGAL_CONTACT.phone}`,
        href: `tel:+57${LEGAL_CONTACT.phone.replaceAll(" ", "")}`,
      },
    ],
  },

  links: {
    title: "Enlaces",
    items: [
      { label: "Quiénes somos", href: "/#about" },
      ...(FEATURES.programs ? [{ label: "Programas", href: "/#programs" }] : []),
      { label: "Noticias", href: "/#news" },
    ],
  },

  credits: {
    title: "Desarrollado por",
    people: [
      {
        name: "Andrés Sandino",
        role: "Gestión del proyecto y frontend",
        linkedin: "https://www.linkedin.com/in/andres-sandino/",
      },
      {
        name: "Brian Rey",
        role: "Backend y seguridad",
        linkedin: "https://www.linkedin.com/in/braian-rey-castillo-2a1b65350/",
      },
      {
        name: "Julián Rojas",
        role: "Backend y QA",
        linkedin: "https://www.linkedin.com/in/julian-rojas-lopez/",
      },
      {
        name: "Liseth Rivera",
        role: "Frontend",
        linkedin: "https://www.linkedin.com/in/liseth-dayana-rivera-granada-181761263/",
      },
    ],
  },

  legalLinks: [LEGAL_LINKS.privacyPolicy, LEGAL_LINKS.terms],

  notice: {
    ...GENERAL_NOTICE,
    email: LEGAL_CONTACT.email,
    policyLink: LEGAL_LINKS.privacyPolicy,
  },

  legal: "Todos los derechos reservados",
} as const;
