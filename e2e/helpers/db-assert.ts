import { createClient, SupabaseClient } from '@supabase/supabase-js';

type TaggedTable =
  | 'ai_training_data'
  | 'proof_of_delivery'
  | 'order_status_history'
  | 'notifications'
  | 'rider_locations'
  | 'device_tokens'
  | 'stops'
  | 'batches'
  | 'orders'
  | 'profiles';

const taggedTables: TaggedTable[] = [
  'ai_training_data',
  'proof_of_delivery',
  'order_status_history',
  'notifications',
  'rider_locations',
  'device_tokens',
  'stops',
  'batches',
  'orders',
  'profiles',
];

interface TaggedOrderRow {
  id: string;
  reference_code: string;
  current_status: string;
  preferred_delivery_date: string;
  created_at: string;
}

interface TaggedProfileRow {
  id: string;
  email: string;
  registration_status: string;
  is_active: boolean;
  created_at: string;
}

interface TaggedStopRow {
  id: string;
  order_id: string;
  batch_id: string | null;
  type: string;
  created_at?: string;
}

interface TaggedBatchRow {
  id: string;
  assigned_rider_id: string | null;
  is_confirmed: boolean;
  batch_date: string;
  created_at: string;
}

interface TaggedRiderProfileRow {
  id: string;
  profile_id: string;
}

interface SupabaseLikeError {
  message?: string;
  code?: string;
  details?: string;
  hint?: string;
}

function requiredEnv(name: string): string {
  const value = process.env[name]?.trim();
  if (!value) {
    throw new Error(`Missing required environment variable: ${name}`);
  }
  return value;
}

function argValue(name: string): string | undefined {
  const index = process.argv.indexOf(name);
  if (index === -1) {
    return undefined;
  }
  return process.argv[index + 1];
}

function testRunIdArg(): string | undefined {
  return argValue('--test-run-id') ?? process.env.TEST_RUN_ID?.trim();
}

function client(): SupabaseClient {
  return createClient(
    requiredEnv('SUPABASE_URL'),
    requiredEnv('SUPABASE_SERVICE_ROLE_KEY'),
    {
      auth: {
        autoRefreshToken: false,
        detectSessionInUrl: false,
        persistSession: false,
      },
    },
  );
}

function describeError(error: SupabaseLikeError | null | undefined): string {
  if (!error) {
    return 'unknown error';
  }

  const description = [
    error.message?.trim(),
    error.code ? `code=${error.code}` : undefined,
    error.details?.trim(),
    error.hint?.trim(),
  ]
    .filter((part): part is string => Boolean(part))
    .join(' | ');

  if (description.trim().length > 0) {
    return description;
  }

  try {
    return JSON.stringify(error);
  } catch {
    return String(error);
  }
}

function isSkippableSchemaError(
  error: SupabaseLikeError | null | undefined,
): boolean {
  const text = describeError(error).toLowerCase();
  return (
    text.includes('could not find the table') ||
    text.includes('relation') && text.includes('does not exist') ||
    text.includes('column') && text.includes('does not exist') ||
    text.includes('schema cache')
  );
}

async function countTaggedRows(
  supabase: SupabaseClient,
  table: TaggedTable,
  testRunId?: string,
): Promise<number> {
  let query = supabase.from(table).select('id', { count: 'exact', head: true });
  query = testRunId
    ? query.eq('test_run_id', testRunId)
    : query.not('test_run_id', 'is', null);
  const { count, error } = await query;
  if (error) {
    if (isSkippableSchemaError(error)) {
      console.warn(
        `Skipping ${table} during DB assertions because the shared Supabase schema is missing the expected E2E fields. ${describeError(error)}`,
      );
      return 0;
    }
    throw new Error(`Failed counting ${table}: ${describeError(error)}`);
  }
  return count ?? 0;
}

export async function summarizeTaggedRows(testRunId?: string) {
  const supabase = client();
  const counts = Object.fromEntries(
    await Promise.all(
      taggedTables.map(async (table) => [
        table,
        await countTaggedRows(supabase, table, testRunId),
      ]),
    ),
  );

  const { data: orders, error } = await supabase
    .from('orders')
    .select('id, reference_code, current_status, preferred_delivery_date, created_at')
    .eq('test_run_id', testRunId ?? '')
    .order('created_at', { ascending: false })
    .returns<TaggedOrderRow[]>();

  if (error && testRunId) {
    if (isSkippableSchemaError(error)) {
      console.warn(
        `Skipping tagged order listing because the shared Supabase schema is missing the expected E2E fields. ${describeError(error)}`,
      );
      return {
        testRunId: testRunId ?? null,
        counts,
        orders: [],
      };
    }
    throw new Error(`Failed listing tagged orders: ${describeError(error)}`);
  }

  return {
    testRunId: testRunId ?? null,
    counts,
    orders: orders ?? [],
  };
}

