// Direct backend: the phone talks to one Alma computer over plain HTTP + WS
// (LAN / dev / any address the device can reach). Port of the Direct half of
// android-native networking/Backend.kt. The E2E relay tunnel of the Android
// app is not ported yet (see README "Parity"); a relay pairing link is
// detected and reported instead of being silently treated as direct.

import { http, webSocket } from '@kit.NetworkKit';
import { BusinessError } from '@kit.BasicServicesKit';
import { JObj, asObj, strAt } from '../common/Json';

export interface HttpResponse {
  status: number;
  headers: Record<string, string>;
  body: string;
}

export class ApiError extends Error {
  status: number;

  constructor(status: number, message: string) {
    super(message);
    this.name = 'ApiError';
    this.status = status;
  }
}

export interface SocketMessage {
  text: string;
}

export interface BackendSocket {
  onOpen: () => void;
  onText: (text: string) => void;
  onClosed: () => void;
  send(text: string): Promise<void>;
  close(): Promise<void>;
}

/**
 * What AlmaApi / ThreadSocket / AppState consume from a backend (A3): the
 * direct LAN transport (DirectBackend) and the E2E relay tunnel
 * (relay/RelayBackend.ets) both implement it, so the app layer is agnostic
 * of how the bytes travel — android networking/Backend.kt split.
 */
export interface AlmaBackend {
  base: string;
  host: string;
  request(method: string, path: string, headers: Record<string, string>, body: string | null,
    timeoutMs: number): Promise<HttpResponse>;
  get(path: string, headers: Record<string, string>): Promise<HttpResponse>;
  delete(path: string): Promise<HttpResponse>;
  postJson(path: string, json: JObj): Promise<HttpResponse>;
  putJson(path: string, json: JObj): Promise<HttpResponse>;
  requestBinary(method: string, path: string, headers: Record<string, string>, body: ArrayBuffer,
    timeoutMs: number): Promise<HttpResponse>;
  socket(path: string): BackendSocket;
}

export function headersOf(resp: http.HttpResponse): Record<string, string> {
  const out: Record<string, string> = {};
  const raw = asObj(resp.header as Object);
  if (raw === null) {
    return out;
  }
  const keys = Object.keys(raw);
  for (let i = 0; i < keys.length; i++) {
    const v = raw[keys[i]];
    const k = keys[i].toLowerCase();
    if (typeof v === 'string') {
      out[k] = v as string;
    } else if (Array.isArray(v)) {
      out[k] = (v as Object[]).join(', ');
    }
  }
  return out;
}

export class DirectBackend implements AlmaBackend {
  base: string;
  host: string;
  readonly isEncrypted: boolean;

  constructor(base: string) {
    const b = base.replace(/\/+$/, '');
    this.base = b;
    this.isEncrypted = b.startsWith('https');
    const m = b.match(/^[a-zA-Z][a-zA-Z0-9+.-]*:\/\/([^/:]+)/);
    this.host = m !== null && m.length > 1 ? m[1] : b;
  }

  displayName(): string {
    return this.host;
  }

  private async doRequest(method: http.RequestMethod, path: string, headers: Record<string, string>,
    body: string | ArrayBuffer | null, timeoutMs: number, expect: http.HttpDataType): Promise<HttpResponse> {
    const req = http.createHttp();
    const opts: http.HttpRequestOptions = {
      method: method,
      header: headers,
      expectDataType: expect,
      connectTimeout: 15000,
      readTimeout: timeoutMs,
    };
    if (body !== null) {
      opts.extraData = body;
    }
    try {
      const resp = await req.request(this.base + path, opts);
      const status = resp.responseCode as number;
      let text = '';
      const r = resp.result;
      if (typeof r === 'string') {
        text = r as string;
      } else if (r !== null && r !== undefined) {
        try {
          text = JSON.stringify(r);
        } catch (e) {
          text = '';
        }
      }
      return { status: status, headers: headersOf(resp), body: text };
    } finally {
      req.destroy();
    }
  }

  async request(method: string, path: string, headers: Record<string, string> = {}, body: string | null = null,
    timeoutMs: number = 60000): Promise<HttpResponse> {
    let m = http.RequestMethod.GET;
    const up = method.toUpperCase();
    if (up === 'POST') {
      m = http.RequestMethod.POST;
    } else if (up === 'PUT') {
      m = http.RequestMethod.PUT;
    } else if (up === 'DELETE') {
      m = http.RequestMethod.DELETE;
    }
    const payload = body !== null ? body : (up === 'POST' || up === 'PUT' ? '' : null);
    return this.doRequest(m, path, headers, payload, timeoutMs, http.HttpDataType.STRING);
  }

  /** A POST with a raw binary body (image upload); the reply is read as JSON text. */
  async requestBinary(method: string, path: string, headers: Record<string, string>, body: ArrayBuffer,
    timeoutMs: number = 120000): Promise<HttpResponse> {
    const up = method.toUpperCase();
    const m = up === 'POST' ? http.RequestMethod.POST : (up === 'PUT' ? http.RequestMethod.PUT : http.RequestMethod.GET);
    return this.doRequest(m, path, headers, body, timeoutMs, http.HttpDataType.STRING);
  }

  async postJson(path: string, json: JObj): Promise<HttpResponse> {
    const headers: Record<string, string> = { 'content-type': 'application/json' };
    return this.request('POST', path, headers, JSON.stringify(json), 60000);
  }

  async putJson(path: string, json: JObj): Promise<HttpResponse> {
    const headers: Record<string, string> = { 'content-type': 'application/json' };
    return this.request('PUT', path, headers, JSON.stringify(json), 60000);
  }

