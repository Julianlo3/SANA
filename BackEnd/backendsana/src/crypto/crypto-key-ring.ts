import { ENCRYPTION_KEY_BYTES } from './crypto.constants.js';

const KEY_ID_PATTERN = /^[a-zA-Z0-9_-]{1,32}$/;
const HEX_256_PATTERN = /^[0-9a-fA-F]{64}$/;
const BASE64_PATTERN = /^[A-Za-z0-9+/]+={0,2}$/;

/** Parsed encryption key ring loaded from environment secrets. */
export interface EncryptionKeyRing {
  /** Key identifier used for all new encryptions. */
  activeKeyId: string;
  /** Map of all available decryption keys indexed by key identifier. */
  keys: ReadonlyMap<string, Buffer>;
}

/**
 * Decodes a 256-bit secret key encoded as either 64-character hex or standard base64.
 * @param rawKey The raw secret material from an environment variable.
 * @param label Human-readable label included in validation errors.
 * @returns A 32-byte key buffer.
 */
export function decodeKeyMaterial(rawKey: string, label: string): Buffer {
  const trimmed = rawKey.trim();
  if (!trimmed) {
    throw new Error(`${label} cannot be empty`);
  }

  let decoded: Buffer;
  if (HEX_256_PATTERN.test(trimmed)) {
    decoded = Buffer.from(trimmed, 'hex');
  } else if (BASE64_PATTERN.test(trimmed) && trimmed.length % 4 === 0) {
    decoded = Buffer.from(trimmed, 'base64');
  } else {
    throw new Error(
      `${label} must be a 32-byte key encoded in base64 (44 chars) or hex (64 chars)`,
    );
  }

  if (decoded.length !== ENCRYPTION_KEY_BYTES) {
    throw new Error(
      `${label} must decode to exactly ${ENCRYPTION_KEY_BYTES} bytes (256 bits), received ${decoded.length} bytes`,
    );
  }

  return decoded;
}

/**
 * Parses `DATA_ENCRYPTION_KEYS` (`keyId:keyMaterial[,keyId2:keyMaterial2...]`)
 * and resolves the active encryption key identifier.
 * @param rawKeys Comma-separated `keyId:secret` pairs.
 * @param explicitActiveKeyId Optional override for the active encryption key ID.
 * @returns The validated encryption key ring.
 */
export function parseEncryptionKeyRing(
  rawKeys: string,
  explicitActiveKeyId?: string,
): EncryptionKeyRing {
  const entries = rawKeys
    .split(',')
    .map((entry) => entry.trim())
    .filter((entry) => entry.length > 0);

  if (entries.length === 0) {
    throw new Error(
      'DATA_ENCRYPTION_KEYS must contain at least one <keyId>:<key> entry',
    );
  }

  const keys = new Map<string, Buffer>();
  let firstKeyId: string | null = null;

  for (const entry of entries) {
    const separatorIndex = entry.indexOf(':');
    if (separatorIndex <= 0 || separatorIndex === entry.length - 1) {
      throw new Error(
        'Each DATA_ENCRYPTION_KEYS entry must use the format <keyId>:<base64_or_hex_key>',
      );
    }

    const keyId = entry.slice(0, separatorIndex).trim();
    const rawMaterial = entry.slice(separatorIndex + 1).trim();

    if (!KEY_ID_PATTERN.test(keyId)) {
      throw new Error(
        `Invalid encryption keyId "${keyId}". Allowed characters: letters, numbers, "_" and "-" (max 32 chars)`,
      );
    }
    if (keys.has(keyId)) {
      throw new Error(`Duplicate encryption keyId "${keyId}" in DATA_ENCRYPTION_KEYS`);
    }

    const material = decodeKeyMaterial(
      rawMaterial,
      `DATA_ENCRYPTION_KEYS[${keyId}]`,
    );
    keys.set(keyId, material);
    if (firstKeyId === null) {
      firstKeyId = keyId;
    }
  }

  const activeKeyId = explicitActiveKeyId?.trim() || firstKeyId!;
  if (!keys.has(activeKeyId)) {
    throw new Error(
      `DATA_ENCRYPTION_ACTIVE_KEY_ID "${activeKeyId}" does not match any key in DATA_ENCRYPTION_KEYS`,
    );
  }

  return { activeKeyId, keys };
}

/**
 * Parses an optional `BLIND_INDEX_KEY` secret into a 32-byte key buffer.
 * @param rawKey The optional secret value from the environment.
 * @returns The decoded 32-byte buffer, or null when unset.
 */
export function parseBlindIndexKey(
  rawKey: string | undefined,
): Buffer | null {
  if (!rawKey || !rawKey.trim()) {
    return null;
  }
  return decodeKeyMaterial(rawKey, 'BLIND_INDEX_KEY');
}