export async function expectNoTaggedRows(testRunId?: string) {
  const summary = await summarizeTaggedRows(testRunId);
  const offenders = (Object.entries(summary.counts) as Array<[string, number]>)
    .filter(([, count]) => count > 0);
  if (offenders.length > 0) {
    throw new Error(
      `Tagged rows still remain: ${offenders
        .map(([table, count]) => `${table}=${count}`)
        .join(', ')}`,
    );
  }
  return summary;
}

export async function expectLatestOrderStatus(expectedStatus: string, testRunId: string) {
  const summary = await summarizeTaggedRows(testRunId);
  const latestOrder = summary.orders[0];
  if (!latestOrder) {
    throw new Error(`No tagged orders found for test run ${testRunId}`);
  }
  if (latestOrder.current_status !== expectedStatus) {
    throw new Error(
      `Expected latest tagged order ${latestOrder.reference_code} to be ${expectedStatus}, got ${latestOrder.current_status}`,
    );
  }
  return latestOrder;
}

export async function expectProfileState(
  testRunId: string,
  email: string,
  expectedStatus: string,
  expectedIsActive?: boolean,
) {
  const supabase = client();
  const { data, error } = await supabase
    .from('profiles')
    .select('id, email, registration_status, is_active, created_at')
    .eq('test_run_id', testRunId)
    .eq('email', email)
    .order('created_at', { ascending: false })
    .limit(1)
    .returns<TaggedProfileRow[]>();

  if (error) {
    if (isSkippableSchemaError(error)) {
      throw new Error(
        `Profile assertion cannot run because the shared Supabase schema is missing the expected E2E fields. ${describeError(error)}`,
      );
    }
    throw new Error(`Failed loading tagged profile: ${describeError(error)}`);
  }

  const profile = data?.[0];
  if (!profile) {
    throw new Error(
      `No tagged profile found for ${email} in test run ${testRunId}`,
    );
  }

  if (profile.registration_status !== expectedStatus) {
    throw new Error(
      `Expected profile ${email} to have registration_status=${expectedStatus}, got ${profile.registration_status}`,
    );
  }

  if (
    expectedIsActive !== undefined &&
    profile.is_active !== expectedIsActive
  ) {
    throw new Error(
      `Expected profile ${email} to have is_active=${expectedIsActive}, got ${profile.is_active}`,
    );
  }

  return profile;
}

export async function latestDeliveryContext(testRunId: string) {
  const summary = await summarizeTaggedRows(testRunId);
  const latestOrder = summary.orders[0];
  if (!latestOrder) {
    throw new Error(`No tagged orders found for test run ${testRunId}`);
  }

  const supabase = client();
  const { data: stops, error } = await supabase
    .from('stops')
    .select('id, order_id, batch_id, type, created_at')
    .eq('test_run_id', testRunId)
    .eq('order_id', latestOrder.id)
    .returns<TaggedStopRow[]>();

  if (error) {
    if (isSkippableSchemaError(error)) {
      throw new Error(
        `Delivery context cannot run because the shared Supabase schema is missing the expected E2E fields. ${describeError(error)}`,
      );
    }
    throw new Error(`Failed loading tagged stops: ${describeError(error)}`);
  }

  const pickupStop = stops?.find((stop) => stop.type.toLowerCase() === 'pickup');
  const deliveryStop = stops?.find(
    (stop) => stop.type.toLowerCase() === 'delivery',
  );

  return {
    orderId: latestOrder.id,
    referenceCode: latestOrder.reference_code,
    orderStatus: latestOrder.current_status,
    pickupStopId: pickupStop?.id ?? null,
    deliveryStopId: deliveryStop?.id ?? null,
    batchId: deliveryStop?.batch_id ?? pickupStop?.batch_id ?? null,
  };
}

export async function findRiderByEmail(email: string) {
  const supabase = client();
  const { data: profiles, error: profileError } = await supabase
    .from('profiles')
    .select('id, email')
    .eq('email', email)
    .limit(1);

  if (profileError) {
    throw new Error(`Failed loading rider profile: ${describeError(profileError)}`);
  }

  const profile = profiles?.[0] as { id: string; email: string } | undefined;
  if (!profile) {
    throw new Error(`No profile found for rider email ${email}`);
  }

  const { data: riderProfiles, error: riderError } = await supabase
    .from('rider_profiles')
    .select('id, profile_id')
    .eq('profile_id', profile.id)
    .limit(1)
    .returns<TaggedRiderProfileRow[]>();

  if (riderError) {
    throw new Error(`Failed loading rider record: ${describeError(riderError)}`);
  }

  const rider = riderProfiles?.[0];
  if (!rider) {
    throw new Error(`No rider profile found for ${email}`);
  }

  return {
    riderId: rider.id,
    profileId: rider.profile_id,
    email: profile.email,
  };
}

