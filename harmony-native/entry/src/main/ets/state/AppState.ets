// The app-level state: saved computers, the active connection, the thread
// list, projects, models, settings, and routing of socket events to the open
// conversation. Port of the relevant parts of android-native app/AppModel.kt.

import { preferences } from '@kit.ArkData';
import { common, ConfigurationConstant, UIAbility } from '@kit.AbilityKit';
import { JObj, asObj, boolOr, parseObj, strAt, strArrAt } from '../common/Json';
import { errorMessage, uuid } from '../common/Util';
import {
  AppSettings, ChatThread, ModelInfo, ThreadEvent, Workspace, eventThreadId, settingsFrom, threadFrom,
  withGenerating, withModel, withTitle
} from '../model/Models';
import { ThreadModel, ThreadHost } from './ThreadModel';
import { ThreadSort } from './ThreadGrouping';
import { AlmaApi, HealthInfo } from '../service/AlmaApi';
import { AlmaBackend, ApiError, DirectBackend, normalizeServerUrl, parsePairingLink } from '../service/Backend';
import { ThreadSocket } from '../service/ThreadSocket';
import { RelayBackend } from '../relay/RelayBackend';
import { RelayTunnel, TunnelStateKind } from '../relay/RelayTunnel';

export interface SavedServer {
  id: string;
  url: string;
  name: string;
  deviceId: string;
  lastUsedAt: number;
  /** A3: connected through the E2E relay tunnel (pairing link e2e=1). */
  e2e: boolean;
  /** A3: pairing code `k` of the e2e link — the relay routing secret. */
  code: string;
}

export interface PendingPairing {
  raw: string;
  e2e: boolean;
}

export const CONN_DISCONNECTED = 'disconnected';
export const CONN_CONNECTING = 'connecting';
export const CONN_ONLINE = 'online';
export const CONN_ERROR = 'error';

/**
 * A6-4 (parity spec §六): the Connecting… state must have a hard cap — a valid
 * address whose backend never answers may not spin forever. The health probe
 * behind Connect / Add is bounded to this many milliseconds; on timeout the
 * user gets a visible error and can tap Connect again to retry.
 */
export const CONNECT_PROBE_TIMEOUT_MS = 5000;

/**
 * Bounds one /api/health probe: resolves with the health info, or rejects —
 * with the probe's own error, or with a timeout ApiError once `timeoutMs`
 * elapsed. The underlying request keeps running to its own transport timeout
 * when the guard fires first; its late result is discarded here.
 */
export function probeHealthWithTimeout(health: Promise<HealthInfo>, url: string,
  timeoutMs: number = CONNECT_PROBE_TIMEOUT_MS): Promise<HealthInfo> {
  return new Promise<HealthInfo>((resolve: (value: HealthInfo) => void, reject: (reason: Object) => void) => {
    let done = false;
    const timer = setTimeout(() => {
      if (done) {
        return;
      }
      done = true;
      reject(new ApiError(0, 'Could not reach ' + url + ' — the computer did not answer in time. Check the address and tap Connect to retry.'));
    }, timeoutMs);
    health.then((h: HealthInfo) => {
      if (done) {
        return;
      }
      done = true;
      clearTimeout(timer);
      resolve(h);
    }).catch((e: Object) => {
      if (done) {
        return;
      }
      done = true;
      clearTimeout(timer);
      reject(e);
    });
  });
}

export type Appearance = 'system' | 'light' | 'dark';

export class AppState implements ThreadHost {
  private static instance: AppState | null = null;

  static get I(): AppState {
    if (AppState.instance === null) {
      AppState.instance = new AppState();
    }
    return AppState.instance;
  }

  private ctx: common.UIAbilityContext | null = null;
  private prefs: preferences.Preferences | null = null;
  rev: number = 0;

  // Saved computers
  servers: SavedServer[] = [];
  activeServerId: string = '';
  connState: string = CONN_DISCONNECTED;
  connError: string = '';
  /** G1-5 (parity spec §六): true only for the e2e relay tunnel (A3). The
   *  HarmonyOS client is direct-transport only until RelayBackend lands, so
   *  this stays false and the settings row reads "Transport only". */
  connE2e: boolean = false;
  health: HealthInfo | null = null;

  // Server data
  threads: ChatThread[] = [];
  threadsLoading: boolean = false;
  threadsLoaded: boolean = false;
  threadsError: string = '';
  workspaces: Workspace[] = [];
  models: ModelInfo[] = [];
  settings: AppSettings = settingsFrom(null);
  socketConnected: boolean = false;

