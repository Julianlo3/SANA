import { DataSource } from 'typeorm';
import { appConfig } from '../config/app.config.js';
import {
  clinicalNoteAad,
  FIELD_AAD,
  personVulnerabilitiesAad,
} from './crypto.constants.js';
import { CryptoService } from './crypto.service.js';

/** Minimal SQL client contract required by {@link migrateEncryptedFields}. */
export interface MigrationDbClient {
  query<T = Record<string, unknown>>(
    sql: string,
    params?: unknown[],
  ): Promise<{ rows: T[] }>;
}

/** Summary returned by {@link migrateEncryptedFields}. */
export interface EncryptionMigrationSummary {
  dryRun: boolean;
  activeKeyId: string;
  clinicalNotesUpdated: number;
  appointmentsUpdated: number;
  carePackagesUpdated: number;
  personsUpdated: number;
  emailOutboxUpdated: number;
}

/**
 * Encrypts legacy plaintext values and re-encrypts values sealed under an older
 * key version across all Level 1 sensitive tables. Safe to re-run (idempotent).
 * @param client Connected PostgreSQL client (local or Neon).
 * @param crypto Active {@link CryptoService} configured with the key ring.
 * @param options Migration execution flags.
 * @returns Per-table count of updated (or would-be updated) rows.
 */
