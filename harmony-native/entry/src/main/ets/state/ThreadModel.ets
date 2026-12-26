// One open conversation: the page of messages on screen, the live stream
// (message_delta through DeltaAccumulator), snapshots through ThreadLedger,
// and sending. Port of the core of android-native chat/ThreadModel.kt.

import { JObj, asObj, boolAt, numAt, objAt, strAt, strArrAt } from '../common/Json';
import {
  ChatMessage, ChatThread, ModelInfo, Role, ThreadEvent, ThreadPage,
  eventThreadId, isOptimistic, messageFrom, metaStr, optimisticMessage, roleOf, threadFrom,
  withActivePath, withEffort, withGenerating, withModel, withTitle, withWorkspace
} from '../model/Models';
import { DeltaAccumulator, MessageDelta, deltaFrom } from '../model/ChatDelta';
import { ThreadLedger, rowKeys } from '../model/ThreadLedger';
import { AlmaApi } from '../service/AlmaApi';
import { ApiError } from '../service/Backend';
import { GenerateRequest, ThreadSocket, emptyGenerateRequest } from '../service/ThreadSocket';
import { errorMessage, uuid } from '../common/Util';

export interface ThreadHost {
  api(): AlmaApi | null;

  socket(): ThreadSocket | null;

  defaultModel(): string | null;

  defaultReasoningEffort(): string | null;

  defaultFastMode(): boolean | null;

  modelsList(): ModelInfo[];

  bump(): void;

  onDraftAdopted(model: ThreadModel, oldId: string, t: ChatThread): void;

  onUnreadable(): void;
}

const TAIL_PAGE = 40;
const EARLIER_PAGE = 100;
const EARLY_DELTAS_FETCH = 20;

export interface SendOptions {
  replaceMessageId?: string | null;
  resendOf?: string | null;
}

/** A send that failed before reaching the computer: its bubble stays in the list, marked "Not sent". */
export interface FailedSend {
  /** Optimistic message id; the same id is the bubble's row id. */
  id: string;
  text: string;
  steer: boolean;
}

export class ThreadModel {
  threadId: string;
  thread: ChatThread | null = null;
  messages: ChatMessage[] = [];
  loaded: boolean = false;
  loading: boolean = false;
  loadError: string | null = null;
  loadingEarlier: boolean = false;
  hasEarlier: boolean = false;
  total: number | null = null;
  isGenerating: boolean = false;
  lastError: string | null = null;
  retryNote: string | null = null;
  sending: boolean = false;
  /** Sends that failed (C3): each has a bubble in [messages]; Retry resends, Undo removes it. */
  failedSends: FailedSend[] = [];
  isDraft: boolean = false;
  draftWorkspaceId: string | null = null;
  draftNoProject: boolean = false;
  draftModel: string | null = null;
  reasoningEffort: string | null = null;
  private host: ThreadHost;
  private ledger: ThreadLedger = new ThreadLedger();
  private accumulators: Map<string, DeltaAccumulator> = new Map<string, DeltaAccumulator>();
  private earlyDeltas: Map<string, MessageDelta[]> = new Map<string, MessageDelta[]>();
  private activePath: string[] = [];
  private pathKnown: boolean = false;
  private resyncTimer: number = -1;
  private resyncInFlight: boolean = false;
  private resyncQueued: boolean = false;
  private creating: Promise<boolean> | null = null;

  constructor(threadId: string, thread: ChatThread | null, host: ThreadHost) {
    this.threadId = threadId;
    this.thread = thread;
    this.host = host;
    if (thread !== null) {
      this.isGenerating = thread.isGenerating;
      this.takeServerPath(thread.activePath);
      this.reasoningEffort = thread.reasoningEffort;
    }
  }

  static draft(threadId: string, workspaceId: string | null, host: ThreadHost, model: string | null): ThreadModel {
    const m = new ThreadModel(threadId, null, host);
    m.isDraft = true;
    m.loaded = true;
    m.draftWorkspaceId = workspaceId;
    m.draftNoProject = workspaceId === null;
    m.draftModel = model;
    return m;
  }

