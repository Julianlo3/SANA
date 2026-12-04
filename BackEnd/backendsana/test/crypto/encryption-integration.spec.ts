import { randomBytes } from 'node:crypto';
import { describe, expect, it, vi } from 'vitest';
import type { DataSource, EntityManager } from 'typeorm';
import { AppointmentsRepository } from '../../src/appointments/appointments.repository.js';
import { CarePackagesService } from '../../src/care-packages/care-packages.service.js';
import { ClinicalNotesRepository } from '../../src/clinical-notes/clinical-notes.repository.js';
import { ConsultantsService } from '../../src/consultants/consultants.service.js';
import {
  clinicalNoteAad,
  ENCRYPTION_PREFIX,
  FIELD_AAD,
  personVulnerabilitiesAad,
} from '../../src/crypto/crypto.constants.js';
import { CryptoService } from '../../src/crypto/crypto.service.js';
import {
  migrateEncryptedFields,
  type MigrationDbClient,
} from '../../src/crypto/migrate-encrypted-fields.js';
import { EmailRepository } from '../../src/email/email.repository.js';
import { Person } from '../../src/users/entities/person.entity.js';
import { UsersService } from '../../src/users/users.service.js';

const KEY_V1 = randomBytes(32).toString('base64');
const KEY_V2 = randomBytes(32).toString('base64');

function createCrypto(keys = `v1:${KEY_V1}`, activeKeyId?: string) {
  return CryptoService.fromConfig({
    dataEncryptionKeys: keys,
    activeKeyId,
  });
}

