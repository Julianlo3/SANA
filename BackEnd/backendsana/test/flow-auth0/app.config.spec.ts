import { randomBytes } from 'node:crypto';
import { describe, expect, it } from 'vitest';
import { appConfig, validateEnvironment } from '../../src/config/app.config.js';

const validEncryptionKey = `v1:${randomBytes(32).toString('base64')}`;

const environment = {
  CORS_ORIGIN: process.env.CORS_ORIGIN ?? 'https://app.example',
  DATABASE_HOST: process.env.DATABASE_HOST ?? 'localhost',
  DATABASE_PORT: process.env.DATABASE_PORT ?? '5432',
  DATABASE_USERNAME: process.env.DATABASE_USERNAME ?? 'postgres',
  DATABASE_PASSWORD: process.env.DATABASE_PASSWORD ?? 'password',
  DATABASE_NAME: process.env.DATABASE_NAME ?? 'sana',
  AUTH0_DOMAIN: process.env.AUTH0_DOMAIN ?? 'tenant.us.auth0.com',
  AUTH0_AUDIENCE: process.env.AUTH0_AUDIENCE ?? 'https://api.sana.example.com',
  AUTH0_CLAIM_NAMESPACE:
    process.env.AUTH0_CLAIM_NAMESPACE ?? 'https://sana.app',
};

describe('validateEnvironment', () => {
  // Comprueba que la app completa los valores opcionales cuando el .env no los define.
  it('applies secure defaults to a valid environment', () => {
    expect(validateEnvironment(environment)).toMatchObject({
      PORT: 3000,
      DATABASE_SSL: false,
      DATABASE_SSL_REJECT_UNAUTHORIZED: true,
      AUTH0_DOMAIN: 'tenant.us.auth0.com',
    });
  });

  it('requires the Auth0 domain', () => {
    expect(() =>
      validateEnvironment({
        ...environment,
        AUTH0_DOMAIN: undefined,
      }),
    ).toThrow('Environment validation error');
  });

  // Falla antes de iniciar la app si falta la audiencia de Auth0.
  it('reports invalid required configuration', () => {
    expect(() =>
      validateEnvironment({ ...environment, AUTH0_AUDIENCE: undefined }),
    ).toThrow('Environment validation error');
  });

  it('requires DATA_ENCRYPTION_KEYS when NODE_ENV is production or DATABASE_SSL is true', () => {
    expect(() =>
      validateEnvironment({
        ...environment,
        NODE_ENV: 'production',
      }),
    ).toThrow('DATA_ENCRYPTION_KEYS is required');

    expect(() =>
      validateEnvironment({
        ...environment,
        DATABASE_SSL: true,
      }),
    ).toThrow('DATA_ENCRYPTION_KEYS is required');

    expect(
      validateEnvironment({
        ...environment,
        NODE_ENV: 'production',
        DATABASE_SSL: true,
        DATA_ENCRYPTION_KEYS: validEncryptionKey,
        DATA_ENCRYPTION_ACTIVE_KEY_ID: 'v1',
      }),
    ).toMatchObject({
      NODE_ENV: 'production',
      DATABASE_SSL: true,
      DATABASE_SSL_REJECT_UNAUTHORIZED: true,
      ENABLE_DATA_ENCRYPTION: true,
    });
  });

  it('allows disabling encryption in non-production SSL test environments, but forbids it in production', () => {
    expect(
      validateEnvironment({
        ...environment,
        NODE_ENV: 'test',
        DATABASE_SSL: true,
        ENABLE_DATA_ENCRYPTION: false,
      }),
    ).toMatchObject({
      NODE_ENV: 'test',
      DATABASE_SSL: true,
      ENABLE_DATA_ENCRYPTION: false,
    });

    expect(() =>
      validateEnvironment({
        ...environment,
        NODE_ENV: 'production',
        DATABASE_SSL: true,
        ENABLE_DATA_ENCRYPTION: false,
        DATA_ENCRYPTION_KEYS: validEncryptionKey,
      }),
    ).toThrow('ENABLE_DATA_ENCRYPTION cannot be false when NODE_ENV=production');
  });

  it('rejects malformed DATA_ENCRYPTION_KEYS or mismatched DATA_ENCRYPTION_ACTIVE_KEY_ID', () => {
    expect(() =>
      validateEnvironment({
        ...environment,
        DATA_ENCRYPTION_KEYS: 'v1:too-short',
      }),
    ).toThrow('Environment validation error');

    expect(() =>
      validateEnvironment({
        ...environment,
        DATA_ENCRYPTION_KEYS: validEncryptionKey,
        DATA_ENCRYPTION_ACTIVE_KEY_ID: 'v2',
      }),
    ).toThrow('Environment validation error');
  });

  it('enables TLS certificate verification by default when DATABASE_SSL is true', () => {
    const prevSsl = process.env.DATABASE_SSL;
    const prevReject = process.env.DATABASE_SSL_REJECT_UNAUTHORIZED;
    try {
      process.env.DATABASE_SSL = 'true';
      delete process.env.DATABASE_SSL_REJECT_UNAUTHORIZED;
      const cfg = appConfig() as { ssl?: { rejectUnauthorized: boolean } | false };
      expect(cfg.ssl).toEqual({ rejectUnauthorized: true });
    } finally {
      if (prevSsl === undefined) delete process.env.DATABASE_SSL;
      else process.env.DATABASE_SSL = prevSsl;
      if (prevReject === undefined) delete process.env.DATABASE_SSL_REJECT_UNAUTHORIZED;
      else process.env.DATABASE_SSL_REJECT_UNAUTHORIZED = prevReject;
    }
  });
});
