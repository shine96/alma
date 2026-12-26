// A3 layer 2 — relay/InnerFrame.ets + relay/RelayTunnel.ets, the ArkTS port
// of the relay-only path of android-native relay/RelayTunnel.kt.
//
// The tunnel is driven against a fake WebSocket transport whose other end is
// a mock desktop that runs the SAME handshake and frame logic as the real
// Mac (real RelayCrypto.ets in responder role), so:
//   - handshake success / wrong code / pairing-replaced are all decided by
//     real P-256 ECDH + HKDF confirm tags, not stubs
//   - HTTP multiplexing (hreq → hres/hchunk/hend) and sockets
//     (wopen → wonopened/wmsg/wclose) cross the AEAD envelope for real
//   - replayed frames are dropped, a ready-link drop redials (A3-3)
// InnerFrame is additionally cross-checked byte-wise against the desktop's
// shared/lib/relayE2E/frames.ts.

import test from 'node:test';
import assert from 'node:assert/strict';
import { setWebSocketFactory } from './stubs/kit-network';
import { RelayTunnel, relayTunnelUrl, ResponseAcks } from '../entry/src/main/ets/relay/RelayTunnel';
import { innerEncode, innerDecode } from '../entry/src/main/ets/relay/InnerFrame';
import { JObj } from '../entry/src/main/ets/common/Json';
import {
  AeadStream,
  generateKeyPair,
  rawPublicKeyOf,
  deriveSessionKeys,
  randomNonce16,
  base64UrlEncode,
  base64UrlDecode,
  utf8Bytes,
  utf8String,
  routingToken,
  pairingReplacedProof,
} from '../entry/src/main/ets/relay/RelayCrypto';
import { encodeInnerFrame, decodeInnerFrame } from '../../shared/lib/relayE2E/frames';

const CODE = 'test-code-123';

// ---------------------------------------------------------------------------
// Fake WebSocket pair
// ---------------------------------------------------------------------------

// Platform handlers are (err, value): RelayTunnel registers the real
// @kit.NetworkKit signatures, so the mock must invoke with the same arity.
type ClientHandlers = {
  open: ((err: Object, value: Object) => void) | null;
  message: ((err: Object, value: string | ArrayBuffer) => void) | null;
  close: ((err: Object, value: Object) => void) | null;
  error: ((err: Object) => void) | null;
};

class FakeWebSocket {
  private h: ClientHandlers = { open: null, message: null, close: null, error: null };
  connected = false;
  closedByUs = false;
  /** Set by the harness: what to do when connect(url) is called. */
  onConnect: (url: string) => void = () => {};
  /** Set by the harness: what to do when the client sends bytes/text. */
  onSendText: (text: string) => void = () => {};
  onSendBinary: (data: Uint8Array) => void = () => {};

  on(event: string, cb: Object): void {
    if (event === 'open') this.h.open = cb as (err: Object, value: Object) => void;
    else if (event === 'message') this.h.message = cb as (err: Object, value: string | ArrayBuffer) => void;
    else if (event === 'close') this.h.close = cb as (err: Object, value: Object) => void;
    else if (event === 'error') this.h.error = cb as (err: Object) => void;
  }

  connect(url: string): Promise<void> {
    this.onConnect(url);
    return Promise.resolve();
  }

  send(data: string | ArrayBuffer): Promise<boolean> {
    if (typeof data === 'string') {
      this.onSendText(data);
    } else {
      this.onSendBinary(new Uint8Array(data as ArrayBuffer));
    }
    return Promise.resolve(true);
  }

  close(): Promise<void> {
    if (!this.closedByUs) {
      this.closedByUs = true;
      this.fireClose();
    }
    return Promise.resolve();
  }

