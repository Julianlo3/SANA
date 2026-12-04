import { randomBytes } from 'node:crypto';
import { ENCRYPTION_KEY_BYTES } from './crypto.constants.js';

/**
 * Generates fresh 256-bit cryptographically secure keys formatted for Render
 * Environment Secrets (`DATA_ENCRYPTION_KEYS`, `DATA_ENCRYPTION_ACTIVE_KEY_ID`,
 * and `BLIND_INDEX_KEY`).
 * @param keyId Version identifier for the generated encryption key (defaults to `v1`).
 * @returns Object containing the generated secret key strings.
 */
export function generateEncryptionEnvSecrets(keyId = 'v1'): {
  keyId: string;
  dataEncryptionKey: string;
  dataEncryptionKeysEnv: string;
  blindIndexKey: string;
} {
  const normalizedKeyId = keyId.trim() || 'v1';
  if (!/^[a-zA-Z0-9_-]{1,32}$/.test(normalizedKeyId)) {
    throw new Error(
      `Invalid keyId "${normalizedKeyId}". Use only letters, digits, "_" or "-" (max 32 chars).`,
    );
  }

  const dataEncryptionKey = randomBytes(ENCRYPTION_KEY_BYTES).toString('base64');
  const blindIndexKey = randomBytes(ENCRYPTION_KEY_BYTES).toString('base64');

  return {
    keyId: normalizedKeyId,
    dataEncryptionKey,
    dataEncryptionKeysEnv: `${normalizedKeyId}:${dataEncryptionKey}`,
    blindIndexKey,
  };
}

const isDirectExecution =
  process.argv[1]?.endsWith('keygen.js') ||
  process.argv[1]?.endsWith('keygen.ts');

if (isDirectExecution) {
  const keyIdArg = process.argv[2] ?? 'v1';
  const generated = generateEncryptionEnvSecrets(keyIdArg);

  console.info('# Copia estas variables en Render -> Service -> Environment (nunca en git ni en Neon):');
  console.info(`DATA_ENCRYPTION_KEYS=${generated.dataEncryptionKeysEnv}`);
  console.info(`DATA_ENCRYPTION_ACTIVE_KEY_ID=${generated.keyId}`);
  console.info(`BLIND_INDEX_KEY=${generated.blindIndexKey}`);
  console.info('DATABASE_SSL=true');
  console.info('DATABASE_SSL_REJECT_UNAUTHORIZED=true');
}
