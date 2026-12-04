import {
  createCipheriv,
  createDecipheriv,
  createHmac,
  hkdfSync,
  randomBytes,
} from 'node:crypto';
import { Injectable, Logger, Optional } from '@nestjs/common';
import { ConfigService } from '@nestjs/config';
import {
  ENCRYPTION_ALGORITHM,
  ENCRYPTION_AUTH_TAG_BYTES,
  ENCRYPTION_IV_BYTES,
  ENCRYPTION_KEY_BYTES,
  ENCRYPTION_PREFIX,
} from './crypto.constants.js';
import {
  parseBlindIndexKey,
  parseEncryptionKeyRing,
  type EncryptionKeyRing,
} from './crypto-key-ring.js';

/** Configuration values accepted by {@link CryptoService.fromConfig}. */
export interface CryptoServiceConfig {
  /** Whether application-level encryption is enabled (defaults to true). */
  enabled?: boolean;
  /** Comma-separated versioned keys (`v1:<base64_or_hex>`). */
  dataEncryptionKeys?: string;
  /** Optional key ID to use for new encryptions (defaults to first key). */
  activeKeyId?: string;
  /** Optional dedicated 256-bit HMAC key for blind indexing. */
  blindIndexKey?: string;
}

/**
 * Application-level authenticated encryption service (AES-256-GCM) backed by
 * secret environment variables (for example Render Environment Secrets) so
 * database administrators in Neon cannot read classified fields.
 */
@Injectable()
export class CryptoService {
  private readonly logger = new Logger(CryptoService.name);
  private readonly keyRing: EncryptionKeyRing | null;
  private readonly blindIndexKey: Buffer | null;

  constructor(@Optional() configService?: ConfigService) {
    const rawEnabled =
      configService?.get<boolean | string>('ENABLE_DATA_ENCRYPTION') ??
      process.env.ENABLE_DATA_ENCRYPTION;
    const enabled =
      rawEnabled === undefined || rawEnabled === ''
        ? true
        : String(rawEnabled).toLowerCase() !== 'false';
    const nodeEnv =
      configService?.get<string>('NODE_ENV') ?? process.env.NODE_ENV;

    if (!enabled && nodeEnv === 'production') {
      throw new Error(
        'ENABLE_DATA_ENCRYPTION cannot be false when NODE_ENV=production',
      );
    }

    const rawKeys =
      configService?.get<string>('DATA_ENCRYPTION_KEYS') ??
      process.env.DATA_ENCRYPTION_KEYS;
    const explicitActiveKeyId =
      configService?.get<string>('DATA_ENCRYPTION_ACTIVE_KEY_ID') ??
      process.env.DATA_ENCRYPTION_ACTIVE_KEY_ID;
    const rawBlindIndexKey =
      configService?.get<string>('BLIND_INDEX_KEY') ??
      process.env.BLIND_INDEX_KEY;

    const initialized = CryptoService.initializeKeys({
      enabled,
      dataEncryptionKeys: rawKeys,
      activeKeyId: explicitActiveKeyId,
      blindIndexKey: rawBlindIndexKey,
    });
    this.keyRing = initialized.keyRing;
    this.blindIndexKey = initialized.blindIndexKey;

    if (!enabled && process.env.GENERATE_OPENAPI !== 'true') {
      this.logger.warn(
        'Field-level encryption is explicitly disabled via ENABLE_DATA_ENCRYPTION=false (allowed only outside production).',
      );
    } else if (!this.keyRing && process.env.GENERATE_OPENAPI !== 'true') {
      this.logger.warn(
        'DATA_ENCRYPTION_KEYS is not configured; field-level encryption is running in passthrough mode (allowed only outside production/SSL).',
      );
    }
  }

  /**
   * Builds a standalone {@link CryptoService} instance from explicit config,
   * useful for unit tests and CLI migration scripts.
   * @param config Explicit secret configuration.
   * @returns A configured {@link CryptoService} instance.
   */
  static fromConfig(config: CryptoServiceConfig): CryptoService {
    const instance = Object.create(CryptoService.prototype) as CryptoService;
    const initialized = CryptoService.initializeKeys(config);
    Object.assign(instance, {
      logger: new Logger(CryptoService.name),
      keyRing: initialized.keyRing,
      blindIndexKey: initialized.blindIndexKey,
    });
    return instance;
  }