  // Navigation / UI state
  view: string = 'chats'; // chats | settings | trash
  selectedProject: string | null = null; // null = all chats; '' = no project
  searchQuery: string = '';
  current: ThreadModel | null = null;
  trash: ChatThread[] = [];
  toast: string = '';
  appearance: Appearance = 'system';
  /** Sidebar sort (ChatSort.kt): Pinned = starred first (default), Recent = newest only. */
  threadSort: ThreadSort = 'pinned';
  pendingPairing: PendingPairing | null = null;

  private backend: AlmaBackend | null = null;
  private tunnel: RelayTunnel | null = null;
  private apiObj: AlmaApi | null = null;
  private sock: ThreadSocket | null = null;
  private connectSeq: number = 0;

  // ------------------------------------------------------------------ lifecycle

  async init(context: common.UIAbilityContext): Promise<void> {
    if (this.ctx !== null) {
      return;
    }
    this.ctx = context;
    try {
      this.prefs = await preferences.getPreferences(context, 'alma_prefs');
      const raw = this.prefs.getSync('servers', '[]') as string;
      const arr: Object | null = parseObj(raw);
      if (arr !== null && Array.isArray(arr)) {
        // stored as a JSON array string
      }
      this.servers = this.decodeServers(raw);
      const active = this.prefs.getSync('activeServer', '') as string;
      this.activeServerId = active;
      const app = this.prefs.getSync('appearance', 'system') as string;
      this.appearance = app === 'light' || app === 'dark' ? app as Appearance : 'system';
      const sortRaw = this.prefs.getSync('threadSort', 'pinned') as string;
      this.threadSort = sortRaw === 'recent' ? 'recent' : 'pinned';
    } catch (err) {
      this.servers = [];
    }
    this.applyAppearance();
    this.bump();
    if (this.activeServer()) {
      this.connect(this.activeServer() as SavedServer);
    }
  }

  private decodeServers(raw: string): SavedServer[] {
    const out: SavedServer[] = [];
    let parsed: Object | null = null;
    try {
      parsed = JSON.parse(raw) as Object | null;
    } catch (err) {
      return out;
    }
    if (parsed === null || !Array.isArray(parsed)) {
      return out;
    }
    const arr = parsed as Object[];
    for (let i = 0; i < arr.length; i++) {
      const o = asObj(arr[i]);
      if (o === null) {
        continue;
      }
      const url = strAt(o, 'url');
      if (url === null || url.length === 0) {
        continue;
      }
      out.push({
        id: strAt(o, 'id') ?? uuid(),
        url: url,
        name: strAt(o, 'name') ?? '',
        deviceId: strAt(o, 'deviceId') ?? '',
        lastUsedAt: (o['lastUsedAt'] as number) ?? 0,
        e2e: o['e2e'] === true,
        code: strAt(o, 'code') ?? '',
      });
    }
    return out;
  }

  private savePrefs(): void {
    const p = this.prefs;
    if (p === null) {
      return;
    }
    try {
      const rows: Object[] = [];
      for (let i = 0; i < this.servers.length; i++) {
        const s = this.servers[i];
        const row: JObj = {
          'id': s.id, 'url': s.url, 'name': s.name, 'deviceId': s.deviceId, 'lastUsedAt': s.lastUsedAt,
          'e2e': s.e2e, 'code': s.code
        };
        rows.push(row);
      }
      p.putSync('servers', JSON.stringify(rows));
      p.putSync('activeServer', this.activeServerId);
      p.putSync('appearance', this.appearance);
      p.putSync('threadSort', this.threadSort);
      p.flush();
    } catch (err) {
      // persistence is best-effort
    }
  }

  setThreadSort(sort: ThreadSort): void {
    if (this.threadSort !== sort) {
      this.threadSort = sort;
      this.savePrefs();
      this.bump();
    }
  }

  bump(): void {
    this.rev += 1;
    try {
      AppStorage.setOrCreate('almaRev', this.rev);
    } catch (err) {
      // AppStorage is unavailable before the UI starts (unit tests)
    }
  }

  // ------------------------------------------------------------------ appearance

  setAppearance(a: Appearance): void {
    this.appearance = a;
    this.applyAppearance();
    this.savePrefs();
    try {
      AppStorage.setOrCreate('almaThemeTick', Date.now());
    } catch (err) {
      // no UI
    }
    this.bump();
  }

