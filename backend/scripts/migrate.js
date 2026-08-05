/**
 * Forward-only migration runner (plain CommonJS so it runs in the pruned
 * production image with no ts-node). Applies every db/migrations/*.sql once,
 * tracked in schema_migrations, each in its own transaction.
 * Reads DATABASE_URL from the environment.
 */
const { readdirSync, readFileSync } = require('fs');
const { join } = require('path');
const { Client } = require('pg');

async function main() {
  const connectionString = process.env.DATABASE_URL;
  if (!connectionString) {
    throw new Error('DATABASE_URL is not set');
  }

  const migrationsDir = join(__dirname, '..', 'db', 'migrations');
  const files = readdirSync(migrationsDir)
    .filter((name) => name.endsWith('.sql'))
    .sort();

  const client = new Client({
    connectionString,
    ssl:
      process.env.PG_SSL === 'require'
        ? { rejectUnauthorized: false }
        : undefined,
  });
  await client.connect();

  try {
    await client.query(
      `CREATE TABLE IF NOT EXISTS schema_migrations (
         name TEXT PRIMARY KEY,
         applied_at TIMESTAMPTZ NOT NULL DEFAULT now()
       );`,
    );

    const applied = new Set(
      (await client.query('SELECT name FROM schema_migrations')).rows.map(
        (row) => row.name,
      ),
    );

    let ran = 0;
    for (const file of files) {
      if (applied.has(file)) {
        continue;
      }
      const sql = readFileSync(join(migrationsDir, file), 'utf8');
      process.stdout.write(`Applying ${file} ... `);
      await client.query('BEGIN');
      try {
        await client.query(sql);
        await client.query(
          'INSERT INTO schema_migrations (name) VALUES ($1)',
          [file],
        );
        await client.query('COMMIT');
        process.stdout.write('done\n');
        ran += 1;
      } catch (error) {
        await client.query('ROLLBACK');
        process.stdout.write('FAILED\n');
        throw error;
      }
    }

    console.log(
      ran === 0 ? 'No pending migrations.' : `Applied ${ran} migration(s).`,
    );
  } finally {
    await client.end();
  }
}

main().catch((error) => {
  console.error(error);
  process.exit(1);
});