  private static initializeKeys(config: CryptoServiceConfig): {
    keyRing: EncryptionKeyRing | null;
    blindIndexKey: Buffer | null;
  } {
    if (config.enabled === false) {
      return { keyRing: null, blindIndexKey: null };
    }
    const trimmedKeys = config.dataEncryptionKeys?.trim();
    const keyRing = trimmedKeys
      ? parseEncryptionKeyRing(trimmedKeys, config.activeKeyId)
      : null;
    const explicitBlindIndexKey = parseBlindIndexKey(config.blindIndexKey);

    let blindIndexKey = explicitBlindIndexKey;
    if (!blindIndexKey && keyRing) {
      const activeKey = keyRing.keys.get(keyRing.activeKeyId)!;
      blindIndexKey = Buffer.from(
        hkdfSync(
          'sha256',
          activeKey,
          Buffer.from('sana-blind-index-salt-v1', 'utf8'),
          Buffer.from('sana-blind-index-key', 'utf8'),
          ENCRYPTION_KEY_BYTES,
        ),
      );
    }

    return { keyRing, blindIndexKey };
  }

  /**
   * Indicates whether encryption keys are loaded and active.
   * @returns True when field-level encryption is active.
   */
  isEnabled(): boolean {
    return this.keyRing !== null;
  }

  /**
   * Returns the active key identifier used for new encryptions, or null if disabled.
   * @returns Active key ID or null.
   */
  getActiveKeyId(): string | null {
    return this.keyRing?.activeKeyId ?? null;
  }

  /**
   * Checks whether a stored database string uses the SANA encrypted envelope format.
   * @param value The stored string value.
   * @returns True if the value has the encrypted envelope prefix.
   */
  isEncrypted(value: string | null | undefined): boolean {
    return typeof value === 'string' && value.startsWith(ENCRYPTION_PREFIX);
  }

  /**
   * Determines whether a stored value needs encryption or key-rotation re-encryption.
   * @param value The stored value from the database.
   * @returns True when the value is plaintext or encrypted under a non-active key ID.
   */
  needsReencryption(value: string | null | undefined): boolean {
    if (value === null || value === undefined || !this.keyRing) {
      return false;
    }
    if (!this.isEncrypted(value)) {
      return true;
    }
    const rest = value.slice(ENCRYPTION_PREFIX.length);
    const keyId = rest.split(':', 1)[0];
    return keyId !== this.keyRing.activeKeyId;
  }

  /**
   * Encrypts a plaintext string with AES-256-GCM bound to the provided AAD.
   * Returns plaintext unchanged only when encryption is disabled in local non-SSL dev.
   * @param plaintext The sensitive plaintext to protect.
   * @param aad Additional authenticated data identifying the field/record context.
   * @returns Encrypted envelope string.
   */
  encrypt(plaintext: string, aad: string): string {
    if (!this.keyRing) {
      return plaintext;
    }

    const keyId = this.keyRing.activeKeyId;
    const key = this.keyRing.keys.get(keyId)!;
    const iv = randomBytes(ENCRYPTION_IV_BYTES);
    const cipher = createCipheriv(ENCRYPTION_ALGORITHM, key, iv, {
      authTagLength: ENCRYPTION_AUTH_TAG_BYTES,
    });
    cipher.setAAD(Buffer.from(aad, 'utf8'));

    const ciphertext = Buffer.concat([
      cipher.update(plaintext, 'utf8'),
      cipher.final(),
    ]);
    const authTag = cipher.getAuthTag();

    return [
      ENCRYPTION_PREFIX + keyId,
      iv.toString('base64'),
      authTag.toString('base64'),
      ciphertext.toString('base64'),
    ].join(':');
  }

  /**
   * Encrypts a nullable string, preserving null and undefined as null.
   * @param plaintext The nullable plaintext.
   * @param aad Additional authenticated data.
   * @returns Encrypted envelope or null.
   */
  encryptNullable(
    plaintext: string | null | undefined,
    aad: string,
  ): string | null {
    if (plaintext === null || plaintext === undefined) {
      return null;
    }
    return this.encrypt(plaintext, aad);
  }