  private takeServerPath(server: string[], path: string[] = server): void {
    this.activePath = path;
    if (server.length > 0) {
      this.pathKnown = true;
    }
  }

  /**
   * Row keys for the message list (ForEach keys): the send identity
   * (postmortem/364) plus a content signature. ArkUI's ForEach does not
   * re-run an item's builder while its key stays the same, so a delta that
   * changes a row must change its key or the streamed text never redraws.
   */
  keys(): string[] {
    const base = rowKeys(this.messages);
    const out: string[] = [];
    for (let i = 0; i < this.messages.length; i++) {
      out.push(base[i] + '#' + ThreadModel.signature(this.messages[i]) +
        (this.isFailed(this.messages[i].id) ? '!F' : ''));
    }
    return out;
  }

  /** True while the bubble for [id] is a send that failed (shows Not sent / Retry / Undo). */
  isFailed(id: string): boolean {
    for (let i = 0; i < this.failedSends.length; i++) {
      if (this.failedSends[i].id === id) {
        return true;
      }
    }
    return false;
  }

  private static signature(m: ChatMessage): string {
    let h = m.parts.length.toString() + ':' + (metaStr(m, 'slotId') ?? '');
    for (let i = 0; i < m.parts.length; i++) {
      const p = m.parts[i];
      h += '|' + p.kind.toString() + ',' + p.text.length.toString() + ',' + (p.state ?? '') + ',' +
        (p.errorText !== null ? p.errorText.length.toString() : '') + ',' + p.stdout.length.toString() + ',' +
        (p.output !== null ? '1' : '0') + ',' + (p.toolCallId ?? '') + ',' + p.hasStreamingOutput.toString();
    }
    return h;
  }

  // ------------------------------------------------------------------ loading

  async load(): Promise<void> {
    if (this.isDraft) {
      this.loaded = true;
      this.host.bump();
      return;
    }
    const api = this.host.api();
    if (api === null) {
      return;
    }
    const ticket = this.ledger.beginFetch();
    this.loading = true;
    if (this.loadError !== null) {
      this.loadError = null;
    }
    this.host.bump();
    try {
      const page: ThreadPage = await api.threadPage(this.threadId, TAIL_PAGE, null, 0);
      if (ticket.seq <= this.lastAppliedSeq()) {
        return;
      }
      this.applyPage(page, ticket.seq, ticket.requestedAt);
      this.loaded = true;
      this.loading = false;
      this.loadError = null;
      this.host.bump();
    } catch (err) {
      this.loading = false;
      this.loaded = true;
      this.loadError = errorMessage(err as Object, 'Could not load this chat');
      this.host.bump();
    }
  }

  private appliedSeqLocal: number = 0;

  private lastAppliedSeq(): number {
    return this.appliedSeqLocal;
  }

  private applyPage(page: ThreadPage, seq: number, requestedAt: number): void {
    if (seq <= this.appliedSeqLocal) {
      return;
    }
    this.appliedSeqLocal = seq;
    const prev: ChatMessage[] = this.messages;
    const snapshot: ChatMessage[] = [];
    for (let i = 0; i < page.messages.length; i++) {
      const m = page.messages[i];
      if (m.threadId.length === 0) {
        m.threadId = this.threadId;
      }
      snapshot.push(m);
    }
    const snapshotPath = page.thread.activePath;
    const livePath = this.activePath.slice();
    // ThreadLedger.applyFetch owns the applied-sequence check; feed it a
    // ticket with the caller's requestedAt so the recency fence is honest.
    const r = this.ledger.reconcile(prev, snapshot, requestedAt);
    let path = snapshotPath;
    let messages = r.messages;
    if (snapshotPath.length > 0) {
      const known: Set<string> = new Set<string>();
      for (let i = 0; i < snapshotPath.length; i++) {
        known.add(snapshotPath[i]);
      }
      const ids: Set<string> = new Set<string>();
      for (let i = 0; i < messages.length; i++) {
        ids.add(messages[i].id);
      }
      const live: Set<string> = new Set<string>();
      for (let i = 0; i < livePath.length; i++) {
        if (!known.has(livePath[i]) && ids.has(livePath[i])) {
          live.add(livePath[i]);
        }
      }
      path = ThreadLedger.withLiveIds(snapshotPath, livePath, live);
      messages = ThreadLedger.orderedKeepingExtras(messages, path);
    }
    this.messages = messages;
    this.takeServerPath(snapshotPath, path);
    const t = page.thread;
    if (this.thread === null || this.thread.id !== t.id) {
      this.thread = t;
    } else {
      this.thread = withGenerating(withActivePath(withTitle(this.thread, t.title), path.length > 0 ? path : this.thread.activePath),
        this.isGenerating || t.isGenerating);
    }
    if (t.reasoningEffort !== null) {
      this.reasoningEffort = t.reasoningEffort;
    }
    this.hasEarlier = page.offset !== null && page.offset > 0;
    this.total = page.total;
    // A fresh snapshot supersedes any streaming accumulator state.
    this.accumulators.clear();
  }