  private applyAppearance(): void {
    const ctx = this.ctx;
    if (ctx === null) {
      return;
    }
    let mode = ConfigurationConstant.ColorMode.COLOR_MODE_NOT_SET;
    if (this.appearance === 'dark') {
      mode = ConfigurationConstant.ColorMode.COLOR_MODE_DARK;
    } else if (this.appearance === 'light') {
      mode = ConfigurationConstant.ColorMode.COLOR_MODE_LIGHT;
    }
    try {
      ctx.getApplicationContext().setColorMode(mode);
    } catch (err) {
      // not fatal
    }
  }

  // ------------------------------------------------------------------ hosts for ThreadModel

  api(): AlmaApi | null {
    return this.apiObj;
  }

  socket(): ThreadSocket | null {
    return this.sock;
  }

  defaultModel(): string | null {
    if (this.settings.defaultModel !== null && this.settings.defaultModel.length > 0) {
      return this.settings.defaultModel;
    }
    return this.models.length > 0 ? this.models[0].id : null;
  }

  defaultReasoningEffort(): string | null {
    return null;
  }

  defaultFastMode(): boolean | null {
    return null;
  }

  modelsList(): ModelInfo[] {
    return this.models;
  }

  modelById(id: string | null): ModelInfo | null {
    if (id === null) {
      return null;
    }
    for (let i = 0; i < this.models.length; i++) {
      if (this.models[i].id === id) {
        return this.models[i];
      }
    }
    return null;
  }

  onDraftAdopted(model: ThreadModel, oldId: string, t: ChatThread): void {
    this.upsertThread(t);
    this.bump();
  }

  onUnreadable(): void {
  }

  // ------------------------------------------------------------------ computers

  activeServer(): SavedServer | null {
    for (let i = 0; i < this.servers.length; i++) {
      if (this.servers[i].id === this.activeServerId) {
        return this.servers[i];
      }
    }
    return null;
  }

  /** G1-5: the Encryption value of the settings Connection card — android
   *  SettingsView.kt:271 `if (current.link.e2e) "End-to-end" else "Transport only"`. */
  encryptionLabel(): string {
    return this.connE2e ? 'End-to-end' : 'Transport only';
  }

  /** Handle an alma://connect?... link or a typed address. Returns an error message, or ''. */
  async addServerFromInput(raw: string): Promise<string> {
    const trimmed = raw.trim();
    if (trimmed.length === 0) {
      return 'Enter the computer\'s address';
    }
    if (trimmed.toLowerCase().startsWith('alma://')) {
      const link = parsePairingLink(trimmed);
      if (link === null) {
        return 'That pairing link is not valid';
      }
      if (link.e2e) {
        return this.addRelayServer(link.url, link.code);
      }
    }
    return this.addServer(trimmed);
  }

  async addServer(raw: string): Promise<string> {
    const url = normalizeServerUrl(raw);
    if (url === null) {
      return 'Enter an address like http://192.168.1.5:23001';
    }
    const existing = this.findServerByUrl(url);
    if (existing !== null) {
      this.activeServerId = existing.id;
      existing.lastUsedAt = Date.now();
      this.savePrefs();
      await this.connect(existing);
      return '';
    }
    this.connState = CONN_CONNECTING;
    this.connError = '';
    this.bump();
    const backend = new DirectBackend(url);
    const api = new AlmaApi(backend);
    let health: HealthInfo;
    try {
      // A6-2 / A6-4: bounded probe — an unreachable or unresponsive address
      // surfaces an error within CONNECT_PROBE_TIMEOUT_MS, not after the
      // 15s connect / 60s read transport timeouts.
      health = await probeHealthWithTimeout(api.health(), url);
    } catch (err) {
      this.connState = CONN_ERROR;
      this.connError = errorMessage(err as Object, 'Could not reach the computer at ' + url);
      this.bump();
      return this.connError;
    }
    if (!health.ok) {
      this.connState = CONN_ERROR;
      this.connError = 'That address answered, but not as an Alma computer';
      this.bump();
      return this.connError;
    }
    const saved: SavedServer = {
      id: uuid(), url: url, name: health.name ?? backend.host, deviceId: health.deviceId ?? '', lastUsedAt: Date.now(),
      e2e: false, code: ''
    };
    this.servers = this.servers.concat([saved]);
    this.activeServerId = saved.id;
    this.savePrefs();
    await this.connect(saved);
    return '';
  }

