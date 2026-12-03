import {
  escapeHtml,
  renderDetailsCard,
  renderEmailLayout,
  type EmailDetailRow,
  type GeneratedEmail,
} from './email-layout.js';

export const DEFAULT_WOMPI_LOOKUP_URL = 'https://wompi.com/es/co/transacciones';
export const DEFAULT_FOUNDATION_SUPPORT_EMAIL =
  'dejandohuellasfelicespopayan@gmail.com';

const PAYMENT_METHOD_LABELS: Record<string, string> = {
  CARD: 'Tarjeta débito o crédito',
  PSE: 'PSE',
  NEQUI: 'Nequi',
  BANCOLOMBIA_TRANSFER: 'Transferencia Bancolombia',
  BANCOLOMBIA_COLLECT: 'Corresponsal Bancolombia',
  BANCOLOMBIA_QR: 'Código QR Bancolombia',
  DAVIPLATA: 'Daviplata',
  PCOL: 'Puntos Colombia',
};

export interface DonationThankYouEmailParams {
  donorFullName?: string | null;
  donorEmail?: string | null;
  amountInCents: number | string;
  /** Estimated total Wompi fee + VAT in cents (optional). */
  feeInCents?: number | string | null;
  /** Estimated Wompi variable percentage fee (2.65%) in cents (optional). */
  percentageFeeInCents?: number | string | null;
  /** Estimated Wompi fixed fee ($700 COP) in cents (optional). */
  fixedFeeInCents?: number | string | null;
  /** Estimated VAT (19% on Wompi fee) in cents (optional). */
  ivaInCents?: number | string | null;
  /** Estimated net amount actually received by the foundation in cents (optional). */
  netAmountInCents?: number | string | null;
  currency?: string | null;
  reference: string;
  wompiTransactionId?: string | null;
  paymentMethodType?: string | null;
  donatedAt?: Date | string | null;
  wompiLookupUrl?: string;
  supportEmail?: string;
}

function formatDonationAmount(
  amountInCents: number | string,
  currency?: string | null,
): string {
  const normalizedCurrency = currency?.trim().toUpperCase() || 'COP';
  const cents = Number(amountInCents);
  if (!Number.isFinite(cents) || cents < 0) {
    return normalizedCurrency;
  }

  const amount = cents / 100;
  const hasDecimals = Math.round(cents) % 100 !== 0;

  try {
    const formatted = new Intl.NumberFormat('es-CO', {
      style: 'currency',
      currency: normalizedCurrency,
      minimumFractionDigits: hasDecimals ? 2 : 0,
      maximumFractionDigits: hasDecimals ? 2 : 0,
    }).format(amount);
    return `${formatted} ${normalizedCurrency}`;
  } catch {
    return `${amount.toLocaleString('es-CO')} ${normalizedCurrency}`;
  }
}

function formatDonationDate(value?: Date | string | null): string | null {
  if (!value) return null;
  const date = value instanceof Date ? value : new Date(value);
  if (Number.isNaN(date.getTime())) return null;

  return new Intl.DateTimeFormat('es-CO', {
    dateStyle: 'long',
    timeStyle: 'short',
    timeZone: 'America/Bogota',
  }).format(date);
}

function formatPaymentMethod(method?: string | null): string | null {
  const normalized = method?.trim();
  if (!normalized) return null;
  return PAYMENT_METHOD_LABELS[normalized.toUpperCase()] ?? normalized;
}

function resolveSafeUrl(url?: string): string {
  if (!url) return DEFAULT_WOMPI_LOOKUP_URL;
  try {
    const parsed = new URL(url);
    if (parsed.protocol === 'https:' || parsed.protocol === 'http:') {
      return parsed.toString();
    }
  } catch {
    // Fall back to default Wompi public lookup URL.
  }
  return DEFAULT_WOMPI_LOOKUP_URL;
}

/**
 * Plantilla de agradecimiento enviada al donante cuando Wompi aprueba su donación.
 */
