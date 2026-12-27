// E2E relay backend — the AlmaBackend implementation that carries every HTTP
// request and WebSocket over the RelayTunnel (A3). Mirrors the relay road of
// android-native networking/Backend.kt: the app layer (AlmaApi / ThreadSocket /
// AppState) keeps consuming the same AlmaBackend interface as DirectBackend.
//
// Wire mapping:
//   request(method, path, headers, body, timeoutMs)  → tunnel.request(...)
//     text body → UTF-8 bytes, reply bytes → UTF-8 string
//   socket(path) → RelaySocket: a BackendSocket that opens a tunnel socket
//     (`wopen`) asynchronously and queues sends until the desktop answers.

import { AlmaBackend, BackendSocket, HttpResponse, ApiError } from '../service/Backend';
import { JObj } from '../common/Json';
import { RelayTunnel, TunnelSocket, RelayErrorTunnel } from './RelayTunnel';
import { utf8Bytes, utf8String } from './RelayCrypto';

/** Turns a tunnel failure into an ApiError the app layer already understands. */
export function relayFailure(e: Object): ApiError {
  if (e instanceof ApiError) {
    return e as ApiError;
  }
  if (e instanceof RelayErrorTunnel) {
    const rt = e as RelayErrorTunnel;
    return new ApiError(0, rt.message);
  }
  const anyErr = e as Record<string, Object>;
  const msg = anyErr['message'];
  return new ApiError(0, typeof msg === 'string' ? msg as string : 'Relay tunnel request failed');
}

export class RelayBackend implements AlmaBackend {
  /** The relay origin (e.g. http://127.0.0.1:23020) — shown as the address. */
  base: string;
  host: string;
  readonly isEncrypted: boolean = true;
  readonly tunnel: RelayTunnel;

  constructor(tunnel: RelayTunnel, origin: string) {
    this.tunnel = tunnel;
    this.base = origin.replace(/\/+$/, '');
    const m = this.base.match(/^[a-zA-Z][a-zA-Z0-9+.-]*:\/\/([^/:]+)/);
    this.host = m !== null && m.length > 1 ? m[1] : this.base;
  }

  async request(method: string, path: string, headers: Record<string, string> = {}, body: string | null = null,
    timeoutMs: number = 60000): Promise<HttpResponse> {
    const payload = body !== null ? utf8Bytes(body) : null;
    try {
      const r = await this.tunnel.request(method, path, headers, payload, timeoutMs);
      return { status: r.status, headers: r.headers, body: utf8String(r.body) };
    } catch (err) {
      throw relayFailure(err as Object);
    }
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

  /** A POST/PUT with a raw binary body (image upload); the reply is UTF-8 text. */
  async requestBinary(method: string, path: string, headers: Record<string, string>, body: ArrayBuffer,
    timeoutMs: number = 120000): Promise<HttpResponse> {
    try {
      const r = await this.tunnel.requestBinary(method, path, headers, new Uint8Array(body), timeoutMs);
      return { status: r.status, headers: r.headers, body: utf8String(r.body) };
    } catch (err) {
      throw relayFailure(err as Object);
    }
  }

  socket(path: string): BackendSocket {
    return new RelaySocket(this.tunnel, path);
  }
}

/**
 * A BackendSocket carried inside the tunnel. The tunnel socket opens
 * asynchronously (wopen → wonopened), so text frames sent before the desktop
 * answered are queued and flushed on open — same behaviour as DirectSocket's
 * pre-open queue.
 */
export class RelaySocket implements BackendSocket {
  onOpen: () => void = () => {};
  onText: (text: string) => void = () => {};
  onClosed: () => void = () => {};

  private tunnel: RelayTunnel;
  private path: string;
  private inner: TunnelSocket | null = null;
  private closed: boolean = false;
  private closedFired: boolean = false;
  private queue: string[] = [];

  constructor(tunnel: RelayTunnel, path: string) {
    this.tunnel = tunnel;
    this.path = path;
    this.open();
  }

  private open(): void {
    this.tunnel.openSocket(this.path).then((s: TunnelSocket) => {
      if (this.closed) {
        s.close().catch((_e: Object) => {});
        return;
      }
      this.inner = s;
      s.onText = (text: string) => {
        if (!this.closed) {
          this.onText(text);
        }
      };
      s.onClosed = () => {
        this.fireClosed();
      };
      this.onOpen();
      const pending = this.queue;
      this.queue = [];
      for (let i = 0; i < pending.length; i++) {
        s.send(pending[i]).catch((_e: Object) => {});
      }
    }).catch((_e: Object) => {
      this.fireClosed();
    });
  }

  async send(text: string): Promise<void> {
    if (this.closed) {
      return;
    }
    const s = this.inner;
    if (s !== null) {
      await s.send(text);
      return;
    }
    this.queue.push(text);
  }

  async close(): Promise<void> {
    if (this.closed) {
      return;
    }
    this.closed = true;
    const s = this.inner;
    this.inner = null;
    this.queue = [];
    if (s !== null) {
      try {
        await s.close();
      } catch (err) {
        // the link may already be gone
      }
    }
    this.fireClosed();
  }

  private fireClosed(): void {
    if (this.closedFired) {
      return;
    }
    this.closedFired = true;
    this.onClosed();
  }
}
