// 704 connection-state guards (parity spec android-parity-spec.md §六).
//
// A6-4: the Connecting… state must have a hard cap — a valid address whose
// backend never answers may not spin forever (probeHealthWithTimeout).
// A6-3: recovery paths exist — the socket redials itself, and Reconnect wakes
// it at once; after a user Disconnect nothing reconnects on its own (G1-4).
// G1-2/3: connecting to a computer (typed or picked from the saved list)
// activates it immediately; G1-6: deleting the active one leaves nothing
// behind that could reconnect; G1-5: the Encryption row reads the e2e flag.

import test from 'node:test';
import assert from 'node:assert/strict';
import {
  AppState, CONN_DISCONNECTED, CONN_CONNECTING, CONN_ERROR,
  CONNECT_PROBE_TIMEOUT_MS, probeHealthWithTimeout, SavedServer
} from '../entry/src/main/ets/state/AppState';
import { ApiError, DirectBackend } from '../entry/src/main/ets/service/Backend';
import { HealthInfo } from '../entry/src/main/ets/service/AlmaApi';
import { ThreadSocket } from '../entry/src/main/ets/service/ThreadSocket';

const sleep = (ms: number): Promise<void> => new Promise((r: () => void) => setTimeout(r, ms));

function healthFixture(ok: boolean = true): HealthInfo {
  return { ok: ok, name: 'Test Mac', deviceId: 'dev-1', display: true, version: '10.43' };
}

function savedServer(id: string, url: string): SavedServer {
  return { id: id, url: url, name: 'computer ' + id, deviceId: '', lastUsedAt: 0, e2e: false, code: '' };
}

// ---------------------------------------------------------------- A6-4: the probe cap

test('probe cap is 5s (parity spec §六 A6-4: Connecting… never outlives it)', () => {
  assert.equal(CONNECT_PROBE_TIMEOUT_MS, 5000);
});

test('probeHealthWithTimeout resolves with the health info when the probe settles first', async () => {
  const h = await probeHealthWithTimeout(Promise.resolve(healthFixture()), 'http://192.168.1.5:23001', 500);
  assert.equal(h.ok, true);
  assert.equal(h.name, 'Test Mac');
});

test('A6-4: a probe that never answers rejects within the cap with a visible, retryable error', async () => {
  let resolveLate: ((h: HealthInfo) => void) | null = null;
  const never = new Promise<HealthInfo>((resolve: (h: HealthInfo) => void) => {
    resolveLate = resolve;
  });
  let resolved: HealthInfo | null = null;
  let rejected: Object | null = null;
  probeHealthWithTimeout(never, 'http://192.168.1.9:23001', 40)
    .then((h: HealthInfo) => { resolved = h; })
    .catch((e: Object) => { rejected = e; });
  await sleep(120);
  assert.ok(rejected !== null, 'must reject by the cap');
  assert.equal(resolved, null, 'must not resolve');
  const err = rejected as ApiError;
  assert.ok(err instanceof ApiError, 'timeout surfaces as an ApiError');
  assert.ok(err.message.includes('Could not reach http://192.168.1.9:23001'), 'error names the address');
  assert.ok(err.message.toLowerCase().includes('retry'), 'error tells the user they can retry');
  // The late answer must be discarded, not delivered afterwards.
  if (resolveLate !== null) {
    (resolveLate as (h: HealthInfo) => void)(healthFixture());
  }
  await sleep(30);
  assert.equal(resolved, null, 'late probe result is discarded after the timeout fired');
});

test('probeHealthWithTimeout passes the probe\'s own error through when it rejects first', async () => {
  const boom = new ApiError(7, 'backend exploded');
  await assert.rejects(
    probeHealthWithTimeout(Promise.reject(boom), 'http://x', 5000),
    (e: Object) => (e as ApiError).message === 'backend exploded'
  );
});

// ---------------------------------------------------------------- G1-5: Encryption row

test('G1-5: Encryption reads Transport only for the direct transport', () => {
  const s = AppState.I;
  const before = s.connE2e;
  s.connE2e = false;
  assert.equal(s.encryptionLabel(), 'Transport only');
  s.connE2e = before;
});

test('G1-5: Encryption reads End-to-end once the e2e relay tunnel is in use', () => {
  const s = AppState.I;
  const before = s.connE2e;
  s.connE2e = true;
  assert.equal(s.encryptionLabel(), 'End-to-end');
  s.connE2e = before;
});

// ---------------------------------------------------------------- G1-3 / G1-2 / A6-4 at state level

test('G1-3: connecting to a saved computer activates it immediately (saved-list Connect)', async () => {
  const s = AppState.I;
  s.servers = [savedServer('srv-a', 'http://192.168.1.5:23001'), savedServer('srv-b', 'http://192.168.1.6:23001')];
  s.activeServerId = 'srv-a';
  s.connState = CONN_DISCONNECTED;
  const p = s.connect(s.servers[1]);
  // The synchronous prefix must already have switched the active computer and
  // entered Connecting… — no restart, no waiting for the probe.
  assert.equal(s.activeServerId, 'srv-b');
  assert.equal(s.connState, CONN_CONNECTING);
  assert.ok(s.servers[1].lastUsedAt > 0, 'lastUsedAt is bumped so cold start reads back the same computer');
  await p;
  // The probe cannot reach anything in host tests — the state must be a
  // visible error (A6-2/A6-4), never a stuck Connecting….
  assert.equal(s.connState, CONN_ERROR);
  assert.ok(s.connError.length > 0);
  // A stays in the list and can be switched back to.
  assert.equal(s.servers.length, 2);
  const back = s.connect(s.servers[0]);
  assert.equal(s.activeServerId, 'srv-a');
  await back;
  s.connState = CONN_DISCONNECTED;
  s.connError = '';
});