  async loadEarlier(): Promise<void> {
    if (this.loadingEarlier || !this.hasEarlier || this.isDraft || this.messages.length === 0) {
      return;
    }
    const api = this.host.api();
    if (api === null) {
      return;
    }
    const first = this.messages[0];
    this.loadingEarlier = true;
    this.host.bump();
    try {
      const page = await api.threadPage(this.threadId, 0, first.id, EARLIER_PAGE);
      const have: Set<string> = new Set<string>();
      for (let i = 0; i < this.messages.length; i++) {
        have.add(this.messages[i].id);
      }
      const prefix: ChatMessage[] = [];
      for (let i = 0; i < page.messages.length; i++) {
        const m = page.messages[i];
        if (!have.has(m.id) && !this.ledger.isTombstoned(m.id)) {
          if (m.threadId.length === 0) {
            m.threadId = this.threadId;
          }
          prefix.push(m);
        }
      }
      this.messages = prefix.concat(this.messages);
      this.hasEarlier = page.offset !== null && page.offset > 0;
    } catch (err) {
      // keep what we have; the user can pull again
    }
    this.loadingEarlier = false;
    this.host.bump();
  }

  // ------------------------------------------------------------------ sending

  async stop(): Promise<void> {
    const socket = this.host.socket();
    if (socket === null || this.isDraft) {
      return;
    }
    try {
      await socket.stopGeneration(this.threadId);
    } catch (err) {
      this.lastError = errorMessage(err as Object, 'Could not stop');
      this.host.bump();
    }
  }

  private async ensureCreated(): Promise<boolean> {
    if (!this.isDraft) {
      return true;
    }
    if (this.creating !== null) {
      return this.creating;
    }
    const api = this.host.api();
    if (api === null) {
      this.lastError = 'Not connected';
      return false;
    }
    const model = this.draftModel !== null ? this.draftModel : this.host.defaultModel();
    this.creating = this.createOnServer(api, model);
    const ok = await this.creating;
    this.creating = null;
    return ok;
  }

  private async createOnServer(api: AlmaApi, model: string | null): Promise<boolean> {
    try {
      const t = await api.createThread('New Chat', model, this.reasoningEffort, this.draftWorkspaceId, this.draftNoProject);
      const oldId = this.threadId;
      this.threadId = t.id;
      this.thread = t;
      this.isDraft = false;
      this.takeServerPath(t.activePath);
      this.host.onDraftAdopted(this, oldId, t);
      return true;
    } catch (err) {
      this.lastError = errorMessage(err as Object, 'Could not create the chat');
      this.host.bump();
      return false;
    }
  }