  /**
   * A3-1: connect through the E2E relay tunnel from a pairing link
   * alma://connect?u=<relay>&k=<code>&e2e=1. The relay origin + code are saved
   * as the computer (url = relay origin, e2e = true), probed through the
   * tunnel (bounded by CONNECT_PROBE_TIMEOUT_MS), and the same tunnel then
   * backs AlmaApi and ThreadSocket.
   */
  async addRelayServer(origin: string, code: string): Promise<string> {
    const clean = origin.replace(/\/+$/, '');
    for (let i = 0; i < this.servers.length; i++) {
      const s = this.servers[i];
      if (s.e2e && s.url === clean && s.code === code) {
        this.activeServerId = s.id;
        s.lastUsedAt = Date.now();
        this.savePrefs();
        await this.connect(s);
        return '';
      }
    }
    const tunnel = new RelayTunnel(clean, code);
    const backend = new RelayBackend(tunnel, clean);
    const api = new AlmaApi(backend);
    this.connState = CONN_CONNECTING;
    this.connError = '';
    this.bump();
    let health: HealthInfo;
    try {
      health = await probeHealthWithTimeout(api.health(), clean);
    } catch (err) {
      tunnel.disconnect();
      this.connState = CONN_ERROR;
      this.connError = errorMessage(err as Object, 'Could not reach the computer through the relay');
      this.bump();
      return this.connError;
    }
    if (!health.ok) {
      tunnel.disconnect();
      this.connState = CONN_ERROR;
      this.connError = 'The relay answered, but not as an Alma computer';
      this.bump();
      return this.connError;
    }
    tunnel.disconnect();
    const saved: SavedServer = {
      id: uuid(), url: clean, name: health.name ?? backend.host, deviceId: health.deviceId ?? '',
      lastUsedAt: Date.now(), e2e: true, code: code
    };
    this.servers = this.servers.concat([saved]);
    this.activeServerId = saved.id;
    this.savePrefs();
    await this.connect(saved);
    return '';
  }

  private findServerByUrl(url: string): SavedServer | null {
    for (let i = 0; i < this.servers.length; i++) {
      if (this.servers[i].url === url) {
        return this.servers[i];
      }
    }
    return null;
  }

  async switchServer(id: string): Promise<void> {
    for (let i = 0; i < this.servers.length; i++) {
      if (this.servers[i].id === id) {
        this.activeServerId = id;
        this.servers[i].lastUsedAt = Date.now();
        this.savePrefs();
        await this.connect(this.servers[i]);
        return;
      }
    }
  }

  /**
   * G1-4: explicit user disconnect. Bumps connectSeq so any in-flight probe or
   * socket event of the old session is discarded, and tears the socket down —
   * ThreadSocket.stop() clears its redial timer, so nothing reconnects on its
   * own afterwards. Reconnecting is only ever a user action (Reconnect /
   * Connect / cold start with a saved active server).
   */
  disconnect(): void {
    this.connectSeq += 1;
    this.teardown();
    this.connState = CONN_DISCONNECTED;
    this.connError = '';
    this.bump();
  }

  /**
   * A6-3 / android AppModel.kt:924 `retryConnection()`: wake the socket now
   * instead of waiting out the reconnect backoff. Used by the offline banner's
   * Reconnect entry; falls back to a full connect when no socket exists.
   */
  retryConnection(): void {
    if (this.tunnel !== null) {
      this.tunnel.retryNow();
    }
    const s = this.sock;
    if (s !== null) {
      s.redialNow();
      return;
    }
    const srv = this.activeServer();
    if (srv !== null) {
      this.connect(srv);
    }
  }

  async removeServer(id: string): Promise<void> {
    const wasActive = this.activeServerId === id;
    this.servers = this.servers.filter((s: SavedServer) => s.id !== id);
    if (wasActive) {
      this.activeServerId = '';
      this.teardown();
      this.connState = CONN_DISCONNECTED;
    }
    this.savePrefs();
    this.bump();
  }

  private teardown(): void {
    if (this.sock !== null) {
      this.sock.stop();
      this.sock = null;
    }
    if (this.tunnel !== null) {
      const t = this.tunnel;
      this.tunnel = null;
      t.stateChanged = () => {};
      t.disconnect();
    }
    this.apiObj = null;
    this.backend = null;
    this.socketConnected = false;
    this.threads = [];
    this.threadsLoaded = false;
    this.workspaces = [];
    this.models = [];
    this.current = null;
    this.trash = [];
  }

