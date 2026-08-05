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
    password: 'admin123',
    role: 'admin',
    fullName: 'Renier Alvarez',
    contactNumber: '09170000001',
  },
  {
    email: 'rider@renierexpress.local',
    password: 'rider123',
    role: 'rider',
    fullName: 'Demo Rider',
    contactNumber: '09170000002',
  },
  {
    email: 'member@renierexpress.local',
    password: 'member123',
    role: 'member',
    fullName: 'Demo Member',
    contactNumber: '09170000003',
  },
];

async function main() {
  const connectionString = process.env.DATABASE_URL;
  if (!connectionString) {
    throw new Error('DATABASE_URL is not set');
  }
  const client = new Client({
    connectionString,
    ssl:
      process.env.PG_SSL === 'require'
        ? { rejectUnauthorized: false }
        : undefined,
  });
  await client.connect();

  try {
    for (const user of USERS) {
      const existing = await client.query(
        'SELECT id FROM profiles WHERE lower(email) = lower($1) LIMIT 1',
        [user.email],
      );
      if (existing.rows[0]) {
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
      console.log(`+ seeded ${user.role}: ${user.email} / ${user.password}`);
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