  /**
   * Send [text]. A new turn while one is running is sent as mid-turn
   * steering (`steer_generation`), as on Android. [opts.replaceMessageId]
   * edits an earlier user message instead of appending one.
   */
  async send(text: string, opts: SendOptions | null = null): Promise<void> {
    const replacing = opts !== null && opts.replaceMessageId !== undefined && opts.replaceMessageId !== null
      ? opts.replaceMessageId : null;
    const wasGenerating = this.isGenerating;
    const steer = wasGenerating && replacing === null;
    // QA-BUG-005: the optimistic row must carry the `optimistic-` id prefix
    // (shared ledger / Android: `optimistic-${...}`). ThreadLedger.merge folds
    // the server's confirmed user message into the provisional bubble only when
    // that bubble is isOptimistic(); without the prefix the confirmed message
    // was appended next to it, so the bubble showed twice.
    const optimisticId = replacing === null ? 'optimistic-' + uuid() : null;
    const targetThreadId = this.threadId;
    if (optimisticId !== null) {
      const optimistic = optimisticMessage(optimisticId, targetThreadId, text, null);
      const list = this.messages.slice();
      this.ledger.merge(optimistic, list);
      this.messages = list;
    }
    this.isGenerating = true;
    this.lastError = null;
    this.retryNote = null;
    this.sending = true;
    this.host.bump();

    const created = await this.ensureCreated();
    if (!created) {
      this.failSend(optimisticId, steer, text);
      return;
    }
    const socket = this.host.socket();
    if (socket === null) {
      this.failSend(optimisticId, steer, text);
      this.lastError = 'Not connected';
      this.host.bump();
      return;
    }
    const model = this.thread !== null && this.thread.model !== null && this.thread.model.length > 0
      ? this.thread.model : this.host.defaultModel();
    const info = this.modelInfo(model);
    const effort = info !== null && info.reasoning
      ? (this.reasoningEffort !== null ? this.reasoningEffort : this.host.defaultReasoningEffort()) : null;
    const fast = info !== null && info.fast
      ? (this.thread !== null && this.thread.fastMode !== null ? this.thread.fastMode : this.host.defaultFastMode()) : null;
    const req: GenerateRequest = emptyGenerateRequest(this.threadId);
    req.model = model;
    req.text = text;
    req.optimisticId = optimisticId;
    req.replaceMessageId = replacing;
    req.reasoningEffort = effort;
    req.steer = steer;
    req.fastMode = fast;
    try {
      await socket.generate(req);
      this.sending = false;
      this.host.bump();
    } catch (err) {
      this.failSend(optimisticId, steer, text);
      this.lastError = errorMessage(err as Object, 'Couldn\'t send');
      this.host.bump();
    }
  }

  private failSend(optimisticId: string | null, steer: boolean, text: string): void {
    this.sending = false;
    if (optimisticId !== null) {
      // The bubble keeps its text and is marked "Not sent" (isFailed) so the
      // person can Retry or Undo it; nothing is removed until they choose.
      if (!this.isFailed(optimisticId)) {
        this.failedSends = this.failedSends.concat([{ id: optimisticId, text: text, steer: steer }]);
      }
    }
    if (!steer) {
      this.isGenerating = false;
    }
    if (this.lastError === null) {
      this.lastError = 'Couldn\'t send';
    }
    this.host.bump();
  }

  private removeMessage(id: string): void {
    this.messages = this.messages.filter((m: ChatMessage) => m.id !== id);
  }

  /**
   * Retry a failed send (C3): the old bubble is removed first, so the retry
   * leaves exactly one message for that text whether it succeeds or fails again.
   */
  async retrySend(messageId: string): Promise<void> {
    let found: FailedSend | null = null;
    for (let i = 0; i < this.failedSends.length; i++) {
      if (this.failedSends[i].id === messageId) {
        found = this.failedSends[i];
        break;
      }
    }
    if (found === null) {
      return;
    }
    this.failedSends = this.failedSends.filter((f: FailedSend) => f.id !== messageId);
    this.removeMessage(messageId);
    this.host.bump();
    await this.send(found.text);
  }

  /** Undo a failed send: drop the "Not sent" bubble and the error banner. */
  undoFailed(messageId: string): void {
    this.failedSends = this.failedSends.filter((f: FailedSend) => f.id !== messageId);
    this.removeMessage(messageId);
    this.lastError = null;
    this.host.bump();
  }

