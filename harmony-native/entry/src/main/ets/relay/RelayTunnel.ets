// E2E relay tunnel — the client half of the alma-relay end-to-end channel.
// Port of the relay-only path of android-native relay/RelayTunnel.kt (the
// LAN / tailnet / WebRTC direct roads are out of scope for this port):
//
//   dial  ws(s)://<relay><origin path>/c/<routingToken(code)>/__alma_e2e__
//   hi    {t:hi, epk, n, rw:1, so:1, bin:1}  (offers: response window,
//         strict order, binary inner frames; compressed frames are NOT offered)
//   hi'   desktop answers {t:hi, epk, n, cr} → verify cr (confirm-responder
//         tag) then send {t:ok, ci}; a wrong code fails here (A3-1)
//   frames  AEAD-sealed inner frames: hreq/hres/hchunk/hack/hend/herr for
//         HTTP multiplexing, wopen/wonopened/werr/wmsg/wclose for sockets,
//         sync/synced under strict order
//   liveness  close/error events + per-request head timeout; the WS-level
//         ping of the Android tunnel is not available on ArkTS webSocket,
//         so a half-open link is caught by the request timeout instead.
//
// After a ready link drops, the tunnel redials by itself (A3-3 reconnect);
// a `pairing-replaced` proof from the desktop is terminal (no redial).

import { webSocket } from '@kit.NetworkKit';
import { BusinessError } from '@kit.BasicServicesKit';
import { JObj, objAt, strAt, numAt } from '../common/Json';
import { BackendSocket } from '../service/Backend';
import { innerEncode, innerDecode, InnerDecoded } from './InnerFrame';
import {
  AeadStream,
  EphemeralKeyPair,
  SessionKeys,
  generateKeyPair,
  rawPublicKeyOf,
  randomNonce16,
  deriveSessionKeys,
  base64UrlEncode,
  base64UrlDecode,
  timingSafeEqual,
  routingToken,
  isPairingReplaced,
  utf8String,
  utf8Bytes,
  relayError,
} from './RelayCrypto';

export type TunnelStateKind = 'idle' | 'connecting' | 'ready' | 'closed';

export interface TunnelResponse {
  status: number;
  headers: Record<string, string>;
  body: Uint8Array;
}

export class RelayErrorTunnel extends Error {
  /** 'closed' | 'timeout' | 'replaced' | 'auth' | 'upstream' */
  kind: string;

  constructor(kind: string, message: string) {
    super(message);
    this.name = 'RelayErrorTunnel';
    this.kind = kind;
  }
}

const HANDSHAKE_TIMEOUT = 20000;
const HEAD_TIMEOUT = 45000;

const ACK_STEP = 64 * 1024;
/** Redial delays after a ready link dropped, then the steady cap (ms). */
const REDIAL_DELAYS: number[] = [500, 700, 1000, 1000, 2000, 3000];
const REDIAL_CAP = 3000;

/** `ws:` URL of the E2E endpoint for [code] under the relay origin's own path. */
export function relayTunnelUrl(origin: string, code: string): string {
  let base = origin.trim().replace(/\/+$/, '');
  if (base.startsWith('https://')) {
    base = 'wss://' + base.substring('https://'.length);
  } else if (base.startsWith('http://')) {
    base = 'ws://' + base.substring('http://'.length);
  }
  const m = base.match(/^wss?:\/\/[^/]+/);
  const authority = m !== null ? m[0] : base;
  const path = base.substring(authority.length);
  return authority + path + '/c/' + routingToken(code) + '/__alma_e2e__';
}

/** Response body bytes taken in but not yet acknowledged to the desktop (`rw: 1`). */
export class ResponseAcks {
  pending = 0;

  /** `n` more body bytes arrived: the count to acknowledge now, if any. */
  received(n: number): number | null {
    this.pending += n;
    if (this.pending >= ACK_STEP) {
      return this.flush();
    }
    return null;
  }

  /** A response ended: whatever is left. */
  flush(): number | null {
    if (this.pending <= 0) {
      return null;
    }
    const n = this.pending;
    this.pending = 0;
    return n;
  }
}