  async connect(server: SavedServer): Promise<void> {
    const seq = ++this.connectSeq;
    if (this.sock !== null) {
      this.sock.stop();
      this.sock = null;
    }
    if (this.tunnel !== null) {
      const oldTunnel = this.tunnel;
      this.tunnel = null;
      oldTunnel.stateChanged = () => {};
      oldTunnel.disconnect();
    }
    // G1-3: connecting to a saved computer makes it the active one right away
    // (the connect page's saved list uses this path) — the settings card, the
    // cold-start read-back, and the Reconnect targets then all agree on it.
    if (this.activeServerId !== server.id) {
      this.activeServerId = server.id;
    }
    server.lastUsedAt = Date.now();
    this.savePrefs();
    this.connState = CONN_CONNECTING;
    this.connError = '';
    this.threads = [];
    this.threadsLoaded = false;
    this.threadsError = '';
    this.workspaces = [];
    this.models = [];
    this.current = null;
    this.trash = [];
    this.socketConnected = false;
    this.connE2e = server.e2e && server.code.length > 0;
    this.bump();

    let backend: AlmaBackend;
    if (this.connE2e) {
      // A3: the E2E relay tunnel carries every request and socket of this session.
      const tunnel = new RelayTunnel(server.url, server.code);
      this.tunnel = tunnel;
      tunnel.stateChanged = (kind: TunnelStateKind, _reason: string) => {
        if (seq !== this.connectSeq || this.tunnel !== tunnel) {
          return;
        }
        if (kind === 'closed') {
          if (tunnel.pairingReplaced) {
            this.connState = CONN_ERROR;
            this.connError = 'This computer\'s pairing code was changed. Pair again.';
          } else {
            // A3-3: link dropped — the tunnel redials by itself; keep the UI
            // out of a stuck state and show Connecting until it is ready.
            this.connState = CONN_CONNECTING;
            this.connError = '';
          }
          this.bump();
        } else if (kind === 'ready') {
          const wasOnline = this.connState === CONN_ONLINE;
          this.connState = CONN_ONLINE;
          this.connError = '';
          this.bump();
          if (wasOnline) {
            this.refreshAll();
          }
        }
      };
      backend = new RelayBackend(tunnel, server.url);
    } else {
      backend = new DirectBackend(server.url);
    }
    const api = new AlmaApi(backend);
    try {
      // A6-4: bounded probe — Connecting… can not outlive CONNECT_PROBE_TIMEOUT_MS.
      const health = await probeHealthWithTimeout(api.health(), server.url);
      if (seq !== this.connectSeq) {
        return;
      }
      if (!health.ok) {
        throw new ApiError(0, 'That address answered, but not as an Alma computer');
      }
      this.health = health;
      if (health.name !== null && health.name.length > 0 && server.name !== health.name) {
        server.name = health.name;
        this.savePrefs();
      }
    } catch (err) {
      if (seq !== this.connectSeq) {
        return;
      }
      this.connState = CONN_ERROR;
      this.connError = errorMessage(err as Object, 'Could not reach ' + server.url);
      if (this.tunnel !== null) {
        const failedTunnel = this.tunnel;
        this.tunnel = null;
        failedTunnel.stateChanged = () => {};
        failedTunnel.disconnect();
      }
      this.bump();
      return;
    }
    if (seq !== this.connectSeq) {
      return;
    }
    this.backend = backend;
    this.apiObj = api;
    this.connState = CONN_ONLINE;
    this.bump();

    const socket = new ThreadSocket(backend);
    socket.onEvent = (e: ThreadEvent) => {
      if (seq === this.connectSeq) {
        this.onSocketEvent(e);
      }
    };
    this.sock = socket;
    socket.start();
    await this.refreshAll();
  }

  async refreshAll(): Promise<void> {
    const api = this.apiObj;
    if (api === null) {
      return;
    }
    await this.refreshThreads();
    this.refreshWorkspaces();
    this.refreshModels();
    this.refreshSettings();
  }