test('G1-2: connecting from a typed address that is already saved reuses the entry (no duplicate)', async () => {
  const s = AppState.I;
  s.servers = [savedServer('srv-a', 'http://192.168.1.5:23001')];
  s.activeServerId = '';
  s.connState = CONN_DISCONNECTED;
  // Retyping the saved address (a trailing slash is normalized away) reconnects
  // the existing entry. Dedupe is by exact normalized string — a differently
  // cased retype would save a second entry, which spec §六 known-gap ② accepts.
  await s.addServerFromInput('http://192.168.1.5:23001/');
  assert.equal(s.servers.length, 1, 'same computer, one entry');
  assert.equal(s.activeServerId, 'srv-a');
  assert.equal(s.connState, CONN_ERROR, 'probe fails in host tests, but the activation already happened');
  s.servers = [];
  s.activeServerId = '';
  s.connState = CONN_DISCONNECTED;
  s.connError = '';
});

test('G1-2: a new address is only saved after its probe succeeds — a failed probe leaves the list alone', async () => {
  const s = AppState.I;
  s.servers = [savedServer('srv-a', 'http://192.168.1.5:23001')];
  s.activeServerId = 'srv-a';
  s.connState = CONN_DISCONNECTED;
  await s.addServer('http://192.168.1.7:23001');
  assert.equal(s.connState, CONN_ERROR);
  assert.equal(s.servers.length, 1, 'unreachable computer is not saved');
  assert.equal(s.activeServerId, 'srv-a', 'the previous computer stays active');
  s.servers = [];
  s.activeServerId = '';
  s.connState = CONN_DISCONNECTED;
  s.connError = '';
});

// ---------------------------------------------------------------- G1-6: deleting computers

test('G1-6: deleting the active computer removes it and does not auto-reconnect; others survive', async () => {
  const s = AppState.I;
  s.servers = [savedServer('srv-a', 'http://192.168.1.5:23001'), savedServer('srv-b', 'http://192.168.1.6:23001')];
  s.activeServerId = 'srv-a';
  s.connState = CONN_CONNECTING;
  await s.removeServer('srv-a');
  assert.equal(s.servers.length, 1);
  assert.equal(s.servers[0].id, 'srv-b', 'the other computer is kept');
  assert.equal(s.activeServerId, '', 'no auto-fallback to another computer');
  assert.equal(s.connState, CONN_DISCONNECTED);
  assert.equal(s.sock === null || s.sock === undefined, true, 'socket torn down — nothing to reconnect with');
  s.servers = [];
});

test('G1-6: deleting a non-active computer leaves the connection alone', async () => {
  const s = AppState.I;
  s.servers = [savedServer('srv-a', 'http://192.168.1.5:23001'), savedServer('srv-b', 'http://192.168.1.6:23001')];
  s.activeServerId = 'srv-a';
  s.connState = CONN_CONNECTING;
  await s.removeServer('srv-b');
  assert.equal(s.servers.length, 1);
  assert.equal(s.activeServerId, 'srv-a');
  assert.equal(s.connState, CONN_CONNECTING);
  s.servers = [];
  s.connState = CONN_DISCONNECTED;
});

// ---------------------------------------------------------------- G1-4 / A6-3: socket redial semantics

interface FakeSocket {
  onOpen: () => void;
  onText: (text: string) => void;
  onClosed: () => void;
  send: (text: string) => Promise<void>;
  close: () => Promise<void>;
}

/** A backend whose socket() just counts dials and hands back controllable fakes. */
function countingBackend(): { backend: DirectBackend; dials: FakeSocket[] } {
  const dials: FakeSocket[] = [];
  const backend = {
    socket: (path: string): FakeSocket => {
      const s: FakeSocket = {
        onOpen: () => {},
        onText: (t: string) => {},
        onClosed: () => {},
        send: async (t: string) => {},
        close: async () => {},
      };
      dials.push(s);
      return s;
    }
  };
  return { backend: backend as unknown as DirectBackend, dials: dials };
}

test('G1-4: after stop() (Disconnect) the socket never redials on its own', async () => {
  const { backend, dials } = countingBackend();
  const sock = new ThreadSocket(backend);
  sock.start();
  assert.equal(dials.length, 1);
  // The link drops (unhealthy session) — the socket would schedule a redial.
  dials[0].onClosed();
  sock.stop(); // the Disconnect path: cancels the pending redial and goes deaf
  await sleep(1300); // longer than the 1s backoff the drop scheduled
  assert.equal(dials.length, 1, 'no redial after Disconnect — reconnecting is only a user action');
});

test('A6-3: an unhealthy drop redials by itself (auto-recovery exists)', async () => {
  const { backend, dials } = countingBackend();
  const sock = new ThreadSocket(backend);
  sock.start();
  dials[0].onClosed(); // drop right after connecting → 1s backoff
  await sleep(1300);
  assert.equal(dials.length, 2, 'the socket redials itself after the backoff');
  await sock.stop();
});

test('A6-3/G1-4: Reconnect after a Disconnect dials immediately (user action)', async () => {
  const { backend, dials } = countingBackend();
  const sock = new ThreadSocket(backend);
  sock.start();
  sock.stop();
  await sleep(50);
  assert.equal(dials.length, 1);
  sock.redialNow(); // what AppState.retryConnection reaches through the live socket
  assert.equal(dials.length, 2, 'redialNow after stop() starts a fresh dial at once');
  await sock.stop();
});