interface HttpCall {
  resolve: (r: TunnelResponse) => void;
  reject: (e: RelayErrorTunnel) => void;
  settled: boolean;
  status: number;
  headers: Record<string, string>;
  chunks: Uint8Array[];
  timer: number;
}

interface OpenWaiter {
  resolve: () => void;
  reject: (e: RelayErrorTunnel) => void;
  timer: number;
}

interface ConnectWaiter {
  resolve: () => void;
  reject: (e: RelayErrorTunnel) => void;
}

/** A WebSocket carried inside the tunnel (wmsg / wclose frames). */
export class TunnelSocket implements BackendSocket {
  onOpen: () => void = () => {};
  onText: (text: string) => void = () => {};
  onClosed: () => void = () => {};
  /** Extra sink for binary payloads (screen JPEG frames etc.); null by default. */
  onBytes: ((data: Uint8Array) => void) | null = null;

  readonly id: string;
  private tunnel: RelayTunnel;
  private finished = false;

  constructor(id: string, tunnel: RelayTunnel) {
    this.id = id;
    this.tunnel = tunnel;
  }

  async send(text: string): Promise<void> {
    await this.tunnel.sendWsText(this.id, text);
  }

  async sendBinary(data: Uint8Array): Promise<void> {
    await this.tunnel.sendWsBinary(this.id, data);
  }

  async close(): Promise<void> {
    if (this.finished) {
      return;
    }
    this.finished = true;
    const f: JObj = { 't': 'wclose', 'id': this.id, 'code': 1000, 'reason': '' };
    await this.tunnel.sendFrameJson(f);
    this.tunnel.forgetSocket(this.id);
    this.onClosed();
  }

  deliverText(text: string): void {
    if (!this.finished) {
      this.onText(text);
    }
  }

  deliverBytes(data: Uint8Array): void {
    if (this.finished) {
      return;
    }
    if (this.onBytes !== null) {
      this.onBytes(data);
    } else {
      this.onText(utf8String(data));
    }
  }

  finish(): void {
    if (this.finished) {
      return;
    }
    this.finished = true;
    this.onClosed();
  }
}

export class RelayTunnel {
  state: TunnelStateKind = 'idle';
  reason = '';
  stateChanged: (kind: TunnelStateKind, reason: string) => void = () => {};
  /** The desktop proved this code was replaced: every dial from now on is pointless. */
  pairingReplaced = false;

  private origin: string;
  private code: string;
  private ws: webSocket.WebSocket | null = null;
  private sendStream: AeadStream | null = null;
  private recvStream: AeadStream | null = null;
  private responseWindow = false;
  private strictOrder = false;
  private binaryFrames = false;
  private counter = 0;
  private shutDown = false;
  private redials = 0;
  private redialTimer = -1;
  private handshakeTimer = -1;
  private connectWaiter: ConnectWaiter | null = null;
  private pendingKey: EphemeralKeyPair | null = null;
  private pendingNonce: Uint8Array | null = null;
  private pendingPub: Uint8Array | null = null;
  private handshakeDone = false;
  private httpCalls: Map<string, HttpCall> = new Map();
  private sockets: Map<string, TunnelSocket> = new Map();
  private pendingOpens: Map<string, OpenWaiter> = new Map();
  private responseAcks = new ResponseAcks();

  constructor(origin: string, code: string) {
    this.origin = origin;
    this.code = code;
  }

  url(): string {
    return relayTunnelUrl(this.origin, this.code);
  }

  private setState(kind: TunnelStateKind, reason: string): void {
    this.state = kind;
    this.reason = reason;
    this.stateChanged(kind, reason);
  }

  /** Dial and handshake; resolves when the tunnel is Ready. */
  async connect(): Promise<void> {
    if (this.shutDown) {
      throw new RelayErrorTunnel('closed', 'Tunnel is closed for good');
    }
    if (this.state === 'ready') {
      return;
    }
    if (this.state === 'connecting' && this.connectWaiter !== null) {
      return new Promise<void>((resolve, reject) => {
        const prev = this.connectWaiter as ConnectWaiter;
        const wrappedResolve = (): void => {
          prev.resolve();
          resolve();
        };
        const wrappedReject = (e: RelayErrorTunnel): void => {
          prev.reject(e);
          reject(e);
        };
        this.connectWaiter = { resolve: wrappedResolve, reject: wrappedReject };
      });
    }
    this.setState('connecting', '');
    return new Promise<void>((resolve, reject) => {
      this.connectWaiter = { resolve, reject };
      this.beginDial();
    });
  }