export async function migrateEncryptedFields(
  client: MigrationDbClient,
  crypto: CryptoService,
  options: { dryRun?: boolean } = {},
): Promise<EncryptionMigrationSummary> {
  const activeKeyId = crypto.getActiveKeyId();
  if (!crypto.isEnabled() || !activeKeyId) {
    throw new Error(
      'DATA_ENCRYPTION_KEYS must be configured before running the encryption migration',
    );
  }

  const dryRun = options.dryRun === true;
  const summary: EncryptionMigrationSummary = {
    dryRun,
    activeKeyId,
    clinicalNotesUpdated: 0,
    appointmentsUpdated: 0,
    carePackagesUpdated: 0,
    personsUpdated: 0,
    emailOutboxUpdated: 0,
  };

  if (!dryRun) {
    await client.query('BEGIN');
  }

  try {
    // 1. clinical_notes.cn_observation
    const notes = await client.query<{
      cn_id: number;
      app_id: number;
      psy_id: number;
      cn_observation: string;
    }>(
      `SELECT cn_id, app_id, psy_id, cn_observation
       FROM public.clinical_notes
       WHERE cn_observation IS NOT NULL`,
    );

    for (const row of notes.rows) {
      if (!crypto.needsReencryption(row.cn_observation)) continue;
      const aad = clinicalNoteAad(row.app_id, row.psy_id);
      const plaintext = crypto.decrypt(row.cn_observation, aad);
      const encrypted = crypto.encrypt(plaintext, aad);
      if (!dryRun) {
        await client.query(
          `UPDATE public.clinical_notes SET cn_observation = $1 WHERE cn_id = $2`,
          [encrypted, row.cn_id],
        );
      }
      summary.clinicalNotesUpdated += 1;
    }

    // 2. appointments (app_reason, app_discard_reason, app_referral_reason)
    const appointments = await client.query<{
      app_id: number;
      app_reason: string | null;
      app_discard_reason: string | null;
      app_referral_reason: string | null;
    }>(
      `SELECT app_id, app_reason, app_discard_reason, app_referral_reason
       FROM public.appointments
       WHERE app_reason IS NOT NULL
          OR app_discard_reason IS NOT NULL
          OR app_referral_reason IS NOT NULL`,
    );

    for (const row of appointments.rows) {
      const needsReason = crypto.needsReencryption(row.app_reason);
      const needsDiscard = crypto.needsReencryption(row.app_discard_reason);
      const needsReferral = crypto.needsReencryption(row.app_referral_reason);
      if (!needsReason && !needsDiscard && !needsReferral) continue;

      const nextReason = needsReason
        ? crypto.encryptNullable(
            crypto.decryptNullable(row.app_reason, FIELD_AAD.APPOINTMENT_REASON),
            FIELD_AAD.APPOINTMENT_REASON,
          )
        : row.app_reason;
      const nextDiscard = needsDiscard
        ? crypto.encryptNullable(
            crypto.decryptNullable(
              row.app_discard_reason,
              FIELD_AAD.APPOINTMENT_DISCARD_REASON,
            ),
            FIELD_AAD.APPOINTMENT_DISCARD_REASON,
          )
        : row.app_discard_reason;
      const nextReferral = needsReferral
        ? crypto.encryptNullable(
            crypto.decryptNullable(
              row.app_referral_reason,
              FIELD_AAD.APPOINTMENT_REFERRAL_REASON,
            ),
            FIELD_AAD.APPOINTMENT_REFERRAL_REASON,
          )
        : row.app_referral_reason;

      if (!dryRun) {
        await client.query(
          `UPDATE public.appointments
           SET app_reason = $1,
               app_discard_reason = $2,
               app_referral_reason = $3
           WHERE app_id = $4`,
          [nextReason, nextDiscard, nextReferral, row.app_id],
        );
      }
      summary.appointmentsUpdated += 1;
    }

    // 3. care_packages (cp_suggestion_comment, cp_rejection_reason, cp_close_reason)
    const packages = await client.query<{
      cp_id: number;
      cp_suggestion_comment: string | null;
      cp_rejection_reason: string | null;
      cp_close_reason: string | null;
    }>(
      `SELECT cp_id, cp_suggestion_comment, cp_rejection_reason, cp_close_reason
       FROM public.care_packages
       WHERE cp_suggestion_comment IS NOT NULL
          OR cp_rejection_reason IS NOT NULL
          OR cp_close_reason IS NOT NULL`,
    );

    for (const row of packages.rows) {
      const needsComment = crypto.needsReencryption(row.cp_suggestion_comment);
      const needsRejection = crypto.needsReencryption(row.cp_rejection_reason);
      const needsClose = crypto.needsReencryption(row.cp_close_reason);
      if (!needsComment && !needsRejection && !needsClose) continue;

      const nextComment = needsComment
        ? crypto.encryptNullable(
            crypto.decryptNullable(
              row.cp_suggestion_comment,
              FIELD_AAD.CARE_PACKAGE_SUGGESTION_COMMENT,
            ),
            FIELD_AAD.CARE_PACKAGE_SUGGESTION_COMMENT,
          )
        : row.cp_suggestion_comment;
      const nextRejection = needsRejection
        ? crypto.encryptNullable(
            crypto.decryptNullable(
              row.cp_rejection_reason,
              FIELD_AAD.CARE_PACKAGE_REJECTION_REASON,
            ),
            FIELD_AAD.CARE_PACKAGE_REJECTION_REASON,
          )
        : row.cp_rejection_reason;
      const nextClose = needsClose
        ? crypto.encryptNullable(
            crypto.decryptNullable(
              row.cp_close_reason,
              FIELD_AAD.CARE_PACKAGE_CLOSE_REASON,
            ),
            FIELD_AAD.CARE_PACKAGE_CLOSE_REASON,
          )
        : row.cp_close_reason;

      if (!dryRun) {
        await client.query(
          `UPDATE public.care_packages
           SET cp_suggestion_comment = $1,
               cp_rejection_reason = $2,
               cp_close_reason = $3
           WHERE cp_id = $4`,
          [nextComment, nextRejection, nextClose, row.cp_id],
        );
      }
      summary.carePackagesUpdated += 1;
    }

    // 4. person.per_vulnerabilities
    const persons = await client.query<{
      per_id: number;
      per_vulnerabilities: string[] | null;
    }>(
      `SELECT per_id, per_vulnerabilities
       FROM public.person
       WHERE per_vulnerabilities IS NOT NULL
         AND cardinality(per_vulnerabilities) > 0`,
    );

    for (const row of persons.rows) {
      const current = row.per_vulnerabilities;
      if (
        !current ||
        !current.some((item: string) => crypto.needsReencryption(item))
      ) {
        continue;
      }
      const aad = personVulnerabilitiesAad(row.per_id);
      const decrypted = crypto.decryptArray(current, aad);
      const encrypted = crypto.encryptArray(decrypted, aad);
      if (!dryRun) {
        await client.query(
          `UPDATE public.person
           SET per_vulnerabilities = $1::text[]
           WHERE per_id = $2`,
          [encrypted, row.per_id],
        );
      }
      summary.personsUpdated += 1;
    }

    // 5. email_outbox (email_to, email_subject, email_text, email_html)
    const emails = await client.query<{
      email_id: number;
      email_to: string | null;
      email_subject: string | null;
      email_text: string | null;
      email_html: string | null;
    }>(
      `SELECT email_id, email_to, email_subject, email_text, email_html
       FROM public.email_outbox
       WHERE email_to IS NOT NULL
          OR email_subject IS NOT NULL
          OR email_text IS NOT NULL
          OR email_html IS NOT NULL`,
    );

    for (const row of emails.rows) {
      const needsTo = crypto.needsReencryption(row.email_to);
      const needsSubject = crypto.needsReencryption(row.email_subject);
      const needsText = crypto.needsReencryption(row.email_text);
      const needsHtml = crypto.needsReencryption(row.email_html);
      if (!needsTo && !needsSubject && !needsText && !needsHtml) continue;

      const nextTo = needsTo
        ? crypto.encryptNullable(
            crypto.decryptNullable(row.email_to, FIELD_AAD.EMAIL_OUTBOX_TO),
            FIELD_AAD.EMAIL_OUTBOX_TO,
          )
        : row.email_to;
      const nextSubject = needsSubject
        ? crypto.encryptNullable(
            crypto.decryptNullable(
              row.email_subject,
              FIELD_AAD.EMAIL_OUTBOX_SUBJECT,
            ),
            FIELD_AAD.EMAIL_OUTBOX_SUBJECT,
          )
        : row.email_subject;
      const nextText = needsText
        ? crypto.encryptNullable(
            crypto.decryptNullable(row.email_text, FIELD_AAD.EMAIL_OUTBOX_TEXT),
            FIELD_AAD.EMAIL_OUTBOX_TEXT,
          )
        : row.email_text;
      const nextHtml = needsHtml
        ? crypto.encryptNullable(
            crypto.decryptNullable(row.email_html, FIELD_AAD.EMAIL_OUTBOX_HTML),
            FIELD_AAD.EMAIL_OUTBOX_HTML,
          )
        : row.email_html;

      if (!dryRun) {
        await client.query(
          `UPDATE public.email_outbox
           SET email_to = $1,
               email_subject = $2,
               email_text = $3,
               email_html = $4
           WHERE email_id = $5`,
          [nextTo, nextSubject, nextText, nextHtml, row.email_id],
        );
      }
      summary.emailOutboxUpdated += 1;
    }

    if (!dryRun) {
      await client.query('COMMIT');
    }

    return summary;
  } catch (error) {
    if (!dryRun) {
      await client.query('ROLLBACK');
    }
    throw error;
  }
}

