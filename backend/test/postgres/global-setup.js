/**
 * Runs once before the Postgres integration suite: pins the timezone, then
 * applies every migration against DATABASE_URL.
 *
 * The TZ matters. Postgres DATE columns used to be parsed into a JS `Date` at
 * *local* midnight and re-serialized as UTC, which slid every batch and stop
 * date back a day from any positive-offset zone. Running these tests as
 * Asia/Manila — the zone the business actually operates in — means a
 * regression fails here instead of in production.
 */
const { execFileSync } = require('child_process');
const { join } = require('path');

/**
 * The suite truncates every table between tests, so point it only at a
 * throwaway database. Requiring "test" in the database name means a stray
 * DATABASE_URL from backend/.env — which points at a real environment — stops
 * here instead of emptying it.
 */
function assertDisposable(url) {
  let name;
  try {
    name = decodeURIComponent(new URL(url).pathname.replace(/^\//, ''));
  } catch {
    throw new Error(`DATABASE_URL is not a valid URL: ${url}`);
  }
  if (process.env.ALLOW_DESTRUCTIVE_TEST_DB === '1') {
    return;
  }
  if (!/test/i.test(name)) {
    throw new Error(
      `Refusing to run: this suite TRUNCATES every table, and the database ` +
        `"${name}" is not named like a test database.\n` +
        `Point DATABASE_URL at a disposable database whose name contains ` +
        `"test", or set ALLOW_DESTRUCTIVE_TEST_DB=1 if you are certain.`,
    );
  }
}

module.exports = function globalSetup() {
  if (!process.env.DATABASE_URL) {
    throw new Error(
      'DATABASE_URL is required for the Postgres integration suite.\n\n' +
        '  npm run test:pg:up\n' +
        '  DATABASE_URL=postgresql://renier:renier@localhost:55432/renier_test \\\n' +
        '    npm run test:pg\n' +
        '  npm run test:pg:down\n\n' +
        'Any disposable Postgres works — the database name must contain ' +
        '"test", since the suite truncates every table.',
    );
  }

  assertDisposable(process.env.DATABASE_URL);

  process.env.TZ = 'Asia/Manila';
  process.env.PERSISTENCE_MODE = 'postgres';

  execFileSync('node', [join(__dirname, '..', '..', 'scripts', 'migrate.js')], {
    stdio: 'inherit',
    env: process.env,
  });
};