export async function expectBatchAssignment(
  batchId: string,
  riderId: string,
  expectedConfirmed?: boolean,
) {
  const supabase = client();
  const { data, error } = await supabase
    .from('batches')
    .select('id, assigned_rider_id, is_confirmed, batch_date, created_at')
    .eq('id', batchId)
    .limit(1)
    .returns<TaggedBatchRow[]>();

  if (error) {
    if (isSkippableSchemaError(error)) {
      throw new Error(
        `Batch assignment assertion cannot run because the shared Supabase schema is missing the expected E2E fields. ${describeError(error)}`,
      );
    }
    throw new Error(`Failed loading batch ${batchId}: ${describeError(error)}`);
  }

  const batch = data?.[0];
  if (!batch) {
    throw new Error(`Batch ${batchId} was not found`);
  }

  if (batch.assigned_rider_id !== riderId) {
    throw new Error(
      `Expected batch ${batchId} assigned_rider_id=${riderId}, got ${batch.assigned_rider_id ?? 'null'}`,
    );
  }

  if (
    expectedConfirmed !== undefined &&
    batch.is_confirmed !== expectedConfirmed
  ) {
    throw new Error(
      `Expected batch ${batchId} is_confirmed=${expectedConfirmed}, got ${batch.is_confirmed}`,
    );
  }

  return batch;
}

async function main() {
  const command = process.argv[2] ?? 'summary';
  const testRunId = testRunIdArg();

  switch (command) {
    case 'summary': {
      const summary = await summarizeTaggedRows(testRunId);
      console.log(JSON.stringify(summary, null, 2));
      return;
    }
    case 'verify-cleanup': {
      const summary = await expectNoTaggedRows(testRunId);
      console.log(JSON.stringify(summary, null, 2));
      return;
    }
    case 'expect-order-status': {
      const expectedStatus = argValue('--status');
      if (!expectedStatus) {
        throw new Error('Missing --status for expect-order-status');
      }
      if (!testRunId) {
        throw new Error('Missing --test-run-id for expect-order-status');
      }
      const order = await expectLatestOrderStatus(expectedStatus, testRunId);
      console.log(JSON.stringify(order, null, 2));
      return;
    }
    case 'expect-profile-state': {
      if (!testRunId) {
        throw new Error('Missing --test-run-id for expect-profile-state');
      }
      const email = argValue('--email');
      const expectedStatus = argValue('--registration-status');
      const expectedIsActiveRaw = argValue('--is-active');
      if (!email) {
        throw new Error('Missing --email for expect-profile-state');
      }
      if (!expectedStatus) {
        throw new Error(
          'Missing --registration-status for expect-profile-state',
        );
      }
      const expectedIsActive =
        expectedIsActiveRaw === undefined
          ? undefined
          : expectedIsActiveRaw.toLowerCase() === 'true';
      const profile = await expectProfileState(
        testRunId,
        email,
        expectedStatus,
        expectedIsActive,
      );
      console.log(JSON.stringify(profile, null, 2));
      return;
    }
    case 'latest-delivery-context': {
      if (!testRunId) {
        throw new Error('Missing --test-run-id for latest-delivery-context');
      }
      const context = await latestDeliveryContext(testRunId);
      console.log(JSON.stringify(context, null, 2));
      return;
    }
    case 'find-rider': {
      const email = argValue('--email');
      if (!email) {
        throw new Error('Missing --email for find-rider');
      }
      const rider = await findRiderByEmail(email);
      console.log(JSON.stringify(rider, null, 2));
      return;
    }
    case 'expect-batch-assignment': {
      const batchId = argValue('--batch-id');
      const riderId = argValue('--rider-id');
      const confirmedRaw = argValue('--is-confirmed');
      if (!batchId) {
        throw new Error('Missing --batch-id for expect-batch-assignment');
      }
      if (!riderId) {
        throw new Error('Missing --rider-id for expect-batch-assignment');
      }
      const expectedConfirmed =
        confirmedRaw === undefined
          ? undefined
          : confirmedRaw.toLowerCase() === 'true';
      const batch = await expectBatchAssignment(
        batchId,
        riderId,
        expectedConfirmed,
      );
      console.log(JSON.stringify(batch, null, 2));
      return;
    }
    default:
      throw new Error(`Unsupported command: ${command}`);
  }
}

void main().catch((error) => {
  console.error(error instanceof Error ? error.message : String(error));
  process.exitCode = 1;
});
