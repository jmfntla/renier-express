type Json =
  | null
  | boolean
  | number
  | string
  | Json[]
  | { [key: string]: Json };

interface SessionPayload {
  accessToken?: string;
}

interface MemberSummary {
  id: string;
  email: string;
  registrationStatus: string;
}

interface BatchSummary {
  id: string;
  assignedRiderName?: string;
}

interface AdminRiderSummary {
  id: string;
  email: string;
}

interface RouteBatch {
  id: string;
  stops: Array<{
    id: string;
    orderId: string;
    type: string;
    isCompleted: boolean;
    orderStatus?: string;
  }>;
}

const apiBaseUrl =
  process.env.API_BASE_URL?.trim().replace(/\/$/, '') ??
  'http://127.0.0.1:3000';

const testRunId = process.env.TEST_RUN_ID?.trim() ?? argValue('--test-run-id');

function argValue(name: string): string | undefined {
  const index = process.argv.indexOf(name);
  if (index === -1) {
    return undefined;
  }
  return process.argv[index + 1];
}

function requiredArg(name: string): string {
  const value = argValue(name)?.trim();
  if (!value) {
    throw new Error(`Missing required argument: ${name}`);
  }
  return value;
}

async function request<T>(
  path: string,
  init: RequestInit = {},
  accessToken?: string,
): Promise<T> {
  const headers = new Headers(init.headers);
  headers.set('Content-Type', 'application/json');
  headers.set('Accept', 'application/json');
  if (accessToken) {
    headers.set('Authorization', `Bearer ${accessToken}`);
  }
  if (testRunId) {
    headers.set('X-Test-Run-Id', testRunId);
  }

  const response = await fetch(`${apiBaseUrl}${path}`, {
    ...init,
    headers,
  });
  const payload = (await response.json().catch(() => null)) as Json;
  if (!response.ok) {
    throw new Error(
      `Request failed ${response.status} ${response.statusText}: ${JSON.stringify(payload)}`,
    );
  }

  if (
    payload &&
    typeof payload === 'object' &&
    !Array.isArray(payload) &&
    'data' in payload
  ) {
    return (payload as { data: T }).data;
  }
  return payload as T;
}

async function login(email: string, password: string): Promise<string> {
  const payload = await request<SessionPayload>('/auth/login', {
    method: 'POST',
    body: JSON.stringify({ email, password }),
  });
  if (!payload.accessToken) {
    throw new Error(`Login succeeded without an access token for ${email}`);
  }
  return payload.accessToken;
}

async function adminToken(): Promise<string> {
  return login(
    process.env.E2E_ADMIN_EMAIL?.trim() ?? 'admin@renierexpress.local',
    process.env.E2E_ADMIN_PASSWORD?.trim() ?? 'admin123',
  );
}

async function riderToken(): Promise<string> {
  return login(
    process.env.E2E_RIDER_EMAIL?.trim() ??
      argValue('--rider-email')?.trim() ??
      'rider@renierexpress.local',
    process.env.E2E_RIDER_PASSWORD?.trim() ??
      argValue('--rider-password')?.trim() ??
      'rider123',
  );
}

async function approveMember(email: string) {
  const token = await adminToken();
  const members = await request<MemberSummary[]>('/admin/members', {}, token);
  const member = members.find(
    (item) => item.email.toLowerCase() === email.toLowerCase(),
  );
  if (!member) {
    throw new Error(`Member ${email} not found`);
  }
  await request(`/admin/members/${member.id}/verify`, { method: 'POST' }, token);
  return member.id;
}

async function generateBatches(date: string) {
  const token = await adminToken();
  return request<{ date: string; batches: BatchSummary[] }>(
    '/admin/batches/generate',
    {
      method: 'POST',
      body: JSON.stringify({ date }),
    },
    token,
  );
}

async function assignFirstBatch(date: string, riderEmail: string) {
  const token = await adminToken();
  const [riders, batches] = await Promise.all([
    request<AdminRiderSummary[]>('/admin/riders', {}, token),
    request<BatchSummary[]>(`/admin/batches?date=${encodeURIComponent(date)}`, {}, token),
  ]);

  const rider = riders.find(
    (item) => item.email.toLowerCase() === riderEmail.toLowerCase(),
  );
  if (!rider) {
    throw new Error(`Rider ${riderEmail} not found`);
  }

  const batch = batches.find((item) => !item.assignedRiderName) ?? batches[0];
  if (!batch) {
    throw new Error(`No batch found for ${date}`);
  }

  return request(
    `/admin/batches/${batch.id}`,
    {
      method: 'PATCH',
      body: JSON.stringify({
        assignedRiderId: rider.id,
        isConfirmed: true,
      }),
    },
    token,
  );
}

async function prepareOutForDelivery() {
  const token = await riderToken();
  const route = await request<RouteBatch[]>('/rider/route/today', {}, token);
  const stops = route
    .flatMap((batch) => batch.stops)
    .sort((left, right) => {
      if (left.type === right.type) {
        return left.orderId.localeCompare(right.orderId);
      }
      return left.type.localeCompare(right.type);
    });

  const pickup = stops.find((stop) => stop.type === 'pickup' && !stop.isCompleted);
  if (pickup) {
    await request(
      `/orders/${pickup.orderId}/status`,
      {
        method: 'PATCH',
        body: JSON.stringify({
          toStatus: 'picked_up',
          remarks: 'Prepared by E2E API driver',
        }),
      },
      token,
    );
  }

  const delivery = stops.find(
    (stop) =>
      stop.type === 'delivery' &&
      !stop.isCompleted &&
      stop.orderStatus !== 'out_for_delivery',
  );

  if (!delivery) {
    throw new Error('No delivery stop available to prepare for POD');
  }

  await request(
    `/orders/${delivery.orderId}/status`,
    {
      method: 'PATCH',
      body: JSON.stringify({
        toStatus: 'out_for_delivery',
        remarks: 'Prepared by E2E API driver',
      }),
    },
    token,
  );

  return delivery;
}

async function main() {
  const command = process.argv[2];
  switch (command) {
    case 'approve-member': {
      const email = requiredArg('--email');
      const memberId = await approveMember(email);
      console.log(JSON.stringify({ approved: true, memberId, email }, null, 2));
      return;
    }
    case 'generate-batches': {
      const date = requiredArg('--date');
      const result = await generateBatches(date);
      console.log(JSON.stringify(result, null, 2));
      return;
    }
    case 'assign-first-batch': {
      const date = requiredArg('--date');
      const riderEmail =
        argValue('--rider-email')?.trim() ?? 'rider@renierexpress.local';
      const result = await assignFirstBatch(date, riderEmail);
      console.log(JSON.stringify(result, null, 2));
      return;
    }
    case 'prepare-out-for-delivery': {
      const result = await prepareOutForDelivery();
      console.log(JSON.stringify(result, null, 2));
      return;
    }
    default:
      throw new Error(
        'Unsupported command. Use approve-member, generate-batches, assign-first-batch, or prepare-out-for-delivery.',
      );
  }
}

void main().catch((error) => {
  console.error(error instanceof Error ? error.message : String(error));
  process.exitCode = 1;
});