  /** Permanent close: work holding this tunnel must not dial again (computer switch). */
  disconnect(): void {
    this.shutDown = true;
    this.clearTimers();
    this.teardown('Disconnected');
    this.setState('closed', 'Disconnected');
  }

  /** Tap to retry: start a fresh dial now (from Connecting or Closed). */
  retryNow(): void {
    if (this.shutDown) {
      return;
    }
    if (this.redialTimer >= 0) {
      clearTimeout(this.redialTimer);
      this.redialTimer = -1;
    }
    if (this.state === 'ready') {
      return;
    }
    if (this.state === 'connecting') {
      this.ws = null;
      this.teardown('Manual retry');
    }
    this.beginDial();
  }

  private beginDial(): void {
    if (this.state !== 'connecting') {
      // Redial / manual-retry paths reach here without connect(): the open
      // handler gates on state === 'connecting', so enter it here once.
      this.setState('connecting', '');
    }
    this.handshakeDone = false;
    this.pendingKey = generateKeyPair();
    this.pendingNonce = randomNonce16();
    this.pendingPub = rawPublicKeyOf(this.pendingKey.pubKey);
    const ws = webSocket.createWebSocket();
    this.ws = ws;
    ws.on('open', (_err: BusinessError, _value: Object) => {
      if (this.ws !== ws || this.state !== 'connecting') {
        return;
      }
      const hi: JObj = {
        't': 'hi',
        'epk': base64UrlEncode(this.pendingPub as Uint8Array),
        'n': base64UrlEncode(this.pendingNonce as Uint8Array),
        'rw': 1,
        'so': 1,
        'bin': 1,
      };
      ws.send(JSON.stringify(hi)).catch((_e: Object) => {
        this.onLinkDown('Handshake send failed');
      });
      this.handshakeTimer = setTimeout(() => {
        if (this.state === 'connecting') {
          this.closeSocket();
          this.rejectConnecting(new RelayErrorTunnel('timeout', 'Encrypted relay connection timed out'));
          this.scheduleRedial();
        }
      }, HANDSHAKE_TIMEOUT);
    });
    ws.on('message', (_err: BusinessError, value: string | ArrayBuffer) => {
      if (this.ws !== ws) {
        return;
      }
      this.onMessage(value);
    });
    ws.on('close', (_err: BusinessError, _value: webSocket.CloseResult) => {
      if (this.ws === ws) {
        this.onLinkDown('Relay tunnel closed');
      }
    });
    ws.on('error', (_err: BusinessError) => {
      if (this.ws === ws) {
        this.onLinkDown('Relay tunnel error');
      }
    });
    ws.connect(this.url()).catch((_e: Object) => {
      if (this.ws === ws) {
        this.onLinkDown('Relay unreachable');
      }
    });
  }

  private closeSocket(): void {
    const ws = this.ws;
    this.ws = null;
    this.sendStream = null;
    this.recvStream = null;
    if (ws !== null) {
      try {
        ws.close().catch((_e: Object) => {});
      } catch (e) {
        // already closed
      }
    }
  }

  /** Close the socket and fail all in-flight work; caller owns state + timers. */
  private teardown(reason: string): void {
    this.closeSocket();
    this.failAllCalls(new RelayErrorTunnel('closed', reason));
    this.sockets.forEach((socket: TunnelSocket) => {
      socket.finish();
    });
    this.sockets.clear();
    this.pendingOpens.forEach((waiter: OpenWaiter) => {
      clearTimeout(waiter.timer);
      waiter.reject(new RelayErrorTunnel('closed', reason));
    });
    this.pendingOpens.clear();
    this.responseWindow = false;
    this.strictOrder = false;
    this.binaryFrames = false;
    this.handshakeDone = false;
  }