  /** Reply again to the user message the thread ends on (nothing is replaced). */
  async regenerate(): Promise<void> {
    if (this.isDraft) {
      return;
    }
    const socket = this.host.socket();
    if (socket === null) {
      return;
    }
    const model = this.thread !== null && this.thread.model !== null && this.thread.model.length > 0
      ? this.thread.model : this.host.defaultModel();
    const req = emptyGenerateRequest(this.threadId);
    req.model = model;
    req.regenerate = true;
    req.reasoningEffort = this.reasoningEffort;
    this.isGenerating = true;
    this.lastError = null;
    this.host.bump();
    try {
      await socket.generate(req);
    } catch (err) {
      this.isGenerating = false;
      this.lastError = errorMessage(err as Object, 'Couldn\'t send');
      this.host.bump();
    }
  }

  private modelInfo(id: string | null): ModelInfo | null {
    if (id === null) {
      return null;
    }
    const models = this.host.modelsList();
    for (let i = 0; i < models.length; i++) {
      if (models[i].id === id) {
        return models[i];
      }
    }
    return null;
  }

  // ------------------------------------------------------------------ editor state

  applyTitle(title: string): void {
    if (this.thread !== null) {
      this.thread = withTitle(this.thread, title);
    }
  }

  applyModel(id: string | null): void {
    this.draftModel = id;
    if (this.thread !== null) {
      this.thread = withModel(this.thread, id);
    }
  }

  applyEffort(effort: string | null): void {
    this.reasoningEffort = effort;
    if (this.thread !== null) {
      this.thread = withEffort(this.thread, effort);
    }
  }

  applyProject(workspaceId: string | null): void {
    this.draftWorkspaceId = workspaceId;
    this.draftNoProject = workspaceId === null;
    if (this.thread !== null) {
      this.thread = withWorkspace(this.thread, workspaceId);
    }
  }

  // ------------------------------------------------------------------ events

  /** The server's generating snapshot names this thread (or not). */
  applyGeneratingSnapshot(on: boolean): void {
    if (this.isGenerating === on) {
      return;
    }
    this.isGenerating = on;
    if (this.thread !== null) {
      this.thread = withGenerating(this.thread, on);
    }
    if (!on) {
      this.finalizeAll();
    }
  }

  handleEvent(e: ThreadEvent): void {
    this.apply(e);
    this.host.bump();
  }

