// The /ws/threads socket: every thread event for every thread, plus the
// client frames. Reconnects itself (at once after a healthy session dropped,
// then backing off 1s → 8s); consumers resync on `sync_connected`.
// Port of android-native networking/ThreadSocket.kt.

import { JObj, parseObj } from '../common/Json';
import { localTimeZone, uuid } from '../common/Util';
import { ThreadEvent, threadEventFrom } from '../model/Models';
import { BackendSocket, DirectBackend } from './Backend';

export interface FileAttachment {
  mediaType: string;
  dataURL: string;
  filename: string;
}

export interface GenerateRequest {
  threadId: string;
  model: string | null;
  text: string | null;
  files: FileAttachment[];
  optimisticId: string | null;
  retryOfMessageId: string | null;
  replaceMessageId: string | null;
  reasoningEffort: string | null;
  /** Fold the message into the running turn (mid-turn steering). */
  steer: boolean;
  replyTo: JObj | null;
  regenerate: boolean;
  fastMode: boolean | null;
}

export function emptyGenerateRequest(threadId: string): GenerateRequest {
  return {
    threadId: threadId, model: null, text: null, files: [], optimisticId: null, retryOfMessageId: null,
    replaceMessageId: null, reasoningEffort: null, steer: false, replyTo: null, regenerate: false, fastMode: null,
  };
}

interface Waiter {
  resolve: (ok: boolean) => void;
}

export class ThreadSocket {
  private backend: DirectBackend;
  private socket: BackendSocket | null = null;
  private stopped: boolean = true;
  private connecting: boolean = false;
  private session: number = 0;
  private healthySessionMs: number = 5000;
  private openedAt: number = 0;
  private backoffSeconds: number = 0;
  private backoffTimer: number = -1;
  private waiters: Waiter[] = [];
  isConnected: boolean = false;
  onEvent: (e: ThreadEvent) => void = () => {};

  constructor(backend: DirectBackend) {
    this.backend = backend;
  }

  start(): void {
    if (!this.stopped) {
      return;
    }
    this.stopped = false;
    this.backoffSeconds = 0;
    this.dial();
  }

  stop(): void {
    this.stopped = true;
    this.clearTimer();
    this.connecting = false;
    const s = this.socket;
    this.socket = null;
    if (s !== null) {
      s.close();
    }
    this.setConnected(false);
    this.resumeWaiters(false);
  }

  /** The link is back or the user tapped retry: dial now instead of waiting out the backoff. */
  redialNow(): void {
    if (this.stopped) {
      this.start();
      return;
    }
    this.clearTimer();
    if (!this.connecting) {
      this.dial();
    }
  }

  private clearTimer(): void {
    if (this.backoffTimer >= 0) {
      clearTimeout(this.backoffTimer);
      this.backoffTimer = -1;
    }
  }

  private setConnected(v: boolean): void {
    if (this.isConnected === v) {
      return;
    }
    this.isConnected = v;
    if (v) {
      this.emitLocal('sync_connected');
      this.resumeWaiters(true);
    } else {
      this.emitLocal('sync_disconnected');
    }
  }

  private emitLocal(type: string): void {
    this.onEvent({ type: type, data: {}, timestamp: Date.now() });
  }

  private resumeWaiters(ok: boolean): void {
    const list = this.waiters;
    this.waiters = [];
    for (let i = 0; i < list.length; i++) {
      list[i].resolve(ok);
    }
  }

  private waitConnected(timeoutMs: number): Promise<boolean> {
    if (this.socket !== null && this.isConnected) {
      return Promise.resolve(true);
    }
    return new Promise<boolean>((resolve: (ok: boolean) => void) => {
      let done = false;
      const waiter: Waiter = {
        resolve: (ok: boolean) => {
          if (done) {
            return;
          }
          done = true;
          resolve(ok);
        }
      };
      this.waiters.push(waiter);
      setTimeout(() => {
        if (done) {
          return;
        }
        const i = this.waiters.indexOf(waiter);
        if (i >= 0) {
          this.waiters.splice(i, 1);
        }
        waiter.resolve(false);
      }, timeoutMs);
    });
  }