  private onMessage(value: string | ArrayBuffer): void {
    if (!this.handshakeDone) {
      if (typeof value !== 'string') {
        return;
      }
      this.onHandshakeText(value);
      return;
    }
    if (typeof value === 'string') {
      return;
    }
    const recv = this.recvStream;
    if (recv === null) {
      return;
    }
    let plaintext: Uint8Array | null;
    try {
      const frame = new Uint8Array(value as ArrayBuffer);
      plaintext = this.strictOrder ? recv.openInOrder(frame) : recv.open(frame);
    } catch (e) {
      this.onLinkDown('E2E frame failed authentication');
      return;
    }
    if (plaintext === null) {
      return; // replay or out-of-order window: dropped, never fatal
    }
    let decoded: InnerDecoded | null;
    try {
      decoded = innerDecode(plaintext);
    } catch (e) {
      this.onLinkDown('E2E frame decode failed');
      return;
    }
    if (decoded !== null) {
      this.dispatch(decoded);
    }
  }

  private onHandshakeText(text: string): void {
    let obj: JObj | null;
    try {
      obj = JSON.parse(text) as JObj;
    } catch (e) {
      return;
    }
    const t = strAt(obj, 't');
    if (t === 'hi') {
      this.completeHandshake(obj);
    } else if (t === 'err') {
      this.failHandshake(obj);
    }
  }

  private completeHandshake(obj: JObj): void {
    const ws = this.ws;
    const kp = this.pendingKey;
    const myNonce = this.pendingNonce;
    const myPub = this.pendingPub;
    if (ws === null || kp === null || myNonce === null || myPub === null) {
      return;
    }
    const epkB64 = strAt(obj, 'epk');
    const nB64 = strAt(obj, 'n');
    const crB64 = strAt(obj, 'cr');
    if (epkB64 === null || nB64 === null || crB64 === null) {
      this.failDial(new RelayErrorTunnel('auth', 'Malformed handshake'));
      return;
    }
    const epk = base64UrlDecode(epkB64);
    const n = base64UrlDecode(nB64);
    const cr = base64UrlDecode(crB64);
    if (epk === null || n === null || cr === null) {
      this.failDial(new RelayErrorTunnel('auth', 'Malformed handshake'));
      return;
    }
    let keys: SessionKeys;
    try {
      keys = deriveSessionKeys(kp, epk, this.code, myPub, epk, myNonce, n);
    } catch (e) {
      this.failDial(new RelayErrorTunnel('auth', 'Handshake failed: ' + (e as Error).message));
      return;
    }
    if (!timingSafeEqual(cr, keys.confirmResponder)) {
      const err: JObj = { 't': 'err', 'message': 'auth-failed' };
      ws.send(JSON.stringify(err)).catch((_e: Object) => {});
      this.failDial(new RelayErrorTunnel('auth', 'Handshake authentication failed (wrong code or man-in-the-middle)'));
      return;
    }
    this.sendStream = new AeadStream(keys.c2s);
    this.recvStream = new AeadStream(keys.s2c);
    this.responseWindow = numAt(obj, 'rw') === 1;
    this.strictOrder = numAt(obj, 'so') === 1;
    this.binaryFrames = numAt(obj, 'bin') === 1;
    this.responseAcks = new ResponseAcks();
    this.counter = 0;
    this.handshakeDone = true;
    this.handshakeTimer = -1;
    const okFrame: JObj = { 't': 'ok', 'ci': base64UrlEncode(keys.confirmInitiator) };
    ws.send(JSON.stringify(okFrame)).catch((_e: Object) => {});
    this.setState('ready', '');
    const waiter = this.connectWaiter;
    this.connectWaiter = null;
    this.pendingKey = null;
    this.pendingNonce = null;
    this.pendingPub = null;
    if (waiter !== null) {
      waiter.resolve();
    }
  }

  private failHandshake(obj: JObj): void {
    const message = strAt(obj, 'message') ?? 'unknown';
    const proof = strAt(obj, 'proof') ?? '';
    if (this.pendingNonce !== null && isPairingReplaced(message, proof, this.code, this.pendingNonce)) {
      this.pairingReplaced = true;
      this.shutDown = true;
      this.clearTimers();
      this.closeSocket();
      this.rejectConnecting(new RelayErrorTunnel('replaced', message));
      this.setState('closed', message);
      return;
    }
    this.failDial(new RelayErrorTunnel('auth', 'Peer rejected handshake: ' + message));
  }