  /**
   * Decrypts a stored envelope with AES-256-GCM and verifies its AAD and auth tag.
   * Legacy plaintext strings without the `enc:v1:` prefix are returned as-is to
   * allow zero-downtime migration of pre-existing rows.
   * @param stored The stored database value.
   * @param aad Additional authenticated data expected for this field/record.
   * @returns Decrypted plaintext string.
   */
  decrypt(stored: string, aad: string): string {
    if (!this.isEncrypted(stored)) {
      return stored;
    }
    if (!this.keyRing) {
      throw new Error(
        'Cannot decrypt encrypted field because DATA_ENCRYPTION_KEYS is not configured',
      );
    }

    const payload = stored.slice(ENCRYPTION_PREFIX.length);
    const parts = payload.split(':');
    if (parts.length !== 4) {
      throw new Error('Malformed encrypted payload envelope');
    }

    const [keyId, ivBase64, authTagBase64, ciphertextBase64] = parts;
    const key = this.keyRing.keys.get(keyId);
    if (!key) {
      throw new Error(`Unknown encryption keyId "${keyId}"`);
    }

    const iv = Buffer.from(ivBase64, 'base64');
    const authTag = Buffer.from(authTagBase64, 'base64');
    const ciphertext = Buffer.from(ciphertextBase64, 'base64');

    if (iv.length !== ENCRYPTION_IV_BYTES) {
      throw new Error('Invalid initialization vector length in encrypted payload');
    }
    if (authTag.length !== ENCRYPTION_AUTH_TAG_BYTES) {
      throw new Error('Invalid authentication tag length in encrypted payload');
    }

    const decipher = createDecipheriv(ENCRYPTION_ALGORITHM, key, iv, {
      authTagLength: ENCRYPTION_AUTH_TAG_BYTES,
    });
    decipher.setAAD(Buffer.from(aad, 'utf8'));
    decipher.setAuthTag(authTag);

    const plaintext = Buffer.concat([
      decipher.update(ciphertext),
      decipher.final(),
    ]);
    return plaintext.toString('utf8');
  }

  /**
   * Decrypts a nullable string, preserving null and undefined as null.
   * @param stored The nullable stored value.
   * @param aad Additional authenticated data.
   * @returns Decrypted plaintext or null.
   */
  decryptNullable(
    stored: string | null | undefined,
    aad: string,
  ): string | null {
    if (stored === null || stored === undefined) {
      return null;
    }
    return this.decrypt(stored, aad);
  }

  /**
   * Encrypts every element in a nullable string array using the provided AAD.
   * @param values The nullable string array.
   * @param aad Additional authenticated data.
   * @returns Array of encrypted strings, or null when input is null/undefined.
   */
  encryptArray(
    values: string[] | null | undefined,
    aad: string,
  ): string[] | null {
    if (values === null || values === undefined) {
      return null;
    }
    return values.map((item) => this.encrypt(item, aad));
  }

  /**
   * Decrypts every element in a nullable string array using the provided AAD.
   * @param values The nullable stored string array.
   * @param aad Additional authenticated data.
   * @returns Array of decrypted strings, or null when input is null/undefined.
   */
  decryptArray(
    values: string[] | null | undefined,
    aad: string,
  ): string[] | null {
    if (values === null || values === undefined) {
      return null;
    }
    return values.map((item) => this.decrypt(item, aad));
  }

  /**
   * Computes a deterministic, domain-separated HMAC-SHA256 blind index for exact
   * lookup or uniqueness constraints on encrypted PII columns.
   * @param normalizedValue The normalized value (e.g. lowercased email or document ID).
   * @param scope Field scope (e.g. `person.per_email`).
   * @returns 64-character lowercase hex digest.
   */
  blindIndex(normalizedValue: string, scope: string): string {
    if (!this.blindIndexKey) {
      throw new Error(
        'Cannot compute blind index because BLIND_INDEX_KEY / DATA_ENCRYPTION_KEYS is not configured',
      );
    }
    return createHmac('sha256', this.blindIndexKey)
      .update(`${scope}:${normalizedValue}`, 'utf8')
      .digest('hex');
  }
}