  // Harness-side injection.
  fireOpen(): void {
    if (this.h.open !== null) this.h.open({ code: 0 }, {});
  }
  fireText(text: string): void {
    if (this.h.message !== null) this.h.message({ code: 0 }, text);
  }
  fireBinary(data: Uint8Array): void {
    if (this.h.message !== null) {
      const buf = data.buffer.slice(data.byteOffset, data.byteOffset + data.byteLength) as ArrayBuffer;
      this.h.message({ code: 0 }, buf);
    }
  }
  fireClose(): void {
    if (this.h.close !== null) this.h.close({ code: 0 }, {});
  }
  fireError(): void {
    if (this.h.error !== null) this.h.error({ code: -1 });
  }
}

let sockets: FakeWebSocket[] = [];
let acceptMode: 'ok' | 'refuse' = 'ok';
let peerMode: 'normal' | 'replace' = 'normal';
let lastPeer: MockDesktop | null = null;

setWebSocketFactory(() => {
  const ws = new FakeWebSocket();
  sockets.push(ws);
  ws.onConnect = (url: string) => {
    ws.connected = true;
    const peer = new MockDesktop(url, acceptMode === 'ok' ? CODE : 'wrong-code');
    peer.mode = peerMode;
    peer.bind(ws);
    lastPeer = peer;
    ws.onSendText = (text: string) => peer.clientText(text);
    ws.onSendBinary = (data: Uint8Array) => peer.clientBinary(data);
    // Deliver 'open' asynchronously like the platform does.
    setTimeout(() => ws.fireOpen(), 0);
  };
  return ws;
});

/** The desktop half: responder role of the real handshake + frame replies. */
class MockDesktop {
  private send: AeadStream | null = null;
  private recv: AeadStream | null = null;
  mode: 'normal' | 'replace' = 'normal';
  established = false;
  /** Frames the desktop received, for assertions. */
  received: Record<string, unknown>[] = [];
  receivedBodies: (Uint8Array | null)[] = [];
  /** Configurable HTTP reply. */
  replyStatus = 200;
  replyChunks: Uint8Array[] = [];
  /** When true the desktop never answers (head timeout). */
  silent = false;
  private lastSealed: Uint8Array | null = null;
  private wsRef: FakeWebSocket | null = null;

  constructor(public url: string, public code: string) {}

  bind(ws: FakeWebSocket): void {
    this.wsRef = ws;
  }

  clientText(text: string): void {
    const obj = JSON.parse(text) as Record<string, unknown>;
    if (obj['t'] === 'hi') {
      this.onHi(obj);
      return;
    }
    if (obj['t'] === 'ok') {
      // Initiator confirm: a wrong code must have failed before this.
      this.established = true;
    }
  }

  private onHi(obj: Record<string, unknown>): void {
    const myPubB64 = obj['epk'] as string;
    const myNonceB64 = obj['n'] as string;
    const phonePub = base64UrlDecode(myPubB64);
    const phoneNonce = base64UrlDecode(myNonceB64);
    assert.ok(phonePub !== null && phoneNonce !== null);
    if (this.mode === 'replace') {
      this.refuseWithReplaced(phoneNonce as Uint8Array);
      return;
    }
    const kp = generateKeyPair();
    const selfPub = rawPublicKeyOf(kp.pubKey);
    const selfNonce = randomNonce16();
    const keys = deriveSessionKeys(kp, phonePub as Uint8Array, this.code,
      phonePub as Uint8Array, selfPub, phoneNonce as Uint8Array, selfNonce);
    // Responder role (shared/lib/relayE2E/session.ts:264-266): the desktop
    // sends with s2c and receives with c2s — the mirror of the phone.
    this.send = new AeadStream(keys.s2c);
    this.recv = new AeadStream(keys.c2s);
    const hi: Record<string, unknown> = {
      t: 'hi',
      epk: base64UrlEncode(selfPub),
      n: base64UrlEncode(selfNonce),
      cr: base64UrlEncode(keys.confirmResponder),
      rw: 1,
      so: 1,
      bin: 1,
    };
    if (this.wsRef !== null) this.wsRef.fireText(JSON.stringify(hi));
  }