  private dial(): void {
    if (this.stopped) {
      return;
    }
    this.connecting = true;
    let s: BackendSocket;
    try {
      s = this.backend.socket('/ws/threads');
    } catch (err) {
      this.connecting = false;
      this.scheduleRedial(false);
      return;
    }
    this.socket = s;
    const mySession = ++this.session;
    let ended = false;
    const onEnd = (): void => {
      if (ended) {
        return;
      }
      ended = true;
      if (this.socket !== s) {
        return;
      }
      this.socket = null;
      this.connecting = false;
      const healthy = this.openedAt > 0 && Date.now() - this.openedAt >= this.healthySessionMs;
      this.setConnected(false);
      if (this.stopped) {
        return;
      }
      this.scheduleRedial(healthy);
    };
    s.onOpen = () => {
      if (ended || this.socket !== s) {
        return;
      }
      this.connecting = false;
      this.openedAt = Date.now();
      this.backoffSeconds = 0;
      this.setConnected(true);
    };
    s.onText = (text: string) => {
      if (ended) {
        return;
      }
      const json = parseObj(text);
      const e = threadEventFrom(json);
      if (e !== null) {
        this.onEvent(e);
      }
    };
    s.onClosed = onEnd;
    // A socket that is already open by the time handlers attach.
    if (mySession <= 0) {
      onEnd();
    }
  }

  private scheduleRedial(healthy: boolean): void {
    if (this.stopped) {
      return;
    }
    const wait = healthy ? 0 : (this.backoffSeconds === 0 ? 1 : Math.min(this.backoffSeconds * 2, 8));
    this.backoffSeconds = wait === 0 ? 0 : Math.min(wait, 8);
    this.clearTimer();
    this.backoffTimer = setTimeout(() => {
      this.backoffTimer = -1;
      if (this.stopped) {
        return;
      }
      if (wait === 0) {
        this.backoffSeconds = 1;
      }
      this.dial();
    }, wait * 1000);
  }

  /** Whether the socket [session] a frame went out on is still the one up. */
  carries(session: number): boolean {
    return this.socket !== null && this.session === session && this.isConnected;
  }

  private async send(type: string, data: JObj): Promise<number> {
    if (this.socket === null || !this.isConnected) {
      const ok = await this.waitConnected(30000);
      if (!ok) {
        throw new Error('Not connected');
      }
    }
    const s = this.socket;
    if (s === null) {
      throw new Error('Not connected');
    }
    const on = this.session;
    const frame: JObj = { 'type': type, 'data': data };
    await s.send(JSON.stringify(frame));
    return on;
  }

  async generate(r: GenerateRequest): Promise<number> {
    const files: Object[] = [];
    for (let i = 0; i < r.files.length; i++) {
      const fj: JObj = {
        'type': 'file', 'mediaType': r.files[i].mediaType, 'url': r.files[i].dataURL, 'filename': r.files[i].filename
      };
      files.push(fj);
    }
    const data: JObj = {
      'threadId': r.threadId,
      'tools': ['__auto__'],
      'enabledMCPServerIds': [],
    };
    if (r.model !== null && r.model.length > 0) {
      data['model'] = r.model;
    }
    if (r.text !== null) {
      const parts: Object[] = files.slice();
      const textPart: JObj = { 'type': 'text', 'text': r.text };
      parts.push(textPart);
      const msg: JObj = { 'role': 'user', 'parts': parts };
      data['userMessage'] = msg;
    } else {
      data['userMessage'] = null;
    }
    data['retryOfMessageId'] = r.retryOfMessageId;
    data['replaceMessageId'] = r.replaceMessageId;
    if (r.regenerate) {
      data['regenerate'] = true;
    }
    if (r.reasoningEffort !== null && r.reasoningEffort.length > 0) {
      data['reasoningEffort'] = r.reasoningEffort;
    }
    if (r.fastMode !== null) {
      data['fastMode'] = r.fastMode;
    }
    const meta: JObj = { 'sentAtTimeZone': localTimeZone() };
    if (r.optimisticId !== null && r.replaceMessageId === null) {
      meta['optimisticId'] = r.optimisticId;
    }
    if (r.replyTo !== null) {
      meta['replyTo'] = r.replyTo;
    }
    data['userMessageMetadata'] = meta;
    data['fromQuickChat'] = false;
    const frameType: string = r.steer ? 'steer_generation' : 'generate_response';
    return this.send(frameType, data);
  }

  async stopGeneration(threadId: string): Promise<void> {
    await this.send('stop_generation', { 'threadId': threadId });
  }

  async createThreadOnServer(threadId: string): Promise<void> {
    // Reserved for protocol parity (thread creation goes through REST).
    if (threadId.length === 0) {
      await this.send('ping', {});
    }
  }

  static newIdempotencyKey(): string {
    return uuid();
  }
}
