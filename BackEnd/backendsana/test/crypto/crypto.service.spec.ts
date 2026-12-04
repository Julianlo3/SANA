import { randomBytes } from 'node:crypto';
import { describe, expect, it } from 'vitest';
import {
  clinicalNoteAad,
  ENCRYPTION_PREFIX,
  FIELD_AAD,
} from '../../src/crypto/crypto.constants.js';
import {
  decodeKeyMaterial,
  parseBlindIndexKey,
  parseEncryptionKeyRing,
} from '../../src/crypto/crypto-key-ring.js';
import { CryptoService } from '../../src/crypto/crypto.service.js';
import { generateEncryptionEnvSecrets } from '../../src/crypto/keygen.js';

const KEY_V1_B64 = randomBytes(32).toString('base64');
const KEY_V2_HEX = randomBytes(32).toString('hex');
const BLIND_KEY_B64 = randomBytes(32).toString('base64');

describe('crypto-key-ring', () => {
  it('parses base64 and hex 256-bit keys and supports key rotation rings', () => {
    const ring = parseEncryptionKeyRing(`v2:${KEY_V2_HEX},v1:${KEY_V1_B64}`);

    expect(ring.activeKeyId).toBe('v2');
    expect(ring.keys.size).toBe(2);
    expect(ring.keys.get('v1')?.length).toBe(32);
    expect(ring.keys.get('v2')?.length).toBe(32);
  });

  it('allows overriding the active key ID explicitly', () => {
    const ring = parseEncryptionKeyRing(
      `v2:${KEY_V2_HEX},v1:${KEY_V1_B64}`,
      'v1',
    );
    expect(ring.activeKeyId).toBe('v1');
  });

  it('rejects malformed keys, duplicate IDs, wrong key lengths, and unknown activeKeyId', () => {
    expect(() => parseEncryptionKeyRing('')).toThrow();
    expect(() => parseEncryptionKeyRing('invalid-without-colon')).toThrow();
    expect(() => parseEncryptionKeyRing(`v1:${KEY_V1_B64},v1:${KEY_V2_HEX}`)).toThrow(
      /Duplicate encryption keyId/,
    );
    expect(() =>
      parseEncryptionKeyRing(`v1:${randomBytes(16).toString('base64')}`),
    ).toThrow(/32 bytes/);
    expect(() =>
      parseEncryptionKeyRing(`v1:${KEY_V1_B64}`, 'v99'),
    ).toThrow(/does not match any key/);
    expect(() => decodeKeyMaterial('not-valid-key!!!', 'TEST')).toThrow();
    expect(() => parseBlindIndexKey(randomBytes(16).toString('base64'))).toThrow(
      /32 bytes/,
    );
  });
});