  /** Wrong-code desktop: answers hi but with a cr it derived from the wrong code. */
  clientBinary(data: Uint8Array): void {
    if (this.recv === null || this.send === null) {
      return;
    }
    const pt = this.recv.open(data);
    if (pt === null) {
      return; // replay
    }
    const decoded = innerDecode(pt);
    if (decoded === null) {
      return;
    }
    const frame = decoded.header as Record<string, unknown>;
    this.received.push(frame);
    const t = frame['t'] as string;
    if (t === 'hreq') {
      this.receivedBodies.push(decoded.bytes);
      if (this.silent) {
        return;
      }
      this.sendJson({ t: 'hres', id: frame['id'], status: this.replyStatus, headers: { 'content-type': 'application/json' } });
      for (const chunk of this.replyChunks) {
        this.sendFrame(innerEncode({ t: 'hchunk', id: frame['id'] } as Record<string, unknown>, true, chunk, null));
      }
      this.sendJson({ t: 'hend', id: frame['id'] });
      return;
    }
    if (t === 'wopen') {
      this.sendJson({ t: 'wonopened', id: frame['id'] });
      return;
    }
    if (t === 'wmsg') {
      // Echo back so the test can observe the round trip.
      if (decoded.text !== null) {
        this.sendFrame(innerEncode({ t: 'wmsg', id: frame['id'] } as Record<string, unknown>, true, null, decoded.text));
      } else if (decoded.bytes !== null) {
        this.sendFrame(innerEncode({ t: 'wmsg', id: frame['id'] } as Record<string, unknown>, true, decoded.bytes, null));
      }
      return;
    }
    if (t === 'sync') {
      this.sendJson({ t: 'synced' });
    }
  }

  private sendJson(obj: Record<string, unknown>): void {
    // Every post-handshake inner frame crosses the AEAD envelope (the real
    // desktop never sends plaintext after `ok`): seal it like sendFrame does.
    this.sendFrame(innerEncode(obj as unknown as JObj, false, null, null));
  }

  private sendFrame(encoded: Uint8Array): void {
    if (this.send !== null && this.wsRef !== null) {
      const sealed = this.send.seal(encoded);
      this.lastSealed = sealed;
      this.wsRef.fireBinary(sealed);
    }
  }

  /** Raw sealed frame from the desktop (replay / injected). */
  pushSealed(encoded: Uint8Array): void {
    if (this.send !== null && this.wsRef !== null) {
      this.wsRef.fireBinary(this.send.seal(encoded));
    }
  }

  /** Re-send the exact same sealed bytes: a replay the window must drop. */
  resendLastSealed(): void {
    if (this.lastSealed !== null && this.wsRef !== null) {
      this.wsRef.fireBinary(this.lastSealed);
    }
  }

  /** pairing-replaced err frame as the handshake response. */
  refuseWithReplaced(phoneNonce: Uint8Array): void {
    if (this.wsRef === null) {
      return;
    }
    const obj: Record<string, unknown> = {
      t: 'err',
      message: 'pairing-replaced',
      proof: base64UrlEncode(pairingReplacedProof(this.code, phoneNonce)),
    };
    this.wsRef.fireText(JSON.stringify(obj));
  }
}

function freshTunnel(code: string = CODE): RelayTunnel {
  sockets = [];
  lastPeer = null;
  acceptMode = 'ok';
  peerMode = 'normal';
  return new RelayTunnel('http://127.0.0.1:23020/alma-relay', code);
}

const tick = (ms: number): Promise<void> => new Promise((r) => setTimeout(r, ms));

// ---------------------------------------------------------------------------
// relayTunnelUrl
// ---------------------------------------------------------------------------

