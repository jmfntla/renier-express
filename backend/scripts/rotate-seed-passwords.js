/**
 * Rotate the seeded staging account passwords (plain CommonJS — runs in the
 * pruned production image, same as migrate.js and seed-postgres.js).
 *
 * Why this exists as a separate script: `seed-postgres.js` skips any profile
 * whose email already exists ("already exists, skipping"). Setting
 * SEED_ADMIN_PASSWORD and redeploying therefore does *nothing* to a row that
 * was already seeded with `admin123` — which is exactly how the well-known
 * passwords survived on `renier-api-staging`. Rotation has to be its own,
 * deliberate, UPDATE-shaped operation.
 *
 * Usage (against the remote DB, from a shell that has DATABASE_URL exported):
 *
 *   SEED_ADMIN_PASSWORD=... SEED_RIDER_PASSWORD=... SEED_MEMBER_PASSWORD=... \
 *     PG_SSL=require npm run db:rotate-seed-passwords
 *
 * Bumping `token_version` is part of the rotation, not a bonus: without it the
 * JWTs already issued to anyone holding the old password stay valid until they
 * expire, so the old credential keeps working in every signed-in app.
 */
const bcrypt = require('bcryptjs');
const { Client } = require('pg');

const ACCOUNTS = [
  { email: 'admin@renierexpress.local', passwordEnv: 'SEED_ADMIN_PASSWORD' },
  { email: 'rider@renierexpress.local', passwordEnv: 'SEED_RIDER_PASSWORD' },
  { email: 'member@renierexpress.local', passwordEnv: 'SEED_MEMBER_PASSWORD' },
];

/** The passwords this script exists to get rid of. Never accept them back. */
const WELL_KNOWN = new Set(['admin123', 'rider123', 'member123', 'password']);

const MIN_LENGTH = 12;

function resolvePassword(account) {
  const supplied = process.env[account.passwordEnv];
  if (!supplied) {
    throw new Error(
      `${account.passwordEnv} is not set. Rotation is all-or-nothing: set all ` +
        `three SEED_*_PASSWORD vars so no account is left on its old password.`,
    );
  }
  // No trim(): a password's leading/trailing spaces are part of it, and
  // silently altering it here would set a value nobody can reproduce.
  if (WELL_KNOWN.has(supplied.toLowerCase())) {
    throw new Error(
      `${account.passwordEnv} is one of the well-known seed passwords. That is ` +
        `the thing being rotated away from.`,
    );
  }
  if (supplied.length < MIN_LENGTH) {
    throw new Error(
      `${account.passwordEnv} is ${supplied.length} characters; ${MIN_LENGTH} is ` +
        `the minimum for an account reachable from the internet.`,
    );
  }
  return supplied;
}

async function main() {
  const connectionString = process.env.DATABASE_URL;
  if (!connectionString) {
    throw new Error('DATABASE_URL is not set');
  }

  // Resolve and validate every password before opening a connection, so a bad
  // env var fails the run outright instead of rotating one account of three.
  const resolved = ACCOUNTS.map((account) => ({
    ...account,
    password: resolvePassword(account),
  }));

  const client = new Client({
    connectionString,
    ssl:
      process.env.PG_SSL === 'require'
        ? { rejectUnauthorized: false }
        : undefined,
  });
  await client.connect();

  let rotated = 0;
  let missing = 0;
  try {
    // One transaction: a partial rotation is worse than none, because it
    // leaves you unsure which credential is live for which role.
    await client.query('BEGIN');
    for (const account of resolved) {
      const passwordHash = await bcrypt.hash(account.password, 10);
      const { rows } = await client.query(
        `UPDATE profiles
            SET password_hash = $2,
                token_version = COALESCE(token_version, 0) + 1,
                updated_at = now()
          WHERE lower(email) = lower($1)
        RETURNING role, token_version`,
        [account.email, passwordHash],
      );
      if (!rows[0]) {
        console.log(`= ${account.email} not found, nothing to rotate`);
        missing += 1;
        continue;
      }
      // The password itself is never echoed: on Railway this output lands in
      // the deploy log, which is precisely where a credential should not be.
      console.log(
        `+ rotated ${rows[0].role}: ${account.email} ` +
          `(sessions revoked, token_version=${rows[0].token_version})`,
      );
      rotated += 1;
    }
    await client.query('COMMIT');
  } catch (error) {
    await client.query('ROLLBACK');
    throw error;
  } finally {
    await client.end();
  }

  console.log(`Rotation complete: ${rotated} rotated, ${missing} not found.`);
  if (rotated > 0) {
    console.log(
      'Every session for the rotated accounts is now invalid — sign in again ' +
        'on the app, and update the SEED_*_PASSWORD vars on the host so a ' +
        'future SEED_ON_BOOT run agrees with what is in the database.',
    );
  }
}

main().catch((error) => {
  console.error(error.message ?? error);
  process.exit(1);
});