async function runCli(): Promise<void> {
  const dryRun = process.argv.includes('--dry-run');
  const crypto = CryptoService.fromConfig({
    dataEncryptionKeys: process.env.DATA_ENCRYPTION_KEYS,
    activeKeyId: process.env.DATA_ENCRYPTION_ACTIVE_KEY_ID,
    blindIndexKey: process.env.BLIND_INDEX_KEY,
  });

  const config = appConfig();
  const dataSource = new DataSource({
    type: 'postgres',
    host: process.env.DATABASE_HOST,
    port: Number(process.env.DATABASE_PORT ?? 5432),
    username: process.env.DATABASE_USERNAME,
    password: process.env.DATABASE_PASSWORD,
    database: process.env.DATABASE_NAME,
    ssl: 'ssl' in config ? config.ssl : false,
  });

  await dataSource.initialize();
  const queryRunner = dataSource.createQueryRunner();
  await queryRunner.connect();

  const client: MigrationDbClient = {
    async query<T = Record<string, unknown>>(
      sql: string,
      params?: unknown[],
    ): Promise<{ rows: T[] }> {
      const result = (await queryRunner.query(sql, params)) as T[] | undefined;
      return { rows: Array.isArray(result) ? result : [] };
    },
  };

  try {
    const summary = await migrateEncryptedFields(client, crypto, { dryRun });
    console.info(
      `[crypto:migrate] ${dryRun ? 'DRY-RUN completed' : 'Migration committed'} (activeKeyId=${summary.activeKeyId}):`,
      JSON.stringify(summary),
    );
  } finally {
    await queryRunner.release();
    await dataSource.destroy();
  }
}

const isDirectExecution =
  process.argv[1]?.endsWith('migrate-encrypted-fields.js') ||
  process.argv[1]?.endsWith('migrate-encrypted-fields.ts');

if (isDirectExecution) {
  runCli().catch((error) => {
    console.error('[crypto:migrate] Failed:', (error as Error).message);
    process.exitCode = 1;
  });
}
