// 704 first batch: A6-4 / G1 connection semantics.
//
// A6-4 (parity spec §六): Connecting… must have a hard cap. probeHealthWithTimeout
// bounds the health probe behind Connect / Add — a valid address whose backend
// never answers surfaces a visible error in CONNECT_PROBE_TIMEOUT_MS instead of
// hanging on the transport timeouts (15s connect / 60s read).

import test from 'node:test';
import assert from 'node:assert/strict';
import { ApiError } from '../entry/src/main/ets/service/Backend';
import { HealthInfo } from '../entry/src/main/ets/service/AlmaApi';
import { CONNECT_PROBE_TIMEOUT_MS, probeHealthWithTimeout } from '../entry/src/main/ets/state/AppState';

function health(version: string): HealthInfo {
  return { version: version, claude: null, codex: null, gemini: null } as HealthInfo;
}

test('CONNECT_PROBE_TIMEOUT_MS is the A6-4 hard cap', () => {
  assert.equal(typeof CONNECT_PROBE_TIMEOUT_MS, 'number');
  assert.ok(CONNECT_PROBE_TIMEOUT_MS > 0 && CONNECT_PROBE_TIMEOUT_MS <= 10000,
    'cap must be tight enough that Connecting never spins for the transport timeouts');
});

test('probe resolves with the health info when the backend answers in time', async () => {
  const slow = new Promise<HealthInfo>((resolve) => {
    setTimeout(() => resolve(health('10.43')), 20);
  });
  const h = await probeHealthWithTimeout(slow, 'http://127.0.0.1:23011', 1000);
  assert.equal(h.version, '10.43');
});

test('probe rejects with a timeout ApiError when the backend never answers', async () => {
  const never = new Promise<HealthInfo>(() => {});
  await assert.rejects(
    () => probeHealthWithTimeout(never, 'http://127.0.0.1:23011', 30),
    (err: Object) => {
      assert.ok(err instanceof ApiError, 'timeout must surface as ApiError');
      const msg = (err as Error).message;
      assert.ok(msg.includes('http://127.0.0.1:23011'), 'error must carry the address');
      assert.ok(msg.includes('retry'), 'error must invite the user to tap Connect again');
      return true;
    },
  );
});

test('probe rejects with the probe\'s own error when it fails before the cap', async () => {
  const boom = new Promise<HealthInfo>((_, reject) => {
    setTimeout(() => reject(new ApiError(0, 'ECONNREFUSED')), 10);
  });
  await assert.rejects(
    () => probeHealthWithTimeout(boom, 'http://127.0.0.1:23011', 5000),
    (err: Object) => {
      assert.ok((err as Error).message.includes('ECONNREFUSED'));
      return true;
    },
  );
});

test('a late result after the cap fired is discarded (no double settle)', async () => {
  let settled = 0;
  const late = new Promise<HealthInfo>((resolve) => {
    setTimeout(() => {
      settled += 1;
      resolve(health('late'));
    }, 60);
  });
  await assert.rejects(() => probeHealthWithTimeout(late, 'http://x', 20), ApiError);
  await new Promise((r) => setTimeout(r, 100));
  assert.equal(settled, 1, 'underlying promise must settle exactly once, discarded');
});