  private apply(e: ThreadEvent): void {
    if (e.type === 'thread_generating') {
      const on = boolAt(e.data, 'isGenerating') ?? false;
      const reason = strAt(e.data, 'reason');
      this.isGenerating = on;
      if (this.thread !== null) {
        this.thread = withGenerating(this.thread, on);
      }
      if (on) {
        this.retryNote = null;
      }
      if (!on && reason !== 'reset') {
        this.retryNote = null;
        this.finalizeAll();
        this.host.bump();
      }
      return;
    }
    if (e.type === 'generation_retry') {
      const attempt = numAt(e.data, 'attempt');
      const msg = strAt(e.data, 'message');
      this.retryNote = msg !== null && msg.length > 0 ? msg : (attempt !== null ? 'Retrying (' + attempt.toString() + ')…' : 'Retrying…');
      return;
    }
    if (e.type === 'message_added') {
      this.flushBefore();
      const m = messageFrom(e.data);
      if (m === null) {
        return;
      }
      if (m.threadId.length === 0) {
        m.threadId = this.threadId;
      }
      this.ledger.markLiveWrite(m.id);
      if (!this.activePath.includes(m.id)) {
        this.activePath = this.activePath.concat([m.id]);
      }
      this.mergeLive(m);
      if (m.role === Role.Assistant) {
        const acc = new DeltaAccumulator(m);
        const early = this.earlyDeltas.get(m.id);
        if (early !== undefined) {
          this.earlyDeltas.delete(m.id);
          acc.apply(early);
        }
        this.accumulators.set(m.id, acc);
        this.replaceMessage(acc.message);
        if (acc.hasGap()) {
          this.scheduleGapResync(m.id);
        }
      }
      return;
    }
    if (e.type === 'message_delta') {
      this.retryNote = null;
      const id = strAt(e.data, 'messageId');
      if (id === null || id.length === 0) {
        return;
      }
      const raw = objArrAtLocal(e.data, 'deltas');
      const deltas: MessageDelta[] = [];
      for (let i = 0; i < raw.length; i++) {
        const d = deltaFrom(raw[i]);
        if (d !== null) {
          deltas.push(d);
        }
      }
      if (deltas.length === 0) {
        return;
      }
      this.ledger.markLiveWrite(id);
      let acc = this.accumulators.get(id);
      if (acc === undefined) {
        let existing: ChatMessage | null = null;
        for (let i = 0; i < this.messages.length; i++) {
          if (this.messages[i].id === id) {
            existing = this.messages[i];
            break;
          }
        }
        if (existing === null) {
          const early = this.earlyDeltas.get(id);
          if (early === undefined) {
            const list: MessageDelta[] = [];
            for (let i = 0; i < deltas.length; i++) {
              list.push(deltas[i]);
            }
            this.earlyDeltas.set(id, list);
          } else {
            const room = 512 - early.length;
            for (let i = 0; i < deltas.length && i < room; i++) {
              early.push(deltas[i]);
            }
            if (early.length >= EARLY_DELTAS_FETCH) {
              this.scheduleGapResync(id);
            }
          }
          if (early === undefined) {
            // Deltas for a row we never saw: fetch the row after a short pause
            // only once enough arrive; a normal stream always sends message_added first.
            this.scheduleGapResync(id);
          }
          return;
        }
        acc = new DeltaAccumulator(existing);
        this.accumulators.set(id, acc);
      }
      if (acc.apply(deltas)) {
        this.replaceMessage(acc.message);
      }
      if (acc.hasGap()) {
        this.scheduleGapResync(id);
      }
      return;
    }
    if (e.type === 'message_updated' || e.type === 'message_sync' || e.type === 'message_streaming') {
      this.flushBefore();
      const m = messageFrom(e.data);
      if (m === null) {
        return;
      }
      if (m.threadId.length === 0) {
        m.threadId = this.threadId;
      }
      this.ledger.markLiveWrite(m.id);
      const acc = this.accumulators.get(m.id);
      if (acc !== undefined) {
        acc.reconcile(m, e.type === 'message_sync');
        this.replaceMessage(acc.message);
        if (acc.hasGap()) {
          this.scheduleGapResync(m.id);
        }
      } else {
        this.mergeLive(m);
      }
      return;
    }
    if (e.type === 'message_deleted') {
      const id = strAt(e.data, 'id');
      if (id === null) {
        return;
      }
      this.accumulators.delete(id);
      this.earlyDeltas.delete(id);
      this.ledger.addTombstone(id);
      this.messages = this.messages.filter((m: ChatMessage) => m.id !== id);
      return;
    }
    if (e.type === 'message_rollback') {
      if (strAt(e.data, 'mode') === 'files-and-messages') {
        const ids = strArrAt(e.data, 'deletedMessageIds');
        if (ids.length > 0) {
          for (let i = 0; i < ids.length; i++) {
            this.ledger.addTombstone(ids[i]);
            this.accumulators.delete(ids[i]);
            this.earlyDeltas.delete(ids[i]);
          }
          this.messages = this.messages.filter((m: ChatMessage) => !ids.includes(m.id));
        }
      }
      return;
    }
    if (e.type === 'thread_messages_reloaded') {
      this.load();
      return;
    }
    if (e.type === 'thread_updated') {
      const t = threadFrom(e.data);
      if (t === null) {
        return;
      }
      const live: Set<string> = new Set<string>();
      for (let i = 0; i < this.messages.length; i++) {
        live.add(this.messages[i].id);
      }
      const extra: string[] = [];
      for (let i = 0; i < this.activePath.length; i++) {
        const pid = this.activePath[i];
        if (!t.activePath.includes(pid) && live.has(pid)) {
          extra.push(pid);
        }
      }
      this.takeServerPath(t.activePath, t.activePath.concat(extra));
      this.thread = withGenerating(t, this.isGenerating || t.isGenerating);
      if (t.reasoningEffort !== null) {
        this.reasoningEffort = t.reasoningEffort;
      }
      return;
    }
    if (e.type === 'thread_workspace_set') {
      const ws = strAt(e.data, 'workspaceId');
      if (strAt(e.data, 'id') === this.threadId && ws !== null && ws.length > 0 && this.thread !== null) {
        this.thread = withWorkspace(this.thread, ws);
      }
      return;
    }
    if (e.type === 'generation_error') {
      this.flushBefore();
      this.lastError = strAt(e.data, 'error') ?? 'Generation failed';
      this.isGenerating = false;
      this.retryNote = null;
      if (this.thread !== null) {
        this.thread = withGenerating(this.thread, false);
      }
      this.finalizeAll();
      return;
    }
    if (e.type === 'generation_stopped') {
      this.flushBefore();
      this.retryNote = null;
      return;
    }
    if (e.type === 'generation_completed') {
      this.flushBefore();
      this.retryNote = null;
      const assistantId = strAt(e.data, 'assistantMessageId');
      if (assistantId !== null && assistantId.length > 0) {
        this.finalizeStreaming(assistantId);
      }
      return;
    }
    if (e.type === 'title_generated') {
      const title = strAt(e.data, 'title');
      if (title !== null && title.length > 0 && this.thread !== null) {
        this.thread = withTitle(this.thread, title);
      }
      return;
    }
    if (e.type === 'context_compaction_started') {
      this.retryNote = 'Compacting context…';
      return;
    }
    if (e.type === 'context_compacted') {
      this.retryNote = null;
      if (boolAt(e.data, 'success') === true) {
        this.load();
      }
      return;
    }
  }