  async refreshThreads(): Promise<void> {
    const api = this.apiObj;
    if (api === null) {
      return;
    }
    this.threadsLoading = true;
    this.bump();
    try {
      const list = await api.threads();
      if (this.apiObj !== api) {
        return;
      }
      this.threads = list;
      this.threadsLoaded = true;
      this.threadsError = '';
    } catch (err) {
      if (this.apiObj === api) {
        this.threadsError = errorMessage(err as Object, 'Could not load chats');
      }
    }
    this.threadsLoading = false;
    this.bump();
  }

  async refreshWorkspaces(): Promise<void> {
    const api = this.apiObj;
    if (api === null) {
      return;
    }
    try {
      const list = await api.workspaces();
      if (this.apiObj === api) {
        this.workspaces = list;
        this.bump();
      }
    } catch (err) {
      // projects are optional for the chats list
    }
  }

  async refreshModels(): Promise<void> {
    const api = this.apiObj;
    if (api === null) {
      return;
    }
    try {
      const list = await api.models();
      if (this.apiObj === api) {
        this.models = list;
        this.bump();
      }
    } catch (err) {
      // leave the previous list
    }
  }

  async refreshSettings(): Promise<void> {
    const api = this.apiObj;
    if (api === null) {
      return;
    }
    try {
      const s = await api.settings();
      if (this.apiObj === api) {
        this.settings = s;
        this.bump();
      }
    } catch (err) {
      // keep defaults
    }
  }

  // ------------------------------------------------------------------ socket events

  onSocketEvent(e: ThreadEvent): void {
    if (e.type === 'sync_connected') {
      this.socketConnected = true;
      this.refreshAll();
      const cur = this.current;
      if (cur !== null && !cur.isDraft) {
        cur.load();
      }
      this.bump();
      return;
    }
    if (e.type === 'sync_disconnected') {
      this.socketConnected = false;
      this.bump();
      return;
    }
    if (e.type === 'thread_created' || e.type === 'thread_updated') {
      const t = threadFrom(e.data);
      if (t !== null) {
        this.upsertThread(t);
        this.routeToCurrent(e);
      }
      this.bump();
      return;
    }
    if (e.type === 'generating_snapshot') {
      // The server's authoritative set of threads generating right now.
      const ids = strArrAt(e.data, 'ids');
      const cur = this.current;
      this.threads = this.threads.map((t: ChatThread) => {
        const on = ids.includes(t.id);
        return t.isGenerating === on ? t : withGenerating(t, on);
      });
      if (cur !== null && !cur.isDraft) {
        cur.applyGeneratingSnapshot(ids.includes(cur.threadId));
      }
      this.bump();
      return;
    }
    if (e.type === 'settings_changed') {
      this.refreshSettings();
      return;
    }
    if (e.type === 'providers_changed') {
      this.refreshModels();
      return;
    }
    if (e.type === 'workspace_created' || e.type === 'workspace_updated' || e.type === 'workspace_deleted') {
      this.refreshWorkspaces();
      return;
    }
    if (e.type === 'thread_deleted') {
      const id = strAt(e.data, 'id');
      if (id !== null && id.length > 0) {
        this.threads = this.threads.filter((t: ChatThread) => t.id !== id);
        if (this.current !== null && this.current.threadId === id) {
          this.current = null;
        }
      }
      this.bump();
      return;
    }
    if (e.type === 'title_generated') {
      const tid = eventThreadId(e);
      const title = strAt(e.data, 'title');
      if (title !== null && title.length > 0) {
        this.threads = this.threads.map((t: ChatThread) => t.id === tid ? withTitle(t, title) : t);
      }
      this.routeToCurrent(e);
      this.bump();
      return;
    }
    if (e.type === 'thread_generating') {
      const tid = eventThreadId(e);
      const on = boolOr(e.data, 'isGenerating', false);
      this.threads = this.threads.map((t: ChatThread) => t.id === tid ? withGenerating(t, on) : t);
      this.routeToCurrent(e);
      this.bump();
      return;
    }
    if (e.type === 'message_added' || e.type === 'message_delta' || e.type === 'message_updated' ||
      e.type === 'message_sync' || e.type === 'message_streaming' || e.type === 'message_deleted' ||
      e.type === 'message_rollback' || e.type === 'generation_completed' || e.type === 'generation_error' ||
      e.type === 'generation_stopped' || e.type === 'generation_retry' || e.type === 'thread_messages_reloaded' ||
      e.type === 'thread_workspace_set' || e.type === 'context_compaction_started' || e.type === 'context_compacted') {
      this.routeToCurrent(e);
      this.bump();
      return;
    }
  }

