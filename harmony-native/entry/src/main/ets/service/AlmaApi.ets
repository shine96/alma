// Typed REST surface over a DirectBackend — port of the core of
// android-native networking/AlmaApi.kt (threads, messages, models, settings,
// workspaces, trash).

import { JObj, arrAt, asObj, boolAt, numAt, objArrAt, objAt, parseJson, parseObj, strAt, strOr } from '../common/Json';
import {
  AppSettings, ChatMessage, ChatThread, ModelInfo, ThreadListing, ThreadPage, Workspace,
  listingFrom, listingWith, messageFrom, modelFrom, settingsFrom, threadFrom, workspaceFrom
} from '../model/Models';
import { ApiError, DirectBackend, HttpResponse, bodyObj, errorOf } from './Backend';

export interface HealthInfo {
  ok: boolean;
  name: string | null;
  deviceId: string | null;
  display: boolean;
  version: string | null;
}

export interface UploadedImage {
  url: string;
}

export class AlmaApi {
  backend: DirectBackend;
  listing: ThreadListing | null = null;
  private modelsHeld: ModelInfo[] | null = null;
  private modelsEtag: string | null = null;
  private settingsHeld: AppSettings | null = null;
  private settingsEtag: string | null = null;

  constructor(backend: DirectBackend) {
    this.backend = backend;
  }

  check(r: HttpResponse): HttpResponse {
    if (r.status < 200 || r.status > 299) {
      throw new ApiError(r.status, errorOf(r));
    }
    return r;
  }

  async health(): Promise<HealthInfo> {
    const r = await this.backend.get('/api/health', {});
    const j = bodyObj(r);
    return {
      ok: r.status >= 200 && r.status <= 299 && strAt(j, 'status') === 'ok',
      name: strAt(j, 'name'),
      deviceId: strAt(j, 'deviceId'),
      display: j === null || boolAt(j, 'display') !== false,
      version: strAt(j, 'version'),
    };
  }

  private etagOf(r: HttpResponse): string | null {
    const h = r.headers['etag'];
    return h !== undefined && h.length > 0 ? h : null;
  }

  async settings(refresh: boolean = false): Promise<AppSettings> {
    const headers: Record<string, string> = {};
    if (!refresh && this.settingsHeld !== null && this.settingsEtag !== null) {
      headers['if-none-match'] = this.settingsEtag;
    }
    const r = await this.backend.request('GET', '/api/settings', headers, null, 30000);
    if (r.status === 304 && this.settingsHeld !== null) {
      return this.settingsHeld;
    }
    this.check(r);
    const v = settingsFrom(bodyObj(r));
    this.settingsHeld = v;
    this.settingsEtag = this.etagOf(r);
    return v;
  }

  async models(refresh: boolean = false): Promise<ModelInfo[]> {
    const headers: Record<string, string> = {};
    if (!refresh && this.modelsHeld !== null && this.modelsEtag !== null) {
      headers['if-none-match'] = this.modelsEtag;
    }
    const r = await this.backend.request('GET', '/api/models', headers, null, 30000);
    if (r.status === 304 && this.modelsHeld !== null) {
      return this.modelsHeld;
    }
    this.check(r);
    const j = bodyObj(r);
    const data = objArrAt(j, 'data');
    const out: ModelInfo[] = [];
    for (let i = 0; i < data.length; i++) {
      const m = modelFrom(data[i]);
      if (m !== null) {
        out.push(m);
      }
    }
    this.modelsHeld = out;
    this.modelsEtag = this.etagOf(r);
    return out;
  }