  async get(path: string, headers: Record<string, string> = {}): Promise<HttpResponse> {
    return this.request('GET', path, headers, null, 60000);
  }

  async delete(path: string): Promise<HttpResponse> {
    return this.request('DELETE', path, {}, null, 60000);
  }

  /** A socket carrying JSON text frames (no binary frames). */
  socket(path: string): BackendSocket {
    let wsBase = this.base;
    if (wsBase.startsWith('https')) {
      wsBase = 'wss' + wsBase.substring('https'.length);
    } else if (wsBase.startsWith('http')) {
      wsBase = 'ws' + wsBase.substring('http'.length);
    }
    return new DirectSocket(wsBase + path);
  }
}

export class DirectSocket implements BackendSocket {
  onOpen: () => void = () => {};
  onText: (text: string) => void = () => {};
  onClosed: () => void = () => {};
  private ws: webSocket.WebSocket;
  private closed: boolean = false;
  private opened: boolean = false;
  private queue: string[] = [];
  private url: string;

  constructor(url: string) {
    this.url = url;
    this.ws = webSocket.createWebSocket();
    this.ws.on('open', (err: BusinessError, _value: Object) => {
      if (this.closed) {
        return;
      }
      if (err !== null && err !== undefined && err.code !== 0) {
        return;
      }
      this.opened = true;
      const pending = this.queue;
      this.queue = [];
      for (let i = 0; i < pending.length; i++) {
        this.ws.send(pending[i]).catch((_e: Object) => {});
      }
      this.onOpen();
    });
    this.ws.on('message', (err: BusinessError, value: string | ArrayBuffer) => {
      if (this.closed) {
        return;
      }
      if (typeof value === 'string') {
        this.onText(value as string);
      }
    });
    this.ws.on('close', (_err: BusinessError, _value: webSocket.CloseResult) => {
      this.fireClosed();
    });
    this.ws.on('error', (_err: BusinessError) => {
      this.fireClosed();
    });
    this.ws.connect(url).catch((_e: Object) => {
      this.fireClosed();
    });
  }

  private fireClosed(): void {
    if (this.closed) {
      return;
    }
    this.closed = true;
    this.opened = false;
    this.queue = [];
    this.onClosed();
  }

  async send(text: string): Promise<void> {
    if (this.closed) {
      throw new Error('socket closed');
    }
    if (!this.opened) {
      this.queue.push(text);
      return;
    }
    const ok = await this.ws.send(text);
    if (!ok) {
      throw new Error('socket send failed');
    }
  }

  async close(): Promise<void> {
    if (this.closed) {
      return;
    }
    this.closed = true;
    this.opened = false;
    this.queue = [];
    try {
      await this.ws.close();
    } catch (e) {
      // already closed
    }
  }
}

/** "192.168.1.5:23001" → "http://192.168.1.5:23001"; trims slashes; null when unusable. */
export function normalizeServerUrl(raw: string): string | null {
  let s = raw.trim();
  if (s.length === 0) {
    return null;
  }
  if (/^alma:\/\//i.test(s)) {
    const link = parsePairingLink(s);
    if (link === null || link.e2e) {
      return null;
    }
    s = link.url;
  }
  if (!/^https?:\/\//i.test(s)) {
    s = 'http://' + s;
  }
  s = s.replace(/\/+$/, '');
  return /^https?:\/\/[^/]+/i.test(s) ? s : null;
}

export interface PairingLinkInfo {
  url: string;
  e2e: boolean;
  code: string;
}

/** alma://connect?u=<url>&k=<code>&e2e=1 (pairing/PairingLink.kt). */
export function parsePairingLink(raw: string): PairingLinkInfo | null {
  const trimmed = raw.trim();
  const lower = trimmed.toLowerCase();
  if (!lower.startsWith('alma://')) {
    return null;
  }
  const rest = trimmed.substring('alma://'.length);
  const q = rest.indexOf('?');
  const route = (q >= 0 ? rest.substring(0, q) : rest).replace(/^\/+|\/+$/g, '');
  if (route !== 'connect') {
    return null;
  }
  const query = q >= 0 ? rest.substring(q + 1) : '';
  const items = query.split('&');
  let u = '';
  let code = '';
  let e2e = false;
  for (let i = 0; i < items.length; i++) {
    if (items[i].length === 0) {
      continue;
    }
    const eq = items[i].indexOf('=');
    const k = eq >= 0 ? items[i].substring(0, eq) : items[i];
    const v = eq >= 0 ? items[i].substring(eq + 1) : '';
    const dk = decodeURIComponent(k);
    const dv = decodeURIComponent(v.replace(/\+/g, '%2B'));
    if (dk === 'u') {
      u = dv;
    } else if (dk === 'k') {
      code = dv;
    } else if (dk === 'e2e') {
      e2e = dv === '1';
    }
  }
  if (!/^https?:\/\//i.test(u)) {
    return null;
  }
  return { url: u.replace(/\/+$/, ''), e2e: e2e && code.length > 0, code: code };
}

/** The JSON body of a response, or null. */
export function bodyObj(r: HttpResponse): JObj | null {
  return asObj(JSON.parse(r.body) as Object | null);
}

export function errorOf(r: HttpResponse): string {
  const j = bodyObj(r);
  const err = strAt(j, 'error');
  if (err !== null && err.length > 0) {
    return err;
  }
  const msg = strAt(j, 'message');
  if (msg !== null && msg.length > 0) {
    return msg;
  }
  return 'HTTP ' + r.status.toString();
}
