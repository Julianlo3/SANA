import Joi from 'joi';
import type { TypeOrmModuleOptions } from '@nestjs/typeorm';
import {
  parseBlindIndexKey,
  parseEncryptionKeyRing,
} from '../crypto/crypto-key-ring.js';

/**
 * Creates the TypeORM module options for the application.
 * @returns The TypeORM module options.
 */
export const appConfig = (): TypeOrmModuleOptions => ({
  type: 'postgres',
  host: process.env.DATABASE_HOST,
  port: Number(process.env.DATABASE_PORT),
  username: process.env.DATABASE_USERNAME,
  password: process.env.DATABASE_PASSWORD,
  database: process.env.DATABASE_NAME,
  ssl:
    process.env.DATABASE_SSL === 'true'
      ? {
          rejectUnauthorized:
            process.env.DATABASE_SSL_REJECT_UNAUTHORIZED !== 'false',
        }
      : false,
  autoLoadEntities: true,
  synchronize: false,

  // Evita conectarse a PostgreSQL al generar OpenAPI.
  manualInitialization:
    process.env.GENERATE_OPENAPI === 'true',
});

/**
 * Validates the environment variables.
 * @param environment The environment variables to validate.
 * @returns The validated environment variables.
 */
export function validateEnvironment(environment: Record<string, unknown>) {
  const schema = Joi.object({
    NODE_ENV: Joi.string()
      .valid('development', 'test', 'production', 'staging')
      .default('development'),
    PORT: Joi.number().port().default(3000),
    CORS_ORIGIN: Joi.string().required(),
    DATABASE_HOST: Joi.string().required(),
    DATABASE_PORT: Joi.number().port().required(),
    DATABASE_USERNAME: Joi.string().required(),
    DATABASE_PASSWORD: Joi.string().required(),
    DATABASE_NAME: Joi.string().required(),
    DATABASE_SSL: Joi.boolean().default(false),
    DATABASE_SSL_REJECT_UNAUTHORIZED: Joi.boolean().default(true),
    ENABLE_DATA_ENCRYPTION: Joi.boolean().default(true),
    DATA_ENCRYPTION_KEYS: Joi.string().trim().allow('').optional(),
    DATA_ENCRYPTION_ACTIVE_KEY_ID: Joi.string().trim().allow('').optional(),
    BLIND_INDEX_KEY: Joi.string().trim().allow('').optional(),
    AUTH0_DOMAIN: Joi.string().hostname().required(),
    AUTH0_AUDIENCE: Joi.string().uri().required(),
    AUTH0_CLAIM_NAMESPACE: Joi.string().uri().required(),
    TRUST_PROXY_HOPS: Joi.number().integer().min(0).default(0),
    POLICY_VERSION: Joi.string().trim().max(50).default('privacy-policy-2026-01'),
    ENABLE_EMAIL: Joi.boolean().default(true),
    ENABLE_GOOGLE_CALENDAR: Joi.boolean().default(true),
    ENABLE_WHATSAPP: Joi.boolean().default(false),
  }).unknown(true);
  const { error, value } = schema.validate(environment, { abortEarly: false });
  if (error) throw new Error(`Environment validation error: ${error.message}`);

  const validated = value as Record<string, unknown>;
  const isOpenApiGeneration = String(validated.GENERATE_OPENAPI ?? '') === 'true';
  const encryptionEnabled = validated.ENABLE_DATA_ENCRYPTION !== false;

  if (!isOpenApiGeneration && validated.NODE_ENV === 'production' && !encryptionEnabled) {
    throw new Error(
      'Environment validation error: ENABLE_DATA_ENCRYPTION cannot be false when NODE_ENV=production',
    );
  }

  const requiresEncryption =
    !isOpenApiGeneration &&
    (validated.NODE_ENV === 'production' ||
      (validated.DATABASE_SSL === true && encryptionEnabled));
  const rawEncryptionKeys =
    typeof validated.DATA_ENCRYPTION_KEYS === 'string'
      ? validated.DATA_ENCRYPTION_KEYS.trim()
      : '';
  const activeKeyId =
    typeof validated.DATA_ENCRYPTION_ACTIVE_KEY_ID === 'string'
      ? validated.DATA_ENCRYPTION_ACTIVE_KEY_ID.trim()
      : undefined;
  const rawBlindIndexKey =
    typeof validated.BLIND_INDEX_KEY === 'string'
      ? validated.BLIND_INDEX_KEY.trim()
      : undefined;

  if (requiresEncryption && !rawEncryptionKeys) {
    throw new Error(
      'Environment validation error: DATA_ENCRYPTION_KEYS is required when NODE_ENV=production or DATABASE_SSL=true',
    );
  }

  if (encryptionEnabled) {
    if (rawEncryptionKeys) {
      try {
        parseEncryptionKeyRing(rawEncryptionKeys, activeKeyId);
      } catch (cryptoError) {
        throw new Error(
          `Environment validation error: ${(cryptoError as Error).message}`,
        );
      }
    } else if (activeKeyId) {
      throw new Error(
        'Environment validation error: DATA_ENCRYPTION_ACTIVE_KEY_ID requires DATA_ENCRYPTION_KEYS',
      );
    }

    if (rawBlindIndexKey) {
      try {
        parseBlindIndexKey(rawBlindIndexKey);
      } catch (cryptoError) {
        throw new Error(
          `Environment validation error: ${(cryptoError as Error).message}`,
        );
      }
    }
  }

  return value;
}