  private flushBefore(): void {
    // Kept for parity with Android's coalescing flush; deltas are applied eagerly here.
  }

  private finalizeAll(): void {
    const ids: string[] = [];
    this.accumulators.forEach((_acc: DeltaAccumulator, id: string) => {
      ids.push(id);
    });
    for (let i = 0; i < ids.length; i++) {
      this.finalizeStreaming(ids[i]);
    }
    this.earlyDeltas.clear();
  }

  private finalizeStreaming(id: string): void {
    const acc = this.accumulators.get(id);
    if (acc === undefined) {
      return;
    }
    this.accumulators.delete(id);
    this.replaceMessage(acc.message);
  }

  private replaceMessage(m: ChatMessage): void {
    let found = false;
    const list = this.messages.slice();
    for (let i = 0; i < list.length; i++) {
      if (list[i].id === m.id) {
        list[i] = m;
        found = true;
        break;
      }
    }
    if (!found) {
      this.ledger.merge(m, list);
    }
    this.messages = list;
  }

  private mergeLive(m: ChatMessage): void {
    const list = this.messages.slice();
    this.ledger.merge(m, list);
    this.messages = ThreadLedger.placedByPath(list, this.activePath);
  }

  private scheduleGapResync(id: string): void {
    if (this.resyncTimer >= 0) {
      return;
    }
    this.resyncTimer = setTimeout(() => {
      this.resyncTimer = -1;
      this.resync();
    }, 400);
  }

  private async resync(): Promise<void> {
    if (this.resyncInFlight || this.isDraft) {
      return;
    }
    const api = this.host.api();
    if (api === null) {
      return;
    }
    this.resyncInFlight = true;
    const ticket = this.ledger.beginFetch();
    try {
      const page = await api.threadPage(this.threadId, TAIL_PAGE, null, 0);
      this.applyPage(page, ticket.seq, ticket.requestedAt);
      this.host.bump();
    } catch (err) {
      // The next event or reconnect will try again.
    }
    this.resyncInFlight = false;
  }
}

function objArrAtLocal(o: JObj, key: string): JObj[] {
  const out: JObj[] = [];
  const v = o[key];
  if (Array.isArray(v)) {
    const arr = v as Object[];
    for (let i = 0; i < arr.length; i++) {
      const j = asObj(arr[i]);
      if (j !== null) {
        out.push(j);
      }
    }
  }
  return out;
}