  private failDial(e: RelayErrorTunnel): void {
    this.closeSocket();
    this.rejectConnecting(e);
    this.scheduleRedial();
  }

  private rejectConnecting(e: RelayErrorTunnel): void {
    const waiter = this.connectWaiter;
    this.connectWaiter = null;
    if (this.state !== 'ready') {
      this.setState('closed', e.message);
    }
    if (waiter !== null) {
      waiter.reject(e);
    }
  }

  private onLinkDown(reason: string): void {
    if (this.ws === null) {
      return;
    }
    this.closeSocket();
    const wasReady = this.state === 'ready';
    const connecting = this.state === 'connecting';
    this.failAllCalls(new RelayErrorTunnel('closed', reason));
    this.sockets.forEach((socket: TunnelSocket) => {
      socket.finish();
    });
    this.sockets.clear();
    this.pendingOpens.forEach((waiter: OpenWaiter) => {
      clearTimeout(waiter.timer);
      waiter.reject(new RelayErrorTunnel('closed', 'Socket closed'));
    });
    this.pendingOpens.clear();
    this.responseWindow = false;
    this.strictOrder = false;
    this.binaryFrames = false;
    if (connecting) {
      this.rejectConnecting(new RelayErrorTunnel('closed', reason));
    } else {
      this.setState('closed', reason);
    }
    if (wasReady || connecting) {
      this.scheduleRedial();
    }
  }

  private scheduleRedial(): void {
    if (this.shutDown || this.pairingReplaced || this.redialTimer >= 0) {
      return;
    }
    const delay = this.redials < REDIAL_DELAYS.length ? REDIAL_DELAYS[this.redials] : REDIAL_CAP;
    this.redials += 1;
    this.redialTimer = setTimeout(() => {
      this.redialTimer = -1;
      if (!this.shutDown && (this.state === 'closed' || this.state === 'idle')) {
        this.beginDial();
      }
    }, delay);
  }

  private clearTimers(): void {
    if (this.handshakeTimer >= 0) {
      clearTimeout(this.handshakeTimer);
      this.handshakeTimer = -1;
    }
    if (this.redialTimer >= 0) {
      clearTimeout(this.redialTimer);
      this.redialTimer = -1;
    }
  }

  private failAllCalls(e: RelayErrorTunnel): void {
    this.httpCalls.forEach((call: HttpCall) => {
      if (!call.settled) {
        call.settled = true;
        clearTimeout(call.timer);
        call.reject(e);
      }
    });
    this.httpCalls.clear();
  }

  // ---------------------------------------------------------------------
  // Outbound frames
  // ---------------------------------------------------------------------

  private sendSealed(plaintext: Uint8Array): boolean {
    const ws = this.ws;
    const stream = this.sendStream;
    if (this.state !== 'ready' || ws === null || stream === null) {
      return false;
    }
    const sealed = stream.seal(plaintext);
    const buf = sealed.buffer.slice(sealed.byteOffset, sealed.byteOffset + sealed.byteLength) as ArrayBuffer;
    ws.send(buf).catch((_e: Object) => {});
    return true;
  }

  /** A plaintext JSON control frame ({t:…} only, no id). */
  async sendFrameJson(fields: JObj): Promise<void> {
    if (!this.sendSealed(utf8Bytes(JSON.stringify(fields)))) {
      throw relayError('closed', 'Not connected');
    }
  }

  private async sendInner(fields: JObj, bytes: Uint8Array | null = null, textPayload: string | null = null): Promise<void> {
    if (!this.sendSealed(innerEncode(fields, this.binaryFrames, bytes, textPayload))) {
      throw relayError('closed', 'Not connected');
    }
  }

  async sendWsText(id: string, text: string): Promise<void> {
    const fields: JObj = { 't': 'wmsg', 'id': id };
    await this.sendInner(fields, null, text);
  }

  async sendWsBinary(id: string, data: Uint8Array): Promise<void> {
    const fields: JObj = { 't': 'wmsg', 'id': id };
    await this.sendInner(fields, data, null);
  }