  /** The whole thread list. Uses ETag revalidation and the server's list delta. */
  async threads(): Promise<ChatThread[]> {
    const held = this.listing;
    const headers: Record<string, string> = {};
    if (held !== null && held.etag !== null) {
      headers['if-none-match'] = held.etag;
    }
    const r = await this.backend.request('GET', '/api/threads?fields=list&delta=1', headers, null, 60000);
    if (r.status === 304 && held !== null) {
      return held.threads;
    }
    this.check(r);
    const etag = this.etagOf(r);
    // The server answers with a top-level JSON array here (and a delta object
    // only when revalidating against a held ETag), so parse the raw JSON rather
    // than insisting on an object (QA-BUG-003).
    const body: Object | null = parseJson(r.body);
    let next: ThreadListing | null = null;
    if (body === null) {
      next = null;
    } else if (Array.isArray(body)) {
      next = listingFrom(body, etag);
    } else if (held !== null) {
      const delta = asObj(body);
      next = delta === null ? null : listingWith(held, delta, etag);
    }
    if (next === null) {
      const full = this.check(await this.backend.get('/api/threads?fields=list', {}));
      next = listingFrom(parseJson(full.body), this.etagOf(full));
    }
    if (next === null) {
      throw new ApiError(r.status, 'Bad thread list payload');
    }
    this.listing = next;
    return next.threads;
  }

  async threadPage(id: string, tail: number = 0, before: string | null = null, limit: number = 200): Promise<ThreadPage> {
    let q = '';
    if (before !== null && before.length > 0) {
      q = '?before=' + encodeURIComponent(before) + '&limit=' + limit.toString();
    } else if (tail > 0) {
      q = '?tail=' + tail.toString();
    }
    const r = this.check(await this.backend.get('/api/threads/' + encodeURIComponent(id) + q, {}));
    const json = bodyObj(r);
    const t = threadFrom(json);
    if (t === null) {
      throw new ApiError(r.status, 'Bad thread payload');
    }
    const messages: ChatMessage[] = [];
    const arr = objArrAt(json, 'messages');
    for (let i = 0; i < arr.length; i++) {
      const m = messageFrom(arr[i]);
      if (m !== null) {
        messages.push(m);
      }
    }
    return {
      thread: t,
      messages: messages,
      offset: numAt(json, 'messagesOffset'),
      total: numAt(json, 'messagesTotal'),
    };
  }

  async createThread(title: string, model: string | null, reasoningEffort: string | null,
    workspaceId: string | null, noProject: boolean = false): Promise<ChatThread> {
    const body: JObj = { 'title': title };
    if (model !== null && model.length > 0) {
      body['model'] = model;
    }
    if (reasoningEffort !== null && reasoningEffort.length > 0) {
      body['reasoningEffort'] = reasoningEffort;
    }
    if (workspaceId !== null && workspaceId.length > 0) {
      body['workspaceId'] = workspaceId;
    } else if (noProject) {
      body['noProject'] = true;
    }
    const r = this.check(await this.backend.postJson('/api/threads', body));
    const t = threadFrom(bodyObj(r));
    if (t === null) {
      throw new ApiError(r.status, 'Bad thread payload');
    }
    return t;
  }

  async updateThread(id: string, fields: JObj): Promise<void> {
    this.check(await this.backend.putJson('/api/threads/' + encodeURIComponent(id), fields));
  }

  async deleteThread(id: string): Promise<void> {
    this.check(await this.backend.delete('/api/threads/' + encodeURIComponent(id)));
  }

  async trashedThreads(): Promise<ChatThread[]> {
    const r = await this.backend.get('/api/trash/threads', {});
    if (r.status === 404) {
      return [];
    }
    this.check(r);
    const out: ChatThread[] = [];
    const arr = arrAt(parseObj(r.body), 'threads');
    for (let i = 0; i < arr.length; i++) {
      const t = threadFrom(asObj(arr[i]));
      if (t !== null) {
        out.push(t);
      }
    }
    return out;
  }

  async restoreThread(id: string): Promise<ChatThread | null> {
    const r = this.check(await this.backend.postJson('/api/trash/threads/' + encodeURIComponent(id) + '/restore', {}));
    return threadFrom(objAt(bodyObj(r), 'thread'));
  }

  async purgeThread(id: string): Promise<void> {
    this.check(await this.backend.delete('/api/trash/threads/' + encodeURIComponent(id)));
  }