  private routeToCurrent(e: ThreadEvent): void {
    const cur = this.current;
    if (cur === null) {
      return;
    }
    if (cur.isDraft) {
      return;
    }
    const tid = eventThreadId(e);
    if (tid === cur.threadId) {
      cur.handleEvent(e);
    }
  }

  upsertThread(t: ChatThread): void {
    let found = false;
    const out: ChatThread[] = [];
    for (let i = 0; i < this.threads.length; i++) {
      if (this.threads[i].id === t.id) {
        out.push(t);
        found = true;
      } else {
        out.push(this.threads[i]);
      }
    }
    if (!found) {
      out.push(t);
    }
    this.threads = out;
  }

  threadById(id: string): ChatThread | null {
    for (let i = 0; i < this.threads.length; i++) {
      if (this.threads[i].id === id) {
        return this.threads[i];
      }
    }
    return null;
  }

  // ------------------------------------------------------------------ navigation

  openThread(id: string): void {
    this.view = 'chats';
    const existing = this.current;
    if (existing !== null && existing.threadId === id) {
      return;
    }
    if (existing !== null && existing.isDraft) {
      // Leaving a draft discards it (its server row is only created on first send).
    }
    const t = this.threadById(id);
    const m = new ThreadModel(id, t, this);
    m.load();
    this.current = m;
    this.markRoute(m);
    this.bump();
  }

  newChat(projectId: string | null = null): void {
    const model = this.defaultModel();
    const draft = ThreadModel.draft('draft-' + uuid(), projectId, this, model);
    this.current = draft;
    this.view = 'chats';
    this.markRoute(draft);
    this.bump();
  }

  closeCurrent(): void {
    this.current = null;
    this.markRoute(null);
    this.bump();
  }

  private markRoute(m: ThreadModel | null): void {
    try {
      AppStorage.setOrCreate('almaInChat', m !== null);
      AppStorage.setOrCreate('almaCurrentThread', m !== null ? m.threadId : '');
    } catch (err) {
      // no UI
    }
  }

  // ------------------------------------------------------------------ thread actions

  async renameThread(id: string, title: string): Promise<void> {
    const name = title.trim();
    const api = this.apiObj;
    if (name.length === 0) {
      return;
    }
    if (id.startsWith('draft-')) {
      if (this.current !== null && this.current.threadId === id) {
        this.current.applyTitle(name);
      }
      this.bump();
      return;
    }
    if (api === null) {
      return;
    }
    const old = this.threadById(id);
    this.threads = this.threads.map((t: ChatThread) => t.id === id ? withTitle(t, name) : t);
    if (this.current !== null && this.current.threadId === id) {
      this.current.applyTitle(name);
    }
    this.bump();
    try {
      await api.updateThread(id, { 'title': name, 'skipUpdatedAt': true });
    } catch (err) {
      if (old !== null) {
        this.threads = this.threads.map((t: ChatThread) => t.id === id ? withTitle(t, old.title) : t);
        this.bump();
      }
    }
  }

  /** gtdStatus: inbox | todo | in_progress | done | archived. */
  async setThreadStatus(id: string, status: string): Promise<void> {
    const api = this.apiObj;
    if (api === null) {
      return;
    }
    const before = this.threadById(id);
    if (before === null) {
      return;
    }
    const prev = before.gtdStatus;
    if (prev === status) {
      return;
    }
    if (status === 'archived') {
      if (before.isGenerating || id === this.current?.threadId && this.current?.isGenerating === true) {
        this.showToast('Stop the reply before archiving this chat');
        return;
      }
    }
    const patch: JObj = { 'gtdStatus': status };
    if (status === 'archived') {
      patch['archivedFrom'] = prev;
    } else if (prev === 'archived') {
      patch['archivedFrom'] = null;
    }
    this.patchThreadMeta(id, patch);
    this.bump();
    try {
      await api.updateThread(id, { 'metadata': patch, 'skipUpdatedAt': true });
    } catch (err) {
      if (before.isArchived) {
        this.patchThreadMeta(id, { 'gtdStatus': 'archived', 'archivedFrom': patch['archivedFrom'] ?? null });
      } else {
        this.patchThreadMeta(id, { 'gtdStatus': prev });
      }
      this.bump();
    }
  }