describe('Application-level encryption across SANA persistence layer', () => {
  it('encrypts clinical notes on create and decrypts on read with record-bound AAD', async () => {
    const crypto = createCrypto();
    const dataSource = { query: vi.fn() };
    const repo = new ClinicalNotesRepository(dataSource as never, crypto);

    dataSource.query.mockResolvedValueOnce([{ cn_id: 99 }]);
    await repo.create({
      appId: 12,
      psyId: 7,
      cnObservation: 'Sesión inicial: síntomas de insomnio severo.',
      cnTermsAccepted: true,
    });

    const storedObservation = dataSource.query.mock.calls[0][1][2] as string;
    expect(storedObservation.startsWith(ENCRYPTION_PREFIX)).toBe(true);
    expect(storedObservation).not.toContain('insomnio');

    dataSource.query.mockResolvedValueOnce([
      {
        cnId: 99,
        appId: 12,
        psyId: 7,
        cnObservation: storedObservation,
        cnTermsAccepted: true,
        cnCreatedAt: new Date(),
      },
    ]);

    const found = await repo.findById(99, 7);
    expect(found?.cnObservation).toBe(
      'Sesión inicial: síntomas de insomnio severo.',
    );
  });

  it('encrypts appointment reasons/discard/referrals and decrypts them for psychologists', async () => {
    const crypto = createCrypto();
    const manager = { query: vi.fn() };
    const dataSource = {
      query: vi.fn(),
      transaction: vi.fn(async (cb: (m: typeof manager) => unknown) => cb(manager)),
    };
    const repo = new AppointmentsRepository(dataSource as never, crypto);

    dataSource.query.mockResolvedValueOnce([{ app_id: 55 }]);
    await repo.create({
      requesterId: 10,
      patientPersonId: 10,
      patientDependentId: null,
      appType: 'virtual',
      appReason: 'Episodios de pánico en el trabajo',
    });

    const storedReason = dataSource.query.mock.calls[0][1][4] as string;
    expect(storedReason.startsWith(ENCRYPTION_PREFIX)).toBe(true);
    expect(storedReason).not.toContain('pánico');

    manager.query
      .mockResolvedValueOnce({ rowCount: 1 })
      .mockResolvedValueOnce([]);
    await repo.discard(55, 'Motivo confidencial de descarte');
    const storedDiscard = manager.query.mock.calls[0][1][0] as string;
    expect(storedDiscard.startsWith(ENCRYPTION_PREFIX)).toBe(true);
    expect(storedDiscard).not.toContain('confidencial');

    dataSource.query.mockResolvedValueOnce([
      {
        appId: 55,
        appState: 'confirmada',
        appKind: 'valoracion',
        carePackageId: null,
        appType: 'virtual',
        appDate: null,
        appDuration: 60,
        appDiscardReason: storedDiscard,
        appReason: storedReason,
        appCreatedAt: new Date().toISOString(),
        requesterId: 10,
        requesterName: 'Paciente',
        requesterCardType: 'CC',
        requesterIdentityDocument: '123',
        requesterContactNumber: '300',
        requesterEmail: 'p@example.com',
        patientType: 'self',
        patientName: 'Paciente',
        patientIdentityDocument: '123',
        patientBirthdate: '1990-01-01',
        patientGender: 'F',
        psychologistId: 7,
        psychologistName: 'Dra. Demo',
        secretaryName: null,
        relationshipDescription: null,
        calendarEventId: null,
        referralReason: crypto.encrypt(
          'Remisión a terapia familiar',
          FIELD_AAD.APPOINTMENT_REFERRAL_REASON,
        ),
      },
    ]);

    const row = await repo.findByIdForPsychologist(55);
    expect(row?.appReason).toBe('Episodios de pánico en el trabajo');
    expect(row?.appDiscardReason).toBe('Motivo confidencial de descarte');
    expect(row?.referralReason).toBe('Remisión a terapia familiar');
  });

  it('encrypts and decrypts care package comments and close/rejection reasons', async () => {
    const crypto = createCrypto();
    const queryMock = vi.fn();
    const db = {
      query: queryMock,
      transaction: vi.fn(async (cb: (m: { query: typeof queryMock }) => unknown) =>
        cb({ query: queryMock }),
      ),
    };
    const service = new CarePackagesService(
      db as never,
      { findAvailability: vi.fn() } as never,
      crypto,
    );

    queryMock.mockResolvedValueOnce([
      {
        id: 1,
        state: 'activo',
        sessionLimit: 6,
        priority: 'alta',
        suggestionComment: crypto.encrypt(
          'Requiere seguimiento semanal por duelo',
          FIELD_AAD.CARE_PACKAGE_SUGGESTION_COMMENT,
        ),
        rejectionReason: null,
        closeReason: crypto.encrypt(
          'Alta clínica por cumplimiento de objetivos',
          FIELD_AAD.CARE_PACKAGE_CLOSE_REASON,
        ),
        psychologistId: 7,
        patientPersonId: 10,
        patientDependentId: null,
      },
    ]);

    const pkg = await service.find(1);
    expect(pkg.suggestionComment).toBe('Requiere seguimiento semanal por duelo');
    expect(pkg.closeReason).toBe('Alta clínica por cumplimiento de objetivos');
  });

  it('decrypts appointment reason and clinical notes in ConsultantsService.findFullForPsychologist', async () => {
    const crypto = createCrypto();
    const dataSource = { query: vi.fn() };
    const service = new ConsultantsService(
      {} as never,
      {} as never,
      {} as never,
      {} as never,
      {} as never,
      dataSource as never,
      crypto,
    );

    dataSource.query
      .mockResolvedValueOnce([
        {
          id: 41,
          fullName: 'Consultante',
          identityDocument: '123',
          email: 'c@example.com',
          phone: '300',
          residence: null,
          status: 'active',
          assignedPsychologistId: 82,
          assignedPsychologistName: null,
          lastAppointmentAt: new Date(),
          appointmentCount: 1,
          completedAppointmentCount: 1,
          waitingAppointmentCount: 0,
        },
      ])
      .mockResolvedValueOnce([
        {
          appId: 17,
          appState: 'realizada',
          appDate: new Date(),
          appDuration: 60,
          appReason: crypto.encrypt('Motivo cifrado', FIELD_AAD.APPOINTMENT_REASON),
          patientType: 'self',
          patientName: 'Consultante',
          patientDependentId: null,
          psychologistName: 'Psicóloga',
          cnId: 5,
          cnObservation: crypto.encrypt(
            'Evolución clínica cifrada',
            clinicalNoteAad(17, 82),
          ),
          cnCreatedAt: new Date(),
        },
      ]);

    const record = await service.findFullForPsychologist(41, 82);
    expect(record.appointments[0].reason).toBe('Motivo cifrado');
    expect(record.appointments[0].clinicalNotes[0].observation).toBe(
      'Evolución clínica cifrada',
    );
    expect(record.careRecords[0].observation).toBe('Evolución clínica cifrada');
  });

  it('encrypts person vulnerabilities on profile update and decrypts on profile read', async () => {
    const crypto = createCrypto();
    const person: Person = Object.assign(new Person(), {
      perId: 84,
      perName: 'Ana',
      perCardType: 'CC',
      perIdentityDocument: '12345678',
      perEmail: 'ana@example.com',
      perContactNumber: '3001234567',
      perState: 'activo',
      perUpdateDate: null,
      perCreatedBy: null,
      perBirthdate: '1990-01-01',
      perGender: 'F',
      perCreatedAt: new Date(),
      perResidenceZone: 'Campoalegre',
      perVulnerabilities: null as string[] | null,
    });
    const manager = {
      findOneBy: vi.fn().mockResolvedValue(person),
      save: vi.fn(async (p: Person) => p),
    };
    const dataSource = {
      manager: { findOneBy: vi.fn().mockResolvedValue(person) },
      transaction: vi.fn(async (op: (m: EntityManager) => unknown) =>
        op(manager as unknown as EntityManager),
      ),
    };
    const service = new UsersService(
      {} as never,
      {} as never,
      {} as never,
      {} as never,
      dataSource as unknown as DataSource,
      {} as never,
      undefined,
      crypto,
    );

    const updated = await service.updateOwnProfile(84, ['consultante'], {
      vulnerabilities: ['Población migrante'],
    });

    expect(updated.vulnerabilities).toEqual(['Población migrante']);
    expect(person.perVulnerabilities?.[0].startsWith(ENCRYPTION_PREFIX)).toBe(true);
    expect(person.perVulnerabilities?.[0]).not.toContain('migrante');
    expect(
      crypto.decryptArray(
        person.perVulnerabilities,
        personVulnerabilitiesAad(84),
      ),
    ).toEqual(['Población migrante']);
  });

  it('encrypts email_outbox payload on enqueue and decrypts on claimDue', async () => {
    const crypto = createCrypto();
    const dataSource = { query: vi.fn() };
    const repo = new EmailRepository(dataSource as never, crypto);

    dataSource.query.mockResolvedValueOnce([{ email_id: 77 }]);
    await repo.enqueue({
      to: 'paciente@example.com',
      subject: 'Confirmación de cita',
      text: 'Hola Ana, tu cita es mañana.',
      html: '<p>Hola Ana</p>',
    });

    const [storedTo, storedSubject, storedText, storedHtml] = dataSource.query
      .mock.calls[0][1] as string[];
    expect(storedTo.startsWith(ENCRYPTION_PREFIX)).toBe(true);
    expect(storedSubject.startsWith(ENCRYPTION_PREFIX)).toBe(true);
    expect(storedText.startsWith(ENCRYPTION_PREFIX)).toBe(true);
    expect(storedHtml.startsWith(ENCRYPTION_PREFIX)).toBe(true);
    expect(storedText).not.toContain('Ana');

    dataSource.query.mockResolvedValueOnce([
      [
        {
          email_id: 77,
          email_to: storedTo,
          email_subject: storedSubject,
          email_text: storedText,
          email_html: storedHtml,
          email_attempts: 1,
        },
      ],
      1,
    ]);

    const claimed = await repo.claimDue(5, 300);
    expect(claimed[0]).toMatchObject({
      email_id: 77,
      email_to: 'paciente@example.com',
      email_subject: 'Confirmación de cita',
      email_text: 'Hola Ana, tu cita es mañana.',
      email_html: '<p>Hola Ana</p>',
    });
  });

  it('migrates legacy plaintext rows and supports key rotation idempotently', async () => {
    const cryptoV1 = createCrypto(`v1:${KEY_V1}`);
    const cryptoV2 = createCrypto(`v2:${KEY_V2},v1:${KEY_V1}`, 'v2');

    const dbState = {
      clinicalNotes: [
        { cn_id: 1, app_id: 10, psy_id: 2, cn_observation: 'Nota histórica en claro' },
      ],
      appointments: [
        {
          app_id: 10,
          app_reason: 'Motivo histórico',
          app_discard_reason: null as string | null,
          app_referral_reason: 'Remisión histórica' as string | null,
        },
      ],
      carePackages: [
        {
          cp_id: 3,
          cp_suggestion_comment: 'Sugerencia histórica',
          cp_rejection_reason: null as string | null,
          cp_close_reason: null as string | null,
        },
      ],
      persons: [
        { per_id: 5, per_vulnerabilities: ['Adulto mayor'] },
      ],
      emails: [
        {
          email_id: 8,
          email_to: 'donor@example.com',
          email_subject: 'Gracias',
          email_text: 'Recibimos tu donación',
          email_html: '<p>Gracias</p>',
        },
      ],
    };

    const client = {
      query: vi.fn(async (sql: string, params?: unknown[]) => {
        if (sql === 'BEGIN' || sql === 'COMMIT' || sql === 'ROLLBACK') {
          return { rows: [] };
        }
        if (sql.includes('FROM public.clinical_notes')) {
          return { rows: dbState.clinicalNotes };
        }
        if (sql.includes('UPDATE public.clinical_notes')) {
          dbState.clinicalNotes[0].cn_observation = params![0] as string;
          return { rows: [] };
        }
        if (sql.includes('FROM public.appointments')) {
          return { rows: dbState.appointments };
        }
        if (sql.includes('UPDATE public.appointments')) {
          dbState.appointments[0].app_reason = params![0] as string;
          dbState.appointments[0].app_discard_reason = params![1] as string | null;
          dbState.appointments[0].app_referral_reason = params![2] as string | null;
          return { rows: [] };
        }
        if (sql.includes('FROM public.care_packages')) {
          return { rows: dbState.carePackages };
        }
        if (sql.includes('UPDATE public.care_packages')) {
          dbState.carePackages[0].cp_suggestion_comment = params![0] as string;
          return { rows: [] };
        }
        if (sql.includes('FROM public.person')) {
          return { rows: dbState.persons };
        }
        if (sql.includes('UPDATE public.person')) {
          dbState.persons[0].per_vulnerabilities = params![0] as string[];
          return { rows: [] };
        }
        if (sql.includes('FROM public.email_outbox')) {
          return { rows: dbState.emails };
        }
        if (sql.includes('UPDATE public.email_outbox')) {
          dbState.emails[0].email_to = params![0] as string;
          dbState.emails[0].email_subject = params![1] as string;
          dbState.emails[0].email_text = params![2] as string;
          dbState.emails[0].email_html = params![3] as string;
          return { rows: [] };
        }
        return { rows: [] };
      }),
    } as unknown as MigrationDbClient;

    // Dry run reports counts without modifying DB state.
    const drySummary = await migrateEncryptedFields(client, cryptoV1, { dryRun: true });
    expect(drySummary).toMatchObject({
      dryRun: true,
      clinicalNotesUpdated: 1,
      appointmentsUpdated: 1,
      carePackagesUpdated: 1,
      personsUpdated: 1,
      emailOutboxUpdated: 1,
    });
    expect(dbState.clinicalNotes[0].cn_observation).toBe('Nota histórica en claro');

    // First real run encrypts all plaintext records under v1.
    const runV1 = await migrateEncryptedFields(client, cryptoV1);
    expect(runV1.clinicalNotesUpdated).toBe(1);
    expect(dbState.clinicalNotes[0].cn_observation.startsWith('enc:v1:v1:')).toBe(true);

    // Second run under v1 is a no-op (idempotent).
    const secondRunV1 = await migrateEncryptedFields(client, cryptoV1);
    expect(secondRunV1).toMatchObject({
      clinicalNotesUpdated: 0,
      appointmentsUpdated: 0,
      carePackagesUpdated: 0,
      personsUpdated: 0,
      emailOutboxUpdated: 0,
    });

    // Key rotation run under v2 re-encrypts everything from v1 to v2 without data loss.
    const rotateV2 = await migrateEncryptedFields(client, cryptoV2);
    expect(rotateV2).toMatchObject({
      activeKeyId: 'v2',
      clinicalNotesUpdated: 1,
      appointmentsUpdated: 1,
      carePackagesUpdated: 1,
      personsUpdated: 1,
      emailOutboxUpdated: 1,
    });
    expect(dbState.clinicalNotes[0].cn_observation.startsWith('enc:v1:v2:')).toBe(true);
    expect(
      cryptoV2.decrypt(
        dbState.clinicalNotes[0].cn_observation,
        clinicalNoteAad(10, 2),
      ),
    ).toBe('Nota histórica en claro');
  });
});
