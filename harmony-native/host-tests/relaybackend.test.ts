// A3 layer 3 — relay/RelayBackend.ets + the AppState e2e entry.
//
// RelayBackend adapts the RelayTunnel to the AlmaBackend interface that
// AlmaApi / ThreadSocket already consume, so the app layer does not care
// whether bytes travel over LAN HTTP or the E2E relay. It is driven against a
// fake tunnel (the real tunnel is covered by relaytunnel.test.ts), and the
// AppState entry is checked through addServerFromInput on the real
// alma://connect?u=…&k=…&e2e=1 pairing link shape ops serves.

import test from 'node:test';
import assert from 'node:assert/strict';
import { RelayBackend, RelaySocket, relayFailure } from '../entry/src/main/ets/relay/RelayBackend';
import { RelayTunnel, RelayErrorTunnel, TunnelResponse } from '../entry/src/main/ets/relay/RelayTunnel';
import { ApiError } from '../entry/src/main/ets/service/Backend';
import { AppState, CONN_ERROR } from '../entry/src/main/ets/state/AppState';
import { utf8Bytes, utf8String } from '../entry/src/main/ets/relay/RelayCrypto';

class FakeTunnelSocket {
  onText: (text: string) => void = () => {};
  onClosed: () => void = () => {};
  sent: string[] = [];
  closed = false;

  async send(text: string): Promise<void> {
    this.sent.push(text);
  }

  async close(): Promise<void> {
    this.closed = true;
  }
}

class FakeTunnel {
  calls: { method: string; path: string; headers: Record<string, string>; body: Uint8Array | null; timeoutMs: number }[] = [];
  reply: TunnelResponse = { status: 200, headers: { 'content-type': 'application/json' }, body: utf8Bytes('{"ok":true}') };
  error: RelayErrorTunnel | null = null;
  sockets: FakeTunnelSocket[] = [];

  async request(method: string, path: string, headers: Record<string, string> = {}, body: Uint8Array | null = null,
    timeoutMs: number = 60000): Promise<TunnelResponse> {
    this.calls.push({ method: method, path: path, headers: headers, body: body, timeoutMs: timeoutMs });
    if (this.error !== null) {
      throw this.error;
    }
    return this.reply;
  }

  async openSocket(_path: string): Promise<FakeTunnelSocket> {
    const s = new FakeTunnelSocket();
    this.sockets.push(s);
    return s;
  }
}

function fakeBackend(t: FakeTunnel): RelayBackend {
  return new RelayBackend(t as unknown as RelayTunnel, 'http://127.0.0.1:23020/');
}

const tick = (): Promise<void> => new Promise((r: () => void) => setTimeout(r, 0));

test('RelayBackend: base/host come from the relay origin; transport is marked encrypted', () => {
  const b = fakeBackend(new FakeTunnel());
  assert.equal(b.base, 'http://127.0.0.1:23020');
  assert.equal(b.host, '127.0.0.1');
  assert.equal(b.isEncrypted, true);
});

test('RelayBackend.request: text body goes out as UTF-8 bytes and the reply bytes come back as text', async () => {
  const t = new FakeTunnel();
  const b = fakeBackend(t);
  const r = await b.request('POST', '/api/threads', { 'content-type': 'application/json' }, '{"title":"hi"}', 1234);
  assert.equal(t.calls.length, 1);
  assert.equal(t.calls[0].method, 'POST');
  assert.equal(t.calls[0].path, '/api/threads');
  assert.equal(t.calls[0].timeoutMs, 1234);
  assert.ok(t.calls[0].body instanceof Uint8Array);
  assert.equal(utf8String(t.calls[0].body as Uint8Array), '{"title":"hi"}');
  assert.equal(r.status, 200);
  assert.equal(r.body, '{"ok":true}');
  assert.equal(r.headers['content-type'], 'application/json');
});

test('RelayBackend.request: GET carries no body', async () => {
  const t = new FakeTunnel();
  const b = fakeBackend(t);
  await b.get('/api/threads?fields=list', {});
  assert.equal(t.calls[0].method, 'GET');
  assert.equal(t.calls[0].body, null);
});