  async workspaces(): Promise<Workspace[]> {
    const r = this.check(await this.backend.get('/api/workspaces?includeWorktrees=true', {}));
    // Top-level JSON array (QA-BUG-003).
    const body: Object | null = parseJson(r.body);
    const out: Workspace[] = [];
    if (body !== null && Array.isArray(body)) {
      const rows = body as Object[];
      for (let i = 0; i < rows.length; i++) {
        const w = workspaceFrom(asObj(rows[i]));
        if (w !== null) {
          out.push(w);
        }
      }
    }
    return out;
  }

  /** PUT /api/settings with a partial tree (e.g. {chat: {defaultModel}}). */
  async updateSettings(patch: JObj): Promise<AppSettings> {
    const r = this.check(await this.backend.putJson('/api/settings', patch));
    const v = settingsFrom(bodyObj(r));
    this.settingsHeld = v;
    return v;
  }

  /** POST /api/attachments/image with raw bytes; answers the gallery URL. */
  async uploadImage(data: ArrayBuffer, mediaType: string): Promise<UploadedImage> {
    const headers: Record<string, string> = { 'content-type': mediaType };
    const r = this.backend;
    // Raw-body POST goes through the same HTTP request path, as an ArrayBuffer.
    const resp = await r.requestBinary('POST', '/api/attachments/image', headers, data, 120000);
    this.check(resp);
    const j = parseObj(resp.body);
    const url = strAt(j, 'url');
    if (url === null || url.length === 0) {
      throw new ApiError(resp.status, 'Bad upload reply');
    }
    return { url: url };
  }

  /** The backend path an image src is fetched from, or null for a remote URL. */
  static backendImagePath(src: string): string | null {
    if (src.startsWith('data:')) {
      return null;
    }
    if (src.startsWith('/api/') || src.startsWith('/ws/')) {
      return src;
    }
    if (src.startsWith('/') && !src.startsWith('//')) {
      return src;
    }
    // A file on the computer (absolute path, Windows drive path, file:// URL).
    if (src.toLowerCase().startsWith('file:')) {
      let p = src.substring(5);
      if (p.startsWith('///')) {
        p = p.substring(2);
      } else if (p.startsWith('//')) {
        p = p.substring(2);
      }
      if (/^\/[A-Za-z]:[\\/]/.test(p)) {
        p = p.substring(1);
      }
      return '/api/files-abs-binary?path=' + encodeURIComponent(percentDecoded(p));
    }
    if (/^[A-Za-z]:[\\/]/.test(src)) {
      return '/api/files-abs-binary?path=' + encodeURIComponent(src);
    }
    return null;
  }

  /** A URL an Image component can load for a part, or '' when it is a data URL (decoded separately). */
  imageUrl(src: string): string {
    if (src.startsWith('data:')) {
      return src;
    }
    const p = AlmaApi.backendImagePath(src);
    if (p !== null) {
      return this.backend.base + p;
    }
    return src;
  }
}

export function percentDecoded(s: string): string {
  if (!s.includes('%')) {
    return s;
  }
  try {
    return decodeURIComponent(s);
  } catch (e) {
    return s;
  }
}

/** Display name of a model's provider for group headers. */
export function providerLabel(m: ModelInfo): string {
  return m.providerName.length > 0 ? m.providerName : m.providerId;
}

export function modelById(models: ModelInfo[], id: string | null): ModelInfo | null {
  if (id === null || id.length === 0) {
    return null;
  }
  for (let i = 0; i < models.length; i++) {
    if (models[i].id === id) {
      return models[i];
    }
  }
  return null;
}

export function trimmed(s: string | null | undefined): string {
  return s === null || s === undefined ? '' : s.trim();
}

export function defaultModelId(models: ModelInfo[]): string | null {
  return models.length > 0 ? models[0].id : null;
}

export function trimmedOr(s: string | null | undefined, fallback: string): string {
  const t = trimmed(s);
  return t.length > 0 ? t : fallback;
}
