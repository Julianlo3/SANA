#!/usr/bin/env node
'use strict';

/**
 * Resets a TEST/STAGING database to a fresh, date-aligned state using:
 *   1. (Optional --with-schema) DataBase/init-scripts/01-schema.sql
 *   2. TRUNCATE ... RESTART IDENTITY CASCADE on operational tables
 *   3. DataBase/init-scripts/02-inserts.sql
 *   4. DataBase/seeds/seed-test-battery.sql (anchored to today in America/Bogota,
 *      or to --ref-date YYYY-MM-DD)
 *   5. (Optional) Local Auth0 test email mapping from
 *      DataBase/scripts/test-battery-emails.local.json (or --emails <file>)
 *
 * Usage:
 *   node DataBase/scripts/reset-test-battery.js --yes
 *   node DataBase/scripts/reset-test-battery.js --yes --with-schema
 *   node DataBase/scripts/reset-test-battery.js --yes --ref-date 2026-12-01
 *   node DataBase/scripts/reset-test-battery.js --yes --url postgres://... --allow-remote
 */

const fs = require('node:fs');
const path = require('node:path');
const { createRequire } = require('node:module');

const REPO_ROOT = path.resolve(__dirname, '..', '..');
const SCHEMA_FILE = path.join(REPO_ROOT, 'DataBase', 'init-scripts', '01-schema.sql');
const INSERTS_FILE = path.join(REPO_ROOT, 'DataBase', 'init-scripts', '02-inserts.sql');
const SEED_FILE = path.join(REPO_ROOT, 'DataBase', 'seeds', 'seed-test-battery.sql');
const DEFAULT_EMAILS_FILE = path.join(__dirname, 'test-battery-emails.local.json');

const TRUNCATE_SQL = `
TRUNCATE TABLE
    public.clinical_notes_audit,
    public.policy_acceptance,
    public.clinical_notes,
    public.schedule_occupancy,
    public.appointment_assignment_history,
    public.appointments,
    public.care_packages,
    public.schedule,
    public.schedule_recurring_blocks,
    public.requester_dependent,
    public.dependents,
    public.psychologist,
    public.person_rol,
    public.content_change_log,
    public.content_items,
    public.content_cards,
    public.banners,
    public.news,
    public.gallery_images,
    public.donation,
    public.donors,
    public.email_outbox,
    public.security_access_log,
    public.policy_documents,
    public.users,
    public.person
RESTART IDENTITY CASCADE;
`;

function loadPgClient() {
  try {
    return require('pg').Client;
  } catch {
    const backendPkg = path.join(REPO_ROOT, 'BackEnd', 'backendsana', 'package.json');
    if (fs.existsSync(backendPkg)) {
      const backendRequire = createRequire(backendPkg);
      return backendRequire('pg').Client;
    }
    throw new Error(
      'No se encontró el paquete "pg". Ejecuta "npm install" en BackEnd/backendsana primero.',
    );
  }
}

function parseArgs(argv) {
  const options = {
    yes: false,
    withSchema: false,
    allowRemote: false,
    refDate: null,
    url: null,
    emailsFile: null,
    help: false,
  };

  for (let i = 0; i < argv.length; i += 1) {
    const arg = argv[i];
    if (arg === '--yes' || arg === '-y') {
      options.yes = true;
    } else if (arg === '--with-schema') {
      options.withSchema = true;
    } else if (arg === '--allow-remote') {
      options.allowRemote = true;
    } else if (arg === '--help' || arg === '-h') {
      options.help = true;
    } else if (arg === '--ref-date') {
      options.refDate = argv[++i] ?? '';
    } else if (arg === '--url') {
      options.url = argv[++i] ?? '';
    } else if (arg === '--emails') {
      options.emailsFile = argv[++i] ?? '';
    } else {
      throw new Error(`Opción desconocida: ${arg}`);
    }
  }
  return options;
}