  // ---------------------------------------------------------------------
  // HTTP multiplexing
  // ---------------------------------------------------------------------

  /** Send an HTTP request through the tunnel; the body arrives whole at `hend`. */
  async request(method: string, path: string, headers: Record<string, string> = {},
    body: Uint8Array | null = null, timeoutMs: number = 60000): Promise<TunnelResponse> {
    await this.connect();
    this.counter += 1;
    const id = 'h' + this.counter;
    const m = method.toUpperCase();
    const rawBody = body !== null && m !== 'GET' && m !== 'HEAD' ? body : null;
    const fields: JObj = { 't': 'hreq', 'id': id, 'method': m, 'path': path, 'headers': headers as Object };
    const encoded = innerEncode(fields, this.binaryFrames, rawBody, null);
    let call: HttpCall | null = null;
    const promise = new Promise<TunnelResponse>((resolve, reject) => {
      call = {
        resolve: resolve,
        reject: reject,
        settled: false,
        status: 200,
        headers: {},
        chunks: [],
        timer: setTimeout(() => {
          const c = this.httpCalls.get(id);
          if (c !== undefined && !c.settled) {
            c.settled = true;
            this.httpCalls.delete(id);
            c.reject(new RelayErrorTunnel('timeout', 'The computer did not respond in time'));
          }
        }, timeoutMs),
      };
      this.httpCalls.set(id, call);
    });
    if (!this.sendSealed(encoded)) {
      const c = this.httpCalls.get(id);
      if (c !== undefined) {
        c.settled = true;
        this.httpCalls.delete(id);
        clearTimeout(c.timer);
      }
      throw new RelayErrorTunnel('closed', 'Not connected');
    }
    return promise;
  }

  /** A POST/PUT with a raw binary body; the reply is read as UTF-8 text. */
  async requestBinary(method: string, path: string, headers: Record<string, string>, body: Uint8Array,
    timeoutMs: number = 120000): Promise<TunnelResponse> {
    return this.request(method, path, headers, body, timeoutMs);
  }

  private acknowledge(n: number | null): void {
    if (n === null) {
      return;
    }
    const ack: JObj = { 't': 'hrack', 'n': n };
    this.sendSealed(utf8Bytes(JSON.stringify(ack)));
  }

  // ---------------------------------------------------------------------
  // Sockets
  // ---------------------------------------------------------------------

  async openSocket(path: string): Promise<TunnelSocket> {
    await this.connect();
    this.counter += 1;
    const id = 'w' + this.counter;
    const socket = new TunnelSocket(id, this);
    this.sockets.set(id, socket);
    const fields: JObj = { 't': 'wopen', 'id': id, 'path': path };
    let waiter: OpenWaiter | null = null;
    const opened = new Promise<void>((resolve, reject) => {
      waiter = {
        resolve: resolve,
        reject: reject,
        timer: setTimeout(() => {
          if (this.pendingOpens.has(id)) {
            this.pendingOpens.delete(id);
            socket.finish();
            reject(new RelayErrorTunnel('timeout', 'Socket open timed out'));
          }
        }, HEAD_TIMEOUT),
      };
      this.pendingOpens.set(id, waiter);
    });
    if (!this.sendSealed(utf8Bytes(JSON.stringify(fields)))) {
      this.sockets.delete(id);
      const w = this.pendingOpens.get(id);
      if (w !== undefined) {
        clearTimeout(w.timer);
        this.pendingOpens.delete(id);
      }
      throw new RelayErrorTunnel('closed', 'Not connected');
    }
    await opened;
    socket.onOpen();
    return socket;
  }

  forgetSocket(id: string): void {
    this.sockets.delete(id);
  }

  // ---------------------------------------------------------------------
  // Dispatch
  // ---------------------------------------------------------------------

