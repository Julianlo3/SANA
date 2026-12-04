# Cifrado de datos clasificados (Render Secrets + Neon)

Esta guía documenta cómo desplegar, operar y rotar las llaves secretas de cifrado a nivel de aplicación (`AES-256-GCM`) en **Render** para impedir que los administradores de la base de datos en **Neon** puedan leer información clínica o sensible.

## 1. Qué datos quedan cifrados antes de llegar a Neon

| Tabla | Columna | AAD (Autenticación de contexto) |
| :--- | :--- | :--- |
| `clinical_notes` | `cn_observation` | `clinical_notes.cn_observation:app=<appId>:psy=<psyId>` |
| `appointments` | `app_reason` | `appointments.app_reason` |
| `appointments` | `app_discard_reason` | `appointments.app_discard_reason` |
| `appointments` | `app_referral_reason` | `appointments.app_referral_reason` |
| `care_packages` | `cp_suggestion_comment` | `care_packages.cp_suggestion_comment` |
| `care_packages` | `cp_rejection_reason` | `care_packages.cp_rejection_reason` |
| `care_packages` | `cp_close_reason` | `care_packages.cp_close_reason` |
| `person` | `per_vulnerabilities` | `person.per_vulnerabilities:per=<perId>` |
| `email_outbox` | `email_to`, `email_subject`, `email_text`, `email_html` | `email_outbox.<columna>` |

Cada valor cifrado se guarda con el formato versionado:

```text
enc:v1:<keyId>:<iv_base64>:<authTag_base64>:<ciphertext_base64>
```

## 2. Generar llaves secretas (una sola vez por ambiente)

En tu máquina local (sin subir nada a git):

```bash
cd BackEnd/backendsana
npm run crypto:keygen
```

El comando imprime variables listas para copiar en Render:

```env
DATA_ENCRYPTION_KEYS=v1:<llave_base64_32_bytes>
DATA_ENCRYPTION_ACTIVE_KEY_ID=v1
BLIND_INDEX_KEY=<llave_base64_32_bytes>
DATABASE_SSL=true
DATABASE_SSL_REJECT_UNAUTHORIZED=true
```

> **Respaldo obligatorio (Resolución 839 de 2017 — 15 años):** guarda una copia offline cifrada de `DATA_ENCRYPTION_KEYS` bajo custodia de Dirección General. Si se pierde la llave, los datos cifrados en Neon son irrecuperables.

## 3. Configurar las variables secretas en Render

1. Abre **Render Dashboard → tu Web Service del backend (`backendsana`) → Environment**.
2. Agrega las siguientes **Environment Variables** (usa valores distintos para `staging` y `production`):
   - `NODE_ENV=production`
   - `DATABASE_SSL=true`
   - `DATABASE_SSL_REJECT_UNAUTHORIZED=true`
   - `DATA_ENCRYPTION_KEYS=v1:<tu_llave_generada>`
   - `DATA_ENCRYPTION_ACTIVE_KEY_ID=v1`
   - `BLIND_INDEX_KEY=<tu_llave_blind_index>`
3. **Fail-closed:** si `NODE_ENV=production` o `DATABASE_SSL=true` y falta `DATA_ENCRYPTION_KEYS` (o el formato no decodifica a exactamente 32 bytes), el backend **rehúsa iniciar** para evitar guardar datos clasificados en texto plano.
4. **Separación de privilegios:** el DBA o cualquier persona con acceso a la consola de **Neon** no debe tener acceso al dashboard de **Render**.

### Ambiente exclusivo de pruebas (Render + Neon sin cifrar)

Si mantienes un despliegue separado solo para pruebas con datos ficticios donde necesitas inspeccionar los campos en texto plano en Neon:

- `NODE_ENV=test` (o `staging` / `development`; **nunca** `production`)
- `DATABASE_SSL=true`
- `ENABLE_DATA_ENCRYPTION=false`
- No definas `DATA_ENCRYPTION_KEYS` (incluso si está heredada, el servicio permanecerá en modo passthrough mientras `NODE_ENV !== 'production'`).

> **Importante:** ese despliegue debe apuntar a una base de datos Neon exclusiva de pruebas con datos ficticios (sin filas ya cifradas `enc:v1:...`). En `NODE_ENV=production`, `ENABLE_DATA_ENCRYPTION=false` es rechazado al iniciar.

## 4. Migrar la base de datos existente en Neon (sin downtime)

1. Ejecuta la migración SQL idempotente en el SQL Editor de Neon (o `psql`):
   - [`DataBase/migrations/2026-12-03-encryption-column-types.sql`](../DataBase/migrations/2026-12-03-encryption-column-types.sql)
2. Despliega la nueva versión del backend en Render con las variables secretas configuradas.
   - Los registros nuevos ya se guardarán cifrados con `enc:v1:...`.
   - Los registros históricos todavía en texto plano siguen siendo legibles sin errores mientras ejecutas el backfill.
3. Ejecuta el backfill idempotente desde **Render Shell** (o un job puntual con las variables de producción):
   ```bash
   # Verifica cuántas filas se actualizarán sin escribir cambios
   npm run crypto:migrate:dry-run

   # Cifra en transacción todos los registros históricos
   npm run crypto:migrate
   ```
4. Verifica en Neon SQL Editor que los registros ya no muestran texto plano:
   ```sql
   SELECT cn_id, left(cn_observation, 24) AS preview FROM public.clinical_notes LIMIT 5;
   ```
   Debes ver `enc:v1:v1:...`.
5. **Limpieza del historial de Neon (PITR / branches):** recuerda que las ramas previas y la ventana de *Time Travel / Point-in-Time Restore* de Neon pueden conservar copias previas a la migración hasta que expire su retención o se eliminen ramas antiguas.

## 5. Rotación de llaves sin downtime

1. Genera una nueva versión de llave:
   ```bash
   npm run crypto:keygen -- v2
   ```
2. Actualiza en Render:
   ```env
   DATA_ENCRYPTION_KEYS=v2:<nueva_llave>,v1:<llave_anterior>
   DATA_ENCRYPTION_ACTIVE_KEY_ID=v2
   ```
3. Tras el redeploy, ejecuta `npm run crypto:migrate` (re-cifra automáticamente todo lo que esté bajo `v1` a `v2`).
4. Una vez `npm run crypto:migrate:dry-run` reporte `0` filas pendientes, puedes retirar `v1:<llave_anterior>` de `DATA_ENCRYPTION_KEYS`.