export function buildDonationThankYouEmail(
  params: DonationThankYouEmailParams,
): GeneratedEmail {
  const donorName = params.donorFullName?.trim() || 'amigo(a) de la fundación';
  const donorEmail = params.donorEmail?.trim().toLowerCase() || null;
  const formattedAmount = formatDonationAmount(
    params.amountInCents,
    params.currency,
  );
  const hasFeeBreakdown =
    params.feeInCents !== undefined &&
    params.feeInCents !== null &&
    params.netAmountInCents !== undefined &&
    params.netAmountInCents !== null;
  const formattedFee = hasFeeBreakdown
    ? formatDonationAmount(params.feeInCents!, params.currency)
    : null;
  const formattedNetAmount = hasFeeBreakdown
    ? formatDonationAmount(params.netAmountInCents!, params.currency)
    : null;
  const hasDetailedFeeComponents =
    hasFeeBreakdown &&
    params.percentageFeeInCents !== undefined &&
    params.percentageFeeInCents !== null &&
    params.fixedFeeInCents !== undefined &&
    params.fixedFeeInCents !== null &&
    params.ivaInCents !== undefined &&
    params.ivaInCents !== null;
  const feeBreakdownNote = hasDetailedFeeComponents
    ? `2,65%: ${formatDonationAmount(params.percentageFeeInCents!, params.currency)} · Fija: ${formatDonationAmount(params.fixedFeeInCents!, params.currency)} · IVA 19%: ${formatDonationAmount(params.ivaInCents!, params.currency)}`
    : null;
  const formattedDate = formatDonationDate(params.donatedAt);
  const paymentMethodLabel = formatPaymentMethod(params.paymentMethodType);
  const reference = params.reference.trim();
  const wompiTransactionId = params.wompiTransactionId?.trim() || null;
  const wompiLookupUrl = resolveSafeUrl(params.wompiLookupUrl);
  const supportEmail =
    params.supportEmail?.trim() || DEFAULT_FOUNDATION_SUPPORT_EMAIL;

  const detailRows: EmailDetailRow[] = [
    {
      label: 'Monto donado:',
      valueHtml: `<span style="font-size: 15px; font-weight: 800; color: #2E8C96;">${escapeHtml(formattedAmount)}</span>`,
    },
  ];

  if (formattedFee && formattedNetAmount) {
    detailRows.push(
      {
        label: 'Comisión Wompi + IVA (estimada):',
        valueHtml: feeBreakdownNote
          ? `<span style="color: #134176;">${escapeHtml(formattedFee)}</span><br><span style="font-size: 11px; color: #527392;">${escapeHtml(feeBreakdownNote)}</span>`
          : `<span style="color: #134176;">${escapeHtml(formattedFee)}</span>`,
      },
      {
        label: 'Valor real recibido por la fundación:',
        valueHtml: `<span style="font-size: 15px; font-weight: 800; color: #134176;">${escapeHtml(formattedNetAmount)}</span>`,
      },
    );
  }

  detailRows.push({
    label: 'Referencia de pago:',
    valueHtml: `<span style="font-family: ui-monospace, SFMono-Regular, Menlo, Monaco, Consolas, monospace; font-weight: 700; color: #134176;">${escapeHtml(reference)}</span>`,
  });

  if (wompiTransactionId) {
    detailRows.push({
      label: 'ID de transacción:',
      valueHtml: `<span style="font-family: ui-monospace, SFMono-Regular, Menlo, Monaco, Consolas, monospace; font-size: 13px; color: #134176;">${escapeHtml(wompiTransactionId)}</span>`,
    });
  }

  if (formattedDate) {
    detailRows.push({
      label: 'Fecha de transacción:',
      valueHtml: escapeHtml(formattedDate),
    });
  }

  if (paymentMethodLabel) {
    detailRows.push({
      label: 'Medio de pago:',
      valueHtml: `<span style="display: inline-block; background-color: #E4F4F6; color: #2E8C96; padding: 2px 10px; border-radius: 4px; font-size: 12px; font-weight: 700;">${escapeHtml(paymentMethodLabel)}</span>`,
    });
  }

  if (donorEmail) {
    detailRows.push({
      label: 'Correo registrado:',
      valueHtml: escapeHtml(donorEmail),
    });
  }

  const contentHtml = `
    <p style="margin: 0 0 16px 0;">
      Hola <strong>${escapeHtml(donorName)}</strong>,
    </p>
    <p style="margin: 0 0 20px 0;">
      ¡Muchas gracias por tu generosa donación a la <strong>Fundación Dejando Huellas Felices</strong>! Tu aporte nos permite seguir brindando acompañamiento psicológico, nutrición y bienestar a nuestras niñas, niños y sus familias.
    </p>

    <!-- Donation Summary Card -->
    ${renderDetailsCard(detailRows)}

    <!-- Wompi Receipt Lookup Guidance -->
    <div style="background-color: #FFFDF8; border: 1px solid #FEEFC4; border-radius: 6px; padding: 14px 16px; margin: 0 0 16px 0;">
      <p style="margin: 0 0 8px 0; font-size: 13px; font-weight: 700; color: #134176;">
        ¿Deseas consultar o descargar tu comprobante de pago?
      </p>
      <p style="margin: 0; font-size: 13px; color: #134176; line-height: 1.55;">
        &bull; <strong>Correo de Wompi:</strong> Wompi envía automáticamente el comprobante bancario al correo que registraste al donar (te sugerimos revisar también tu carpeta de spam o correo no deseado).
        <br>&bull; <strong>Consulta en línea en Wompi:</strong> Puedes verificar el estado y detalle de tu pago en el portal <em>Consulta tus pagos</em> de Wompi ingresando tu <strong>correo electrónico</strong>, la <strong>fecha de la transacción</strong> y el <strong>monto exacto</strong> que aparecen en el resumen superior.
        <br>&bull; <strong>¿Necesitas soporte adicional?</strong> Escríbenos a <a href="mailto:${escapeHtml(supportEmail)}?subject=${encodeURIComponent(`Consulta donación ${reference}`)}" style="color: #2E8C96; font-weight: 600; text-decoration: underline;">${escapeHtml(supportEmail)}</a> indicando tu referencia de pago.
      </p>
    </div>
  `;

  const html = renderEmailLayout({
    title: '¡Gracias por tu donación!',
    subtitle: 'Tu generosidad deja huellas felices en nuestra comunidad',
    preheader: escapeHtml(
      `Gracias ${donorName} por tu aporte de ${formattedAmount} a la Fundación Dejando Huellas Felices.`,
    ),
    badge: { text: 'Donación Confirmada', variant: 'success' },
    showHeroImage: true,
    contentHtml,
    cta: {
      label: 'Consultar mi pago en Wompi',
      url: escapeHtml(wompiLookupUrl),
    },
    securityNotice:
      'Este mensaje es una confirmación de agradecimiento emitida por la Fundación Dejando Huellas Felices. El procesamiento del pago y el comprobante transaccional son gestionados directamente por Wompi.',
    footerLegalNotice:
      'Protección de datos personales conforme a la Ley 1581 de 2012 (Habeas Data).',
  });

  const textLines = [
    `Hola ${donorName},`,
    '',
    '¡Muchas gracias por tu generosa donación a la Fundación Dejando Huellas Felices!',
    'Tu aporte nos permite seguir brindando acompañamiento psicológico, nutrición y bienestar a nuestras niñas, niños y sus familias.',
    '',
    'Resumen de tu donación:',
    `- Monto donado: ${formattedAmount}`,
  ];

  if (formattedFee && formattedNetAmount) {
    textLines.push(
      feeBreakdownNote
        ? `- Comisión Wompi + IVA (estimada): ${formattedFee} (${feeBreakdownNote})`
        : `- Comisión Wompi + IVA (estimada): ${formattedFee}`,
      `- Valor real recibido por la fundación: ${formattedNetAmount}`,
    );
  }

  textLines.push(`- Referencia de pago: ${reference}`);

  if (wompiTransactionId) {
    textLines.push(`- ID de transacción Wompi: ${wompiTransactionId}`);
  }
  if (formattedDate) {
    textLines.push(`- Fecha de transacción: ${formattedDate}`);
  }
  if (paymentMethodLabel) {
    textLines.push(`- Medio de pago: ${paymentMethodLabel}`);
  }
  if (donorEmail) {
    textLines.push(`- Correo registrado: ${donorEmail}`);
  }

  textLines.push(
    '',
    '¿Deseas consultar o descargar tu comprobante de pago?',
    '- Wompi envía automáticamente el comprobante bancario al correo registrado (revisa también tu carpeta de spam).',
    `- También puedes consultar tu pago en Wompi ingresando tu correo electrónico, la fecha de la transacción y el monto exacto en: ${wompiLookupUrl}`,
    `- Si necesitas soporte adicional de la fundación, escríbenos a ${supportEmail} indicando tu referencia ${reference}.`,
  );

  return {
    subject:
      '¡Gracias por tu donación! - Fundación Dejando Huellas Felices',
    html,
    text: textLines.join('\n'),
  };
}