test('RelayBackend.postJson / putJson / delete mirror DirectBackend', async () => {
  const t = new FakeTunnel();
  const b = fakeBackend(t);
  await b.postJson('/api/threads', { 'title': 'x' });
  assert.equal(t.calls[0].method, 'POST');
  assert.equal(t.calls[0].headers['content-type'], 'application/json');
  assert.equal(utf8String(t.calls[0].body as Uint8Array), '{"title":"x"}');
  await b.putJson('/api/threads/1', { 'title': 'y' });
  assert.equal(t.calls[1].method, 'PUT');
  assert.equal(t.calls[1].headers['content-type'], 'application/json');
  await b.delete('/api/threads/1');
  assert.equal(t.calls[2].method, 'DELETE');
  assert.equal(t.calls[2].body, null);
});

test('RelayBackend: a tunnel failure surfaces as an ApiError carrying the tunnel message', async () => {
  const t = new FakeTunnel();
  t.error = new RelayErrorTunnel('replaced', 'This computer\'s pairing code was changed. Pair again.');
  const b = fakeBackend(t);
  await assert.rejects(b.get('/api/health', {}), (e: Object) => {
    const err = e as ApiError;
    assert.ok(err instanceof ApiError);
    assert.equal(err.message, 'This computer\'s pairing code was changed. Pair again.');
    return true;
  });
});

test('relayFailure keeps an ApiError as-is and wraps an unknown error', () => {
  const same = new ApiError(418, 'teapot');
  assert.equal(relayFailure(same as Object), same);
  const wrapped = relayFailure(new Error('boom') as Object);
  assert.ok(wrapped instanceof ApiError);
  assert.equal(wrapped.message, 'boom');
});

test('RelaySocket: sends before the tunnel socket opens are queued and flushed in order on open', async () => {
  const t = new FakeTunnel();
  const s = new RelaySocket(t as unknown as RelayTunnel, '/ws/threads');
  let opened = 0;
  s.onOpen = () => { opened += 1; };
  await s.send('first');
  await s.send('second');
  await tick();
  assert.equal(opened, 1);
  assert.equal(t.sockets.length, 1);
  assert.deepEqual(t.sockets[0].sent, ['first', 'second']);
  await s.send('third');
  assert.deepEqual(t.sockets[0].sent, ['first', 'second', 'third']);
});

test('RelaySocket: text from the desktop reaches onText; close fires onClosed exactly once', async () => {
  const t = new FakeTunnel();
  const s = new RelaySocket(t as unknown as RelayTunnel, '/ws/threads');
  const got: string[] = [];
  let closed = 0;
  s.onText = (text: string) => { got.push(text); };
  s.onClosed = () => { closed += 1; };
  await tick();
  t.sockets[0].onText('{"type":"ping"}');
  assert.deepEqual(got, ['{"type":"ping"}']);
  t.sockets[0].onClosed();
  assert.equal(closed, 1);
  await s.close();
  assert.equal(closed, 1, 'onClosed must not fire twice');
  assert.equal(t.sockets[0].closed, true);
});

test('AppState: an e2e pairing link is accepted as an encrypted relay computer (no more "not available")', async () => {
  const s = AppState.I;
  s.servers = [];
  s.activeServerId = '';
  const before = s.servers.length;
  const err = await s.addServerFromInput('alma://connect?u=http%3A%2F%2F127.0.0.1%3A23020&k=abc123&e2e=1');
  // Host tests cannot dial a relay: the attempt must end in a visible error
  // naming what failed — never the old "not available on HarmonyOS yet" text.
  assert.equal(s.connState, CONN_ERROR);
  assert.ok(err.length > 0);
  assert.ok(!err.toLowerCase().includes('relay tunnel is not available'), 'relay links are wired now: ' + err);
  assert.equal(s.servers.length, before, 'a failed relay probe adds no saved computer');
});

test('AppState: relay links with a missing code or a malformed query are still refused', async () => {
  const s = AppState.I;
  const bad = await s.addServerFromInput('alma://connect?u=http%3A%2F%2F127.0.0.1%3A23020&e2e=1');
  assert.ok(bad.length > 0);
  const junk = await s.addServerFromInput('alma://connect?u=not-a-url&k=x&e2e=1');
  assert.equal(junk, 'That pairing link is not valid');
});