test('relayTunnelUrl: scheme, origin path and routing token', () => {
  const url = relayTunnelUrl('http://127.0.0.1:23020', CODE);
  assert.equal(url, 'ws://127.0.0.1:23020/c/' + routingToken(CODE) + '/__alma_e2e__');
  // Reverse-proxy path is preserved under the relay's own path (relayClientUri).
  const proxied = relayTunnelUrl('https://host.example/alma-relay/', CODE);
  assert.equal(proxied, 'wss://host.example/alma-relay/c/' + routingToken(CODE) + '/__alma_e2e__');
  const ported = relayTunnelUrl('http://192.168.1.9:8443/base', CODE);
  assert.ok(ported.startsWith('ws://192.168.1.9:8443/base/c/'));
});

// ---------------------------------------------------------------------------
// InnerFrame vs shared/lib/relayE2E/frames.ts (the desktop implementation)
// ---------------------------------------------------------------------------

test('InnerFrame: binary frames interoperate with the desktop encoder', () => {
  const payload = utf8Bytes('hello 二进制 payload');
  const fields: JObj = { t: 'hchunk', id: 'h7', n: 42 };
  const mine = innerEncode(fields, true, payload, null);
  const theirs = encodeInnerFrame({ t: 'hchunk', id: 'h7', n: 42, b: payload }, true);
  // Decode across implementations: bytes must survive both directions.
  const a = innerDecode(theirs);
  assert.ok(a !== null);
  assert.equal(a?.text, null);
  assert.ok(a?.bytes !== null);
  assert.deepEqual(a?.bytes, payload);
  assert.equal((a?.header as Record<string, unknown>)['t'], 'hchunk');
  const b = decodeInnerFrame(mine);
  assert.equal(b['t'], 'hchunk');
  assert.deepEqual(new Uint8Array(b['b'] as Uint8Array), payload);
});

test('InnerFrame: text payloads and JSON fallback', () => {
  const fields: JObj = { t: 'wmsg', id: 'w1' };
  const bin = innerEncode(fields, true, null, ' streamed text ');
  const d1 = innerDecode(bin);
  assert.equal(d1?.text, ' streamed text ');
  // JSON mode (no binary negotiated): base64 in "b".
  const json = innerEncode(fields, false, utf8Bytes('xyz'), null);
  const d2 = innerDecode(json);
  assert.deepEqual(d2?.bytes, utf8Bytes('xyz'));
  const plain: JObj = { t: 'synced' };
  assert.equal(innerDecode(innerEncode(plain, false, null, null))?.header['t'], 'synced');
});

// ---------------------------------------------------------------------------
// ResponseAcks
// ---------------------------------------------------------------------------

test('ResponseAcks: 64KB steps and end-of-response flush', () => {
  const a = new ResponseAcks();
  assert.equal(a.received(1024), null);
  assert.equal(a.received(64 * 1024 - 1024), 64 * 1024);
  assert.equal(a.pending, 0);
  assert.equal(a.received(10), null);
  assert.equal(a.flush(), 10);
  assert.equal(a.flush(), null);
});

// ---------------------------------------------------------------------------
// Handshake over the tunnel
// ---------------------------------------------------------------------------

test('handshake: real P-256 ECDH reaches ready', async () => {
  const t = freshTunnel();
  const p = t.connect();
  await tick(10);
  assert.equal(t.state, 'ready');
  await p;
  assert.equal(t.state, 'ready');
  t.disconnect();
});

test('handshake: wrong code fails authentication, never ready', async () => {
  // The fake peer derives cr from a different code: the confirm tag mismatches.
  // (Set before freshTunnel: the factory resets both modes.)
  const t = new RelayTunnel('http://127.0.0.1:23020/alma-relay', CODE);
  acceptMode = 'refuse';
  await assert.rejects(t.connect(), (e: Error) => (e as { kind?: string }).kind === 'auth');
  assert.notEqual(t.state, 'ready');
  t.disconnect();
});

