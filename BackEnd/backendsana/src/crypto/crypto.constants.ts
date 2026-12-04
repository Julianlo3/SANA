/**
 * Envelope prefix used to identify fields encrypted by `CryptoService`.
 * Format: `enc:v1:<keyId>:<ivBase64>:<authTagBase64>:<ciphertextBase64>`.
 */
export const ENCRYPTION_PREFIX = 'enc:v1:';

/** Symmetric cipher algorithm used for authenticated field encryption. */
export const ENCRYPTION_ALGORITHM = 'aes-256-gcm';

/** Required symmetric key length in bytes (256 bits). */
export const ENCRYPTION_KEY_BYTES = 32;

/** Recommended GCM initialization vector length in bytes (96 bits). */
export const ENCRYPTION_IV_BYTES = 12;

/** GCM authentication tag length in bytes (128 bits). */
export const ENCRYPTION_AUTH_TAG_BYTES = 16;

/**
 * Canonical Additional Authenticated Data (AAD) identifiers bound to encrypted
 * database fields. Changing a value or swapping ciphertexts across columns or
 * bound records causes GCM authentication to fail.
 */
export const FIELD_AAD = {
  CLINICAL_NOTE_OBSERVATION: 'clinical_notes.cn_observation',
  APPOINTMENT_REASON: 'appointments.app_reason',
  APPOINTMENT_DISCARD_REASON: 'appointments.app_discard_reason',
  APPOINTMENT_REFERRAL_REASON: 'appointments.app_referral_reason',
  CARE_PACKAGE_SUGGESTION_COMMENT: 'care_packages.cp_suggestion_comment',
  CARE_PACKAGE_REJECTION_REASON: 'care_packages.cp_rejection_reason',
  CARE_PACKAGE_CLOSE_REASON: 'care_packages.cp_close_reason',
  PERSON_VULNERABILITIES: 'person.per_vulnerabilities',
  EMAIL_OUTBOX_TO: 'email_outbox.email_to',
  EMAIL_OUTBOX_SUBJECT: 'email_outbox.email_subject',
  EMAIL_OUTBOX_TEXT: 'email_outbox.email_text',
  EMAIL_OUTBOX_HTML: 'email_outbox.email_html',
} as const;

/**
 * Builds the record-bound AAD for a clinical note observation.
 * @param appId The appointment identifier owning the clinical note.
 * @param psyId The psychologist identifier who authored the clinical note.
 * @returns The canonical AAD string bound to the clinical note record.
 */
export function clinicalNoteAad(appId: number, psyId: number): string {
  return `${FIELD_AAD.CLINICAL_NOTE_OBSERVATION}:app=${appId}:psy=${psyId}`;
}

/**
 * Builds the record-bound AAD for a person's vulnerability conditions.
 * @param personId The person identifier owning the vulnerability array.
 * @returns The canonical AAD string bound to the person record.
 */
export function personVulnerabilitiesAad(personId: number): string {
  return `${FIELD_AAD.PERSON_VULNERABILITIES}:per=${personId}`;
}
