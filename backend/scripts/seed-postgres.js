/**
 * Idempotent staging seed (plain CommonJS — runs in the pruned production
 * image). Creates an admin, one rider (+ rider profile), and one approved
 * member, each with a bcrypt password. Reads DATABASE_URL from the environment.
 */
const bcrypt = require('bcryptjs');
const { randomUUID } = require('crypto');
const { Client } = require('pg');

const USERS = [
  {
    email: 'admin@renierexpress.local',
    passwordEnv: 'SEED_ADMIN_PASSWORD',
    localPassword: 'admin123',
    role: 'admin',
    fullName: 'Renier Alvarez',
    contactNumber: '09170000001',
  },
  {
    email: 'rider@renierexpress.local',
    passwordEnv: 'SEED_RIDER_PASSWORD',
    localPassword: 'rider123',
    role: 'rider',
    fullName: 'Demo Rider',
    contactNumber: '09170000002',
  },
  {
    email: 'member@renierexpress.local',
    passwordEnv: 'SEED_MEMBER_PASSWORD',
    localPassword: 'member123',
    role: 'member',
    fullName: 'Demo Member',
    contactNumber: '09170000003',
  },
];

/**
 * True when DATABASE_URL points at this machine. The well-known `admin123`
 * passwords are fine there — the test suite, the e2e flows, and the tutorials
 * all depend on them. They are not fine on a host reachable from the internet,
 * which is what this script seeds when main.ts runs it with SEED_ON_BOOT=true.
 */
function isLocalDatabase(connectionString) {
  try {
    const host = new URL(connectionString).hostname;
    return host === 'localhost' || host === '127.0.0.1' || host === '::1';
  } catch {
    return false;
  }
}

function resolvePassword(user, local) {
  const supplied = process.env[user.passwordEnv]?.trim();
  if (supplied) {
    return supplied;
  }
  if (local) {
    return user.localPassword;
  }
  throw new Error(
    `${user.passwordEnv} is not set, and DATABASE_URL is not a local database.\n` +
      `Refusing to seed ${user.email} with the well-known default password on a\n` +
      `remote host. Set ${user.passwordEnv} (and the other SEED_*_PASSWORD vars)\n` +
      `to real passwords before seeding staging or production.`,
  );
}

async function main() {
  const connectionString = process.env.DATABASE_URL;
  if (!connectionString) {
    throw new Error('DATABASE_URL is not set');
  }
  // Resolve every password before opening a connection, so a missing env var
  // fails the run outright instead of leaving a half-seeded database behind.
  const local = isLocalDatabase(connectionString);
  const resolved = USERS.map((user) => ({
    ...user,
    password: resolvePassword(user, local),
  }));

  const client = new Client({
    connectionString,
    ssl:
      process.env.PG_SSL === 'require'
        ? { rejectUnauthorized: false }
        : undefined,
  });
  await client.connect();

  try {
    for (const user of resolved) {
      const existing = await client.query(
        'SELECT id FROM profiles WHERE lower(email) = lower($1) LIMIT 1',
        [user.email],
      );
      if (existing.rows[0]) {
        // Skipping means a SEED_*_PASSWORD change never reaches a row that is
        // already there. Changing an existing account's password is
        // `npm run db:rotate-seed-passwords`, not a re-seed.
        console.log(`= ${user.email} already exists, skipping`);
        continue;
      }

      const passwordHash = await bcrypt.hash(user.password, 10);
      const { rows } = await client.query(
        `INSERT INTO profiles
           (auth_id, role, full_name, contact_number, email, password_hash,
            registration_status, is_active)
         VALUES ($1,$2,$3,$4,$5,$6,'approved',true)
         RETURNING id`,
        [
          randomUUID(),
          user.role,
          user.fullName,
          user.contactNumber,
          user.email,
          passwordHash,
        ],
      );
      const profileId = rows[0].id;

      if (user.role === 'rider') {
        await client.query(
          `INSERT INTO rider_profiles (profile_id, coverage_zone, is_available)
           VALUES ($1, $2::jsonb, true)`,
          [profileId, JSON.stringify(['makati', 'bulacan'])],
        );
      }
      // Echo the password only for a local database. main.ts runs this on boot
      // when SEED_ON_BOOT=true, so on staging this line lands in the hosting
      // provider's deploy log.
      console.log(
        local
          ? `+ seeded ${user.role}: ${user.email} / ${user.password}`
          : `+ seeded ${user.role}: ${user.email} (password from ${user.passwordEnv})`,
      );
    }
    console.log('Seed complete.');
  } finally {
    await client.end();
  }
}

main().catch((error) => {
  console.error(error);
  process.exit(1);
});