  private dispatch(decoded: InnerDecoded): void {
    const frame = decoded.header;
    const t = strAt(frame, 't');
    if (t === null) {
      return;
    }
    if (t === 'sync') {
      const synced: JObj = { 't': 'synced' };
      this.sendSealed(utf8Bytes(JSON.stringify(synced)));
      return;
    }
    const id = strAt(frame, 'id');
    if (id === null) {
      return;
    }
    if (t === 'hres') {
      const call = this.httpCalls.get(id);
      if (call === undefined || call.settled) {
        return;
      }
      const st = numAt(frame, 'status');
      call.status = st !== null ? st : 200;
      const h = objAt(frame, 'headers');
      if (h !== null) {
        const headers: Record<string, string> = {};
        const keys = Object.keys(h);
        for (let i = 0; i < keys.length; i++) {
          const v = h[keys[i]];
          if (typeof v === 'string') {
            headers[keys[i].toLowerCase()] = v as string;
          }
        }
        call.headers = headers;
      }
      return;
    }
    if (t === 'hchunk') {
      const call = this.httpCalls.get(id);
      if (call === undefined || call.settled) {
        return;
      }
      const bytes = decoded.bytes !== null ? decoded.bytes : b64At(frame, 'b');
      if (bytes === null) {
        return;
      }
      if (this.responseWindow) {
        this.acknowledge(this.responseAcks.received(bytes.length));
      }
      call.chunks.push(bytes);
      return;
    }
    if (t === 'hend') {
      if (this.responseWindow) {
        this.acknowledge(this.responseAcks.flush());
      }
      const call = this.httpCalls.get(id);
      if (call === undefined || call.settled) {
        return;
      }
      call.settled = true;
      clearTimeout(call.timer);
      this.httpCalls.delete(id);
      let total = 0;
      for (let i = 0; i < call.chunks.length; i++) {
        total += call.chunks[i].length;
      }
      const body = new Uint8Array(total);
      let off = 0;
      for (let i = 0; i < call.chunks.length; i++) {
        body.set(call.chunks[i], off);
        off += call.chunks[i].length;
      }
      call.resolve({ status: call.status, headers: call.headers, body: body });
      return;
    }
    if (t === 'herr') {
      if (this.responseWindow) {
        this.acknowledge(this.responseAcks.flush());
      }
      const call = this.httpCalls.get(id);
      if (call === undefined || call.settled) {
        return;
      }
      call.settled = true;
      clearTimeout(call.timer);
      this.httpCalls.delete(id);
      call.reject(new RelayErrorTunnel('upstream', strAt(frame, 'message') ?? 'Upstream error'));
      return;
    }
    if (t === 'wonopened') {
      const waiter = this.pendingOpens.get(id);
      if (waiter === undefined) {
        return;
      }
      this.pendingOpens.delete(id);
      clearTimeout(waiter.timer);
      waiter.resolve();
      return;
    }
    if (t === 'werr') {
      const waiter = this.pendingOpens.get(id);
      if (waiter !== undefined) {
        this.pendingOpens.delete(id);
        clearTimeout(waiter.timer);
        waiter.reject(new RelayErrorTunnel('upstream', strAt(frame, 'message') ?? 'Desktop could not open the socket'));
      }
      const socket = this.sockets.get(id);
      if (socket !== undefined) {
        socket.finish();
        this.sockets.delete(id);
      }
      return;
    }
    if (t === 'wmsg') {
      const socket = this.sockets.get(id);
      if (socket === undefined) {
        return;
      }
      if (decoded.text !== null) {
        socket.deliverText(decoded.text);
      } else if (decoded.bytes !== null) {
        socket.deliverBytes(decoded.bytes);
      } else {
        const b = strAt(frame, 'b');
        if (b !== null) {
          const bytes = base64UrlDecode(b);
          if (bytes !== null) {
            socket.deliverBytes(bytes);
          }
        }
      }
      return;
    }
    if (t === 'wclose') {
      const waiter = this.pendingOpens.get(id);
      if (waiter !== undefined) {
        this.pendingOpens.delete(id);
        clearTimeout(waiter.timer);
        waiter.reject(new RelayErrorTunnel('closed', 'Socket closed'));
      }
      const socket = this.sockets.get(id);
      if (socket !== undefined) {
        socket.finish();
        this.sockets.delete(id);
      }
    }
  }
}

function b64At(obj: JObj, key: string): Uint8Array | null {
  const s = strAt(obj, key);
  return s !== null ? base64UrlDecode(s) : null;
}