  private patchThreadMeta(id: string, patch: JObj): void {
    const out: ChatThread[] = [];
    for (let i = 0; i < this.threads.length; i++) {
      const t = this.threads[i];
      if (t.id !== id) {
        out.push(t);
        continue;
      }
      const next = threadFrom(t.raw);
      const raw: JObj = {};
      const keys = Object.keys(t.raw);
      for (let k = 0; k < keys.length; k++) {
        raw[keys[k]] = t.raw[keys[k]];
      }
      const meta: JObj = {};
      const om = asObj(raw['metadata']);
      if (om !== null) {
        const mk = Object.keys(om);
        for (let k = 0; k < mk.length; k++) {
          meta[mk[k]] = om[mk[k]];
        }
      }
      const pk = Object.keys(patch);
      for (let k = 0; k < pk.length; k++) {
        meta[pk[k]] = patch[pk[k]];
      }
      raw['metadata'] = meta;
      const merged = threadFrom(raw);
      out.push(merged !== null ? merged : t);
    }
    this.threads = out;
  }

  async deleteThread(id: string): Promise<void> {
    const api = this.apiObj;
    if (api === null) {
      return;
    }
    const before = this.threads;
    this.threads = this.threads.filter((t: ChatThread) => t.id !== id);
    if (this.current !== null && this.current.threadId === id) {
      this.current = null;
    }
    this.bump();
    try {
      await api.deleteThread(id);
    } catch (err) {
      this.threads = before;
      this.showToast(errorMessage(err as Object, 'Could not delete the chat'));
      this.bump();
    }
  }

  async loadTrash(): Promise<void> {
    const api = this.apiObj;
    if (api === null) {
      this.trash = [];
      return;
    }
    try {
      this.trash = await api.trashedThreads();
    } catch (err) {
      this.trash = [];
    }
    this.bump();
  }

  async restoreThread(id: string): Promise<void> {
    const api = this.apiObj;
    if (api === null) {
      return;
    }
    try {
      const t = await api.restoreThread(id);
      this.trash = this.trash.filter((x: ChatThread) => x.id !== id);
      if (t !== null) {
        this.upsertThread(t);
      } else {
        this.refreshThreads();
      }
    } catch (err) {
      this.showToast(errorMessage(err as Object, 'Could not restore the chat'));
    }
    this.bump();
  }

  async purgeThread(id: string): Promise<void> {
    const api = this.apiObj;
    if (api === null) {
      return;
    }
    try {
      await api.purgeThread(id);
    } catch (err) {
      // already gone counts as done
    }
    this.trash = this.trash.filter((x: ChatThread) => x.id !== id);
    this.bump();
  }

  async setThreadModel(id: string, model: string, effort: string | null): Promise<void> {
    const api = this.apiObj;
    const cur = this.current;
    if (cur !== null && cur.threadId === id) {
      cur.applyModel(model);
      cur.applyEffort(effort);
    }
    if (id.startsWith('draft-')) {
      this.bump();
      return;
    }
    if (api === null) {
      return;
    }
    this.threads = this.threads.map((t: ChatThread) => t.id === id ? withModel(t, model) : t);
    this.bump();
    const fields: JObj = { 'model': model, 'skipUpdatedAt': true };
    if (effort !== null) {
      fields['reasoningEffort'] = effort;
    }
    try {
      await api.updateThread(id, fields);
    } catch (err) {
      this.showToast(errorMessage(err as Object, 'Could not change the model'));
    }
    this.refreshThreads();
  }

  async setDefaultModel(model: string): Promise<void> {
    const api = this.apiObj;
    if (api === null) {
      return;
    }
    try {
      const chat: JObj = { 'defaultModel': model };
      const patch: JObj = { 'chat': chat };
      this.settings = await api.updateSettings(patch);
      this.bump();
    } catch (err) {
      this.showToast(errorMessage(err as Object, 'Could not save the default model'));
    }
  }

  async setThreadProject(id: string, workspaceId: string | null): Promise<void> {
    const api = this.apiObj;
    const cur = this.current;
    if (cur !== null && cur.threadId === id) {
      cur.applyProject(workspaceId);
    }
    if (id.startsWith('draft-')) {
      this.bump();
      return;
    }
    if (api === null) {
      return;
    }
    this.bump();
    try {
      await api.updateThread(id, { 'workspaceId': workspaceId, 'skipUpdatedAt': true });
    } catch (err) {
      this.showToast(errorMessage(err as Object, 'Could not move the chat'));
    }
    this.refreshThreads();
  }

  showToast(msg: string): void {
    this.toast = msg;
    this.bump();
  }
}