describe('CryptoService', () => {
  it('encrypts with AES-256-GCM using unique IVs and decrypts with matching AAD', () => {
    const crypto = CryptoService.fromConfig({
      dataEncryptionKeys: `v1:${KEY_V1_B64}`,
    });

    const aad = clinicalNoteAad(10, 42);
    const plaintext = 'Paciente refiere ansiedad moderada durante la última semana.';

    const cipherA = crypto.encrypt(plaintext, aad);
    const cipherB = crypto.encrypt(plaintext, aad);

    expect(cipherA.startsWith(`${ENCRYPTION_PREFIX}v1:`)).toBe(true);
    expect(cipherA).not.toBe(plaintext);
    expect(cipherA).not.toBe(cipherB);
    expect(crypto.decrypt(cipherA, aad)).toBe(plaintext);
    expect(crypto.decrypt(cipherB, aad)).toBe(plaintext);
  });

  it('rejects tampered ciphertexts or ciphertexts replayed under a different AAD', () => {
    const crypto = CryptoService.fromConfig({
      dataEncryptionKeys: `v1:${KEY_V1_B64}`,
    });

    const sealed = crypto.encrypt(
      'Nota confidencial del paciente A',
      clinicalNoteAad(10, 42),
    );

    // Replay under another appointment or psychologist must fail GCM verification.
    expect(() =>
      crypto.decrypt(sealed, clinicalNoteAad(11, 42)),
    ).toThrow();
    expect(() =>
      crypto.decrypt(sealed, clinicalNoteAad(10, 99)),
    ).toThrow();

    // Flipping a bit in the ciphertext must fail authentication.
    const parts = sealed.split(':');
    const rawCt = Buffer.from(parts[5], 'base64');
    rawCt[0] = rawCt[0] ^ 0xff;
    parts[5] = rawCt.toString('base64');
    expect(() => crypto.decrypt(parts.join(':'), clinicalNoteAad(10, 42))).toThrow();
  });

  it('supports seamless key rotation and detects values requiring re-encryption', () => {
    const cryptoV1 = CryptoService.fromConfig({
      dataEncryptionKeys: `v1:${KEY_V1_B64}`,
    });
    const sealedWithV1 = cryptoV1.encrypt(
      'Motivo de consulta',
      FIELD_AAD.APPOINTMENT_REASON,
    );

    const cryptoV2 = CryptoService.fromConfig({
      dataEncryptionKeys: `v2:${KEY_V2_HEX},v1:${KEY_V1_B64}`,
      activeKeyId: 'v2',
    });

    expect(cryptoV2.needsReencryption('texto plano histórico')).toBe(true);
    expect(cryptoV2.needsReencryption(sealedWithV1)).toBe(true);
    expect(
      cryptoV2.decrypt(sealedWithV1, FIELD_AAD.APPOINTMENT_REASON),
    ).toBe('Motivo de consulta');

    const sealedWithV2 = cryptoV2.encrypt(
      'Motivo de consulta',
      FIELD_AAD.APPOINTMENT_REASON,
    );
    expect(sealedWithV2.startsWith(`${ENCRYPTION_PREFIX}v2:`)).toBe(true);
    expect(cryptoV2.needsReencryption(sealedWithV2)).toBe(false);
  });

  it('passes through legacy plaintext values on read but fails closed if encrypted value has no key', () => {
    const active = CryptoService.fromConfig({
      dataEncryptionKeys: `v1:${KEY_V1_B64}`,
    });
    const disabled = CryptoService.fromConfig({});

    expect(active.decrypt('valor previo a cifrado', FIELD_AAD.APPOINTMENT_REASON)).toBe(
      'valor previo a cifrado',
    );
    expect(disabled.isEnabled()).toBe(false);

    const sealed = active.encrypt('secreto', FIELD_AAD.APPOINTMENT_REASON);
    expect(() => disabled.decrypt(sealed, FIELD_AAD.APPOINTMENT_REASON)).toThrow(
      /DATA_ENCRYPTION_KEYS is not configured/,
    );
  });

  it('encrypts and decrypts string arrays and computes domain-separated blind indexes', () => {
    const crypto = CryptoService.fromConfig({
      dataEncryptionKeys: `v1:${KEY_V1_B64}`,
      blindIndexKey: BLIND_KEY_B64,
    });

    const tags = ['Población migrante', 'Víctima del conflicto armado'];
    const encryptedTags = crypto.encryptArray(tags, 'person.per_vulnerabilities:per=5');
    expect(encryptedTags).toHaveLength(2);
    expect(encryptedTags?.every((t) => crypto.isEncrypted(t))).toBe(true);
    expect(
      crypto.decryptArray(encryptedTags, 'person.per_vulnerabilities:per=5'),
    ).toEqual(tags);

    const emailHashA = crypto.blindIndex('ana@example.com', 'person.per_email');
    const emailHashB = crypto.blindIndex('ana@example.com', 'person.per_email');
    const donorHash = crypto.blindIndex('ana@example.com', 'donors.dono_email');

    expect(emailHashA).toMatch(/^[0-9a-f]{64}$/);
    expect(emailHashA).toBe(emailHashB);
    expect(emailHashA).not.toBe(donorHash);
  });

  it('passes through plaintext when explicitly disabled for non-production test deployments', () => {
    const disabled = CryptoService.fromConfig({
      enabled: false,
      dataEncryptionKeys: `v1:${KEY_V1_B64}`,
    });

    expect(disabled.isEnabled()).toBe(false);
    expect(disabled.encrypt('dato de prueba', FIELD_AAD.APPOINTMENT_REASON)).toBe(
      'dato de prueba',
    );
  });

  it('generates Render secret keys compatible with key ring validation', () => {
    const generated = generateEncryptionEnvSecrets('v3');
    const ring = parseEncryptionKeyRing(generated.dataEncryptionKeysEnv, generated.keyId);
    const blindKey = parseBlindIndexKey(generated.blindIndexKey);

    expect(ring.activeKeyId).toBe('v3');
    expect(ring.keys.get('v3')?.length).toBe(32);
    expect(blindKey?.length).toBe(32);
  });
});