function validateRefDate(refDate) {
  if (!refDate) return null;
  if (!/^\d{4}-\d{2}-\d{2}$/.test(refDate)) {
    throw new Error(`--ref-date debe tener formato YYYY-MM-DD (recibido: "${refDate}")`);
  }
  const [year, month, day] = refDate.split('-').map(Number);
  const parsed = new Date(Date.UTC(year, month - 1, day));
  if (
    parsed.getUTCFullYear() !== year
    || parsed.getUTCMonth() + 1 !== month
    || parsed.getUTCDate() !== day
  ) {
    throw new Error(`--ref-date no es una fecha de calendario válida: "${refDate}"`);
  }
  return refDate;
}

function resolveConnectionConfig(cliUrl) {
  const connectionString = (cliUrl || process.env.DATABASE_URL || '').trim();
  if (connectionString) {
    const parsed = new URL(connectionString);
    const database = decodeURIComponent(parsed.pathname.replace(/^\//, ''));
    const sslMode = parsed.searchParams.get('sslmode');
    const useSsl =
      sslMode === 'require'
      || sslMode === 'verify-full'
      || process.env.DATABASE_SSL === 'true';
    return {
      host: parsed.hostname,
      database,
      clientConfig: {
        connectionString,
        ...(useSsl ? { ssl: { rejectUnauthorized: false } } : {}),
      },
    };
  }

  const host = process.env.DATABASE_HOST || '127.0.0.1';
  const port = Number(process.env.DATABASE_PORT || 5432);
  const user = process.env.DATABASE_USERNAME || process.env.PGUSER || 'postgres';
  const password = process.env.DATABASE_PASSWORD ?? process.env.PGPASSWORD ?? '';
  const database = process.env.DATABASE_NAME || process.env.PGDATABASE || 'DB_SANA';
  const useSsl = process.env.DATABASE_SSL === 'true';

  return {
    host,
    database,
    clientConfig: {
      host,
      port,
      user,
      password,
      database,
      ...(useSsl ? { ssl: { rejectUnauthorized: false } } : {}),
    },
  };
}

function assertSafeTarget(host, database, options) {
  if (!options.yes) {
    throw new Error(
      'Operación destructiva bloqueada: pasa --yes para confirmar el reinicio de la BD de pruebas.',
    );
  }

  const dbLower = String(database || '').toLowerCase();
  const hostLower = String(host || '').toLowerCase();

  if (/\bprod(uction)?\b|prod_|_prod|-prod/.test(dbLower)) {
    throw new Error(
      `Bloqueado por seguridad: la base "${database}" parece ser de producción.`,
    );
  }

  const isLocalHost = ['localhost', '127.0.0.1', '::1'].includes(hostLower);
  const isNamedTestDb = /(test|dev|staging|qa|sandbox)/i.test(dbLower);

  if (!isLocalHost && !isNamedTestDb && !options.allowRemote) {
    throw new Error(
      `Bloqueado por seguridad: host remoto "${host}" y base "${database}" no parecen de pruebas. `
      + 'Usa --allow-remote únicamente si confirmas que NO es producción.',
    );
  }
}

function loadEmailOverrides(explicitPath) {
  const targetPath = explicitPath || (fs.existsSync(DEFAULT_EMAILS_FILE) ? DEFAULT_EMAILS_FILE : null);
  if (!targetPath) return [];
  if (!fs.existsSync(targetPath)) {
    throw new Error(`No existe el archivo de correos: ${targetPath}`);
  }

  const raw = JSON.parse(fs.readFileSync(targetPath, 'utf8').replace(/^\uFEFF/, ''));
  if (!raw || typeof raw !== 'object' || Array.isArray(raw)) {
    throw new Error(`El archivo de correos debe ser un objeto JSON {"per_id": "correo"}: ${targetPath}`);
  }

  const entries = [];
  for (const [key, value] of Object.entries(raw)) {
    if (key.startsWith('_')) continue;
    const personId = Number(key);
    if (!Number.isInteger(personId) || personId <= 0) {
      throw new Error(`ID de persona inválido en ${targetPath}: "${key}"`);
    }
    const email = String(value || '').trim().toLowerCase();
    if (!email || !email.includes('@')) {
      throw new Error(`Correo inválido para per_id=${personId} en ${targetPath}: "${value}"`);
    }
    entries.push({ personId, email });
  }
  return entries;
}

function printHelp() {
  console.log([
    'Uso: node DataBase/scripts/reset-test-battery.js --yes [opciones]',
    '',
    'Opciones:',
    '  --yes, -y               Confirma el reinicio de los datos de prueba (obligatorio).',
    '  --with-schema           Ejecuta también 01-schema.sql (para una BD recién creada).',
    '  --ref-date YYYY-MM-DD   Fija una fecha de referencia determinista en America/Bogota.',
    '  --url <postgres://...>  URL de conexión (por defecto usa DATABASE_URL o DATABASE_*).',
    '  --emails <ruta.json>    JSON {"per_id": "correo"} para mapear cuentas Auth0 locales.',
    '                          Si existe DataBase/scripts/test-battery-emails.local.json se aplica automáticamente.',
    '  --allow-remote          Permite ejecutar sobre un host remoto sin nombre de BD de prueba.',
  ].join('\n'));
}

async function main() {
  const options = parseArgs(process.argv.slice(2));
  if (options.help) {
    printHelp();
    return;
  }

  const refDate = validateRefDate(options.refDate);
  const conn = resolveConnectionConfig(options.url);
  assertSafeTarget(conn.host, conn.database, options);
  const emailOverrides = loadEmailOverrides(options.emailsFile);

  const Client = loadPgClient();
  const client = new Client(conn.clientConfig);
  await client.connect();

  try {
    if (options.withSchema) {
      await client.query(fs.readFileSync(SCHEMA_FILE, 'utf8'));
      console.log('✓ 01-schema.sql aplicado');
    } else {
      await client.query(TRUNCATE_SQL);
      console.log('✓ Tablas operativas truncadas (RESTART IDENTITY CASCADE)');
    }

    await client.query(fs.readFileSync(INSERTS_FILE, 'utf8'));
    console.log('✓ 02-inserts.sql aplicado');

    if (refDate) {
      await client.query("SELECT set_config('sana.seed_ref_date', $1, false)", [refDate]);
      console.log(`✓ Fecha de referencia fijada: ${refDate} (America/Bogota)`);
    }

    await client.query(fs.readFileSync(SEED_FILE, 'utf8'));
    console.log('✓ seed-test-battery.sql aplicado');

    if (emailOverrides.length > 0) {
      for (const { personId, email } of emailOverrides) {
        const res = await client.query(
          'UPDATE public.person SET per_email = $1 WHERE per_id = $2',
          [email, personId],
        );
        if (res.rowCount === 0) {
          throw new Error(`No se encontró person.per_id=${personId} al aplicar mapa de correos.`);
        }
      }
      console.log(`✓ ${emailOverrides.length} correo(s) Auth0 locales aplicados`);
    }

    const summary = await client.query(`
      SELECT
        (SELECT count(*)::int FROM public.person) AS persons,
        (SELECT count(*)::int FROM public.dependents) AS dependents,
        (SELECT count(*)::int FROM public.appointments) AS appointments,
        (SELECT count(*)::int FROM public.donation) AS donations,
        (SELECT count(*)::int FROM public.policy_documents) AS policies
    `);
    const row = summary.rows[0];
    console.log(
      `✓ BD "${conn.database}" lista (${row.persons} personas, ${row.dependents} dependientes, `
      + `${row.appointments} citas, ${row.donations} donaciones, ${row.policies} políticas).`,
    );
  } finally {
    await client.end();
  }
}

if (require.main === module) {
  main().catch((err) => {
    console.error(`Error: ${err.message}`);
    process.exit(1);
  });
}

module.exports = {
  parseArgs,
  validateRefDate,
  assertSafeTarget,
  loadEmailOverrides,
};