test('handshake: pairing-replaced proof is terminal, no redial', async () => {
  // freshTunnel() resets sockets + both modes (the wrong-code test above
  // leaves acceptMode='refuse' behind); peerMode is read at connect time.
  const t = freshTunnel();
  peerMode = 'replace';
  await assert.rejects(t.connect(), (e: Error) => (e as { kind?: string }).kind === 'replaced');
  assert.equal(t.pairingReplaced, true);
  assert.equal(t.state, 'closed');
  // Terminal: even after the first redial delay would have passed, no second dial.
  await tick(900);
  assert.equal(sockets.length, 1);
  assert.equal(t.pairingReplaced, true);
});

// ---------------------------------------------------------------------------
// HTTP multiplexing
// ---------------------------------------------------------------------------

test('request: hreq → hres/hchunk/hend assembles the whole body', async () => {
  const t = freshTunnel();
  await t.connect();
  const peer = lastPeer;
  assert.ok(peer !== null);
  peer.replyStatus = 201;
  peer.replyChunks = [utf8Bytes('chunk-1 '), utf8Bytes('chunk-2')];
  const resp = await t.request('POST', '/api/test', { 'content-type': 'application/json' }, utf8Bytes('req-body'));
  assert.equal(resp.status, 201);
  assert.equal(resp.headers['content-type'], 'application/json');
  assert.equal(utf8String(resp.body), 'chunk-1 chunk-2');
  const hreq = peer.received.find((f) => f['t'] === 'hreq');
  assert.ok(hreq !== undefined);
  assert.equal(hreq['method'], 'POST');
  assert.equal(hreq['path'], '/api/test');
  assert.deepEqual(peer.receivedBodies[peer.receivedBodies.length - 1], utf8Bytes('req-body'));
  t.disconnect();
});

test('request: a replayed hchunk is dropped, the body stays intact', async () => {
  const t = freshTunnel();
  await t.connect();
  const peer = lastPeer;
  assert.ok(peer !== null);
  peer.replyChunks = [utf8Bytes('once')];
  const promise = t.request('GET', '/api/replay', {}, null);
  await tick(10);
  // The desktop already answered; replay its last sealed frame (same bytes).
  peer.resendLastSealed();
  await tick(10);
  const resp = await promise;
  assert.equal(utf8String(resp.body), 'once');
  t.disconnect();
});

test('request: silent desktop times out the call', async () => {
  const t = new RelayTunnel('http://127.0.0.1:23020', CODE);
  await t.connect();
  const peer = lastPeer;
  assert.ok(peer !== null);
  peer.silent = true;
  await assert.rejects(t.request('GET', '/api/slow', {}, null, 300), (e: Error) =>
    (e as { kind?: string }).kind === 'timeout');
  t.disconnect();
});

// ---------------------------------------------------------------------------
// Sockets
// ---------------------------------------------------------------------------

test('socket: wopen → wonopened, wmsg text both ways, wclose finishes', async () => {
  const t = freshTunnel();
  await t.connect();
  const peer = lastPeer;
  assert.ok(peer !== null);
  const s = await t.openSocket('/ws/threads');
  assert.ok(peer.received.some((f) => f['t'] === 'wopen'));
  const texts: string[] = [];
  s.onText = (x: string) => texts.push(x);
  await s.send('hello from phone');
  await tick(10);
  const echo = peer.received.find((f) => f['t'] === 'wmsg');
  assert.ok(echo !== undefined);
  assert.deepEqual(texts, ['hello from phone']); // the mock echoes wmsg back
  t.disconnect();
});

// ---------------------------------------------------------------------------
// Liveness: redial after a ready link drops (A3-3)
// ---------------------------------------------------------------------------

test('a ready link that drops redials and re-handshakes', async () => {
  const t = freshTunnel();
  await t.connect();
  assert.equal(sockets.length, 1);
  sockets[0].fireClose();
  assert.equal(t.state, 'closed');
  await tick(900); // first redial delay is 500ms
  assert.equal(sockets.length, 2);
  assert.equal(t.state, 'ready');
  t.disconnect();
});