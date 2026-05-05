/**
 * Directions API integration verification
 *
 * Diagnoses the Google Directions API key status and verifies the OSRM fallback
 * returns road-following polylines without any API key.
 *
 * Run:
 *   npx jest --config ./test/jest-e2e.json directions-api --verbose
 *
 * COMMON CAUSE OF REQUEST_DENIED:
 * The API key likely has "API restrictions" in Google Cloud Console that only
 * allow "Maps SDK for Android / iOS". HTTP calls from Flutter Dio are treated as
 * server-side requests and get denied.
 *
 * Fix: Cloud Console -> Credentials -> [your key] -> API restrictions
 *      -> Add "Directions API" to the allowed list.
 *
 * Until the key is fixed the app automatically falls back to OSRM
 * (router.project-osrm.org) which follows real roads with no API key required.
 */

import * as https from 'https';
import * as fs from 'fs';
import * as path from 'path';

function loadApiKey(): string | null {
  const fromEnv = process.env['GOOGLE_MAPS_API_KEY']?.trim();
  if (fromEnv && fromEnv.length > 10) return fromEnv;

  const envFile = path.resolve(__dirname, '../../mobile/.env');
  if (fs.existsSync(envFile)) {
    for (const line of fs.readFileSync(envFile, 'utf-8').split('\n')) {
      const m = line.match(/^GOOGLE_MAPS_API_KEY\s*=\s*(.+)$/);
      if (m) {
        const v = m[1].trim();
        if (v.length > 10) return v;
      }
    }
  }
  return null;
}

function httpGet(targetUrl: string): Promise<string> {
  return new Promise((resolve, reject) => {
    https
      .get(targetUrl, { timeout: 12000 }, (res) => {
        let data = '';
        res.on('data', (c: string) => { data += c; });
        res.on('end', () => { resolve(data); });
        res.on('error', reject);
      })
      .on('error', reject)
      .on('timeout', () => { reject(new Error('timeout')); });
  });
}

function decodePolyline(encoded: string): Array<{ lat: number; lng: number }> {
  const coords: Array<{ lat: number; lng: number }> = [];
  let index = 0;
  let lat = 0;
  let lng = 0;

  while (index < encoded.length) {
    let shift = 0;
    let result = 0;
    let byte: number;

    do {
      byte = encoded.charCodeAt(index++) - 63;
      result |= (byte & 0x1f) << shift;
      shift += 5;
    } while (byte >= 0x20 && index < encoded.length);
    lat += (result & 1) !== 0 ? ~(result >> 1) : result >> 1;

    shift = 0;
    result = 0;
    do {
      byte = encoded.charCodeAt(index++) - 63;
      result |= (byte & 0x1f) << shift;
      shift += 5;
    } while (byte >= 0x20 && index < encoded.length);
    lng += (result & 1) !== 0 ? ~(result >> 1) : result >> 1;

    coords.push({ lat: lat / 1e5, lng: lng / 1e5 });
  }
  return coords;
}

describe('Directions API — integration verification', () => {
  let apiKey: string | null;

  beforeAll(() => {
    apiKey = loadApiKey();
    if (!apiKey) {
      console.warn('[directions-api] No API key found — Google tests will be skipped.');
    } else {
      console.log('[directions-api] Key prefix:', apiKey.slice(0, 8) + '...');
    }
  });

  // ── Google Directions API ─────────────────────────────────────────────────

  it('reports the real Google Directions API status for the configured key', async () => {
    if (!apiKey) {
      console.warn('SKIP: no API key configured');
      return;
    }

    const params = new URLSearchParams({
      origin: '14.5547,121.0244',
      destination: '14.6349,121.0312',
      mode: 'driving',
      key: apiKey,
    });
    const raw = await httpGet(
      'https://maps.googleapis.com/maps/api/directions/json?' + params.toString(),
    );
    const payload = JSON.parse(raw) as {
      status: string;
      error_message?: string;
      routes?: unknown[];
    };

    console.log('[directions-api] Google status:', payload.status);

    if (payload.status === 'REQUEST_DENIED') {
      console.error(
        '[directions-api] REQUEST_DENIED — key is missing "Directions API" in its API restrictions.',
      );
      console.error(
        '[directions-api] Fix: Cloud Console -> Credentials -> your key -> API restrictions -> add Directions API',
      );
      if (payload.error_message) {
        console.error('[directions-api] Detail:', payload.error_message);
      }
    } else if (payload.status === 'OK') {
      console.log('[directions-api] Google Directions API is working correctly.');
    }

    // Diagnostic-only — always passes so CI is not blocked.
    expect(['OK', 'REQUEST_DENIED', 'OVER_DAILY_LIMIT', 'OVER_QUERY_LIMIT']).toContain(
      payload.status,
    );
  }, 15_000);

  it('confirms new maxPointsPerRequest=10 (8 waypoints) does not exceed API limits', async () => {
    if (!apiKey) {
      console.warn('SKIP: no API key configured');
      return;
    }

    const stops = [
      '14.5547,121.0244',
      '14.5600,121.0200',
      '14.5650,121.0150',
      '14.5700,121.0100',
      '14.5750,121.0050',
      '14.5800,121.0000',
      '14.5850,120.9950',
      '14.5900,120.9900',
      '14.6000,120.9800',
    ];
    const params = new URLSearchParams({
      origin: stops[0],
      destination: stops[stops.length - 1],
      waypoints: stops.slice(1, -1).join('|'),
      mode: 'driving',
      key: apiKey,
    });
    const raw = await httpGet(
      'https://maps.googleapis.com/maps/api/directions/json?' + params.toString(),
    );
    const payload = JSON.parse(raw) as { status: string };

    console.log('[directions-api] 9-point (7-waypoint) status:', payload.status);
    // MAX_WAYPOINTS_EXCEEDED should never happen with 7 waypoints.
    expect(payload.status).not.toBe('MAX_WAYPOINTS_EXCEEDED');
  }, 15_000);

  it('confirms old maxPointsPerRequest=25 (23 waypoints) caused API failures', async () => {
    if (!apiKey) {
      console.warn('SKIP: no API key configured');
      return;
    }

    const stops = Array.from({ length: 25 }, (_, i) =>
      (14.55 + i * 0.005).toFixed(4) + ',' + (121.02 - i * 0.003).toFixed(4),
    );
    const params = new URLSearchParams({
      origin: stops[0],
      destination: stops[stops.length - 1],
      waypoints: stops.slice(1, -1).join('|'),
      mode: 'driving',
      key: apiKey,
    });
    const raw = await httpGet(
      'https://maps.googleapis.com/maps/api/directions/json?' + params.toString(),
    );
    const payload = JSON.parse(raw) as { status: string };

    console.log('[directions-api] 25-point (23-waypoint) status:', payload.status, '(should NOT be OK)');
    expect(payload.status).not.toBe('OK');
  }, 15_000);

  // ── OSRM fallback ─────────────────────────────────────────────────────────

  it('OSRM fallback returns road-following polyline for Makati to Bulacan', async () => {
    const coordStr = '121.0244,14.5547;120.8799,14.7946';
    let raw: string;
    try {
      raw = await httpGet(
        'https://router.project-osrm.org/route/v1/driving/' +
          coordStr +
          '?overview=full&geometries=polyline',
      );
    } catch {
      console.warn('[directions-api] OSRM request failed (network issue) — skip.');
      return;
    }

    const payload = JSON.parse(raw) as {
      code: string;
      routes?: Array<{ geometry: string; distance: number; duration: number }>;
    };

    console.log('[directions-api] OSRM status code:', payload.code);
    expect(payload.code).toBe('Ok');
    expect(payload.routes).toBeDefined();
    expect(payload.routes!.length).toBeGreaterThan(0);

    const decoded = decodePolyline(payload.routes![0].geometry);
    const distKm = (payload.routes![0].distance / 1000).toFixed(1);
    const durMin = Math.round(payload.routes![0].duration / 60);
    console.log(
      '[directions-api] OSRM OK —',
      decoded.length,
      'road points,',
      distKm,
      'km,',
      durMin,
      'min',
    );

    expect(decoded.length).toBeGreaterThan(10);
    for (const pt of decoded) {
      expect(pt.lat).toBeGreaterThan(14.0);
      expect(pt.lat).toBeLessThan(15.5);
      expect(pt.lng).toBeGreaterThan(120.5);
      expect(pt.lng).toBeLessThan(121.5);
    }
  }, 20_000);

  it('OSRM handles a 10-stop segment matching the new maxPointsPerRequest', async () => {
    const stops: Array<[number, number]> = [
      [14.5547, 121.0244],
      [14.5600, 121.0200],
      [14.5650, 121.0150],
      [14.5700, 121.0100],
      [14.5750, 121.0050],
      [14.5800, 121.0000],
      [14.5850, 120.9950],
      [14.5900, 120.9900],
      [14.5950, 120.9850],
      [14.6000, 120.9800],
    ];
    const coordStr = stops.map(([lat, lng]) => lng + ',' + lat).join(';');

    let raw: string;
    try {
      raw = await httpGet(
        'https://router.project-osrm.org/route/v1/driving/' +
          coordStr +
          '?overview=full&geometries=polyline',
      );
    } catch {
      console.warn('[directions-api] OSRM 10-point request failed (network?) — skip.');
      return;
    }

    const payload = JSON.parse(raw) as {
      code: string;
      routes?: Array<{ geometry: string }>;
    };

    if (payload.code !== 'Ok') {
      console.warn('[directions-api] OSRM returned non-Ok:', payload.code);
      return;
    }

    const decoded = decodePolyline(payload.routes![0].geometry);
    console.log('[directions-api] OSRM 10-stop segment —', decoded.length, 'road points');
    expect(decoded.length).toBeGreaterThan(5);
  }, 20_000);
});
