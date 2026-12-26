// Copy helpers and the delta accumulator — port of android-native
// chat/DeltaAccumulator.kt. ArkTS has no object spread, so every field of a
// part or a message is copied explicitly.

import { JObj, asObj, boolOr, mergeObj, numAt, objAt, strAt } from '../common/Json';
import { cloneJson } from '../common/Json';
import {
  ChatMessage, Part, PartKind, partFrom, stripMarkersInValue
} from './Models';

export function copyPart(p: Part): Part {
  return {
    index: p.index, kind: p.kind, type: p.type, text: p.text, state: p.state, mediaType: p.mediaType,
    url: p.url, filename: p.filename, toolName: p.toolName, toolCallId: p.toolCallId, input: p.input,
    output: p.output, errorText: p.errorText, hasStreamingOutput: p.hasStreamingOutput, stdout: p.stdout,
    stderr: p.stderr, reasoningDurationMs: p.reasoningDurationMs, raw: p.raw,
  };
}

export function copyMessage(m: ChatMessage): ChatMessage {
  const parts: Part[] = [];
  for (let i = 0; i < m.parts.length; i++) {
    parts.push(copyPart(m.parts[i]));
  }
  return {
    id: m.id, threadId: m.threadId, role: m.role, parts: parts,
    metadata: cloneJson(m.metadata) as JObj, createdAt: m.createdAt,
  };
}

export function withParts(m: ChatMessage, parts: Part[]): ChatMessage {
  return { id: m.id, threadId: m.threadId, role: m.role, parts: parts, metadata: m.metadata, createdAt: m.createdAt };
}

export function withMetadata(m: ChatMessage, metadata: JObj): ChatMessage {
  return { id: m.id, threadId: m.threadId, role: m.role, parts: m.parts, metadata: metadata, createdAt: m.createdAt };
}

export function withSlot(m: ChatMessage, slot: string | null): ChatMessage {
  if (slot === null || slot.length === 0) {
    return m;
  }
  return withMetadata(m, mergeObj(m.metadata, { 'slotId': slot }));
}

// ---------------------------------------------------------------------------
// Deltas

export interface MessageDelta {
  type: string;
  seq: number;
  streamEpoch: string | null;
  explicitPartIndex: number | null;
  json: JObj;
}

export function deltaFrom(json: JObj): MessageDelta | null {
  const type = strAt(json, 'type');
  if (type === null) {
    return null;
  }
  const epochRaw = strAt(json, 'streamEpoch');
  const epoch = epochRaw !== null && epochRaw.length > 0 ? epochRaw : null;
  return {
    type: type,
    seq: numAt(json, 'seq') ?? 0,
    streamEpoch: epoch,
    explicitPartIndex: numAt(json, 'partIndex'),
    json: json,
  };
}

const TERMINAL_STATES: string[] = ['output-available', 'output-error', 'output-denied'];
const MAX_STREAMING_TAIL = 100000;
const MAX_PENDING_DELTAS = 512;

export function isTerminalState(state: string | null): boolean {
  return state !== null && TERMINAL_STATES.includes(state);
}

/** A snapshot older than the stream would put a finished tool back to running. */
export function stateRegresses(from: string | null, to: string | null): boolean {
  return isTerminalState(from) && !isTerminalState(to);
}

export interface StreamWatermark {
  epoch: string | null;
  seq: number;
  hasSeq: boolean;
}

export function watermarkOf(m: ChatMessage): StreamWatermark {
  const e = strAt(m.metadata, 'streamEpoch');
  const epoch = e !== null && e.length > 0 ? e : null;
  const rawSeq = numAt(m.metadata, 'streamSeq');
  if (rawSeq !== null && rawSeq >= 0) {
    return { epoch: epoch, seq: rawSeq, hasSeq: true };
  }
  return { epoch: epoch, seq: 0, hasSeq: false };
}

function isOutOfBand(d: MessageDelta): boolean {
  if (d.type === 'tool_output_streaming') {
    return true;
  }
  if (d.type === 'part_update' && d.explicitPartIndex === -1) {
    const call = strAt(d.json, 'toolCallId');
    return call !== null && call.length > 0;
  }
  return false;
}

function tailText(s: string): string {
  return s.length > MAX_STREAMING_TAIL ? s.substring(s.length - MAX_STREAMING_TAIL) : s;
}

function mergeAcpFlags(part: Part, source: JObj): Part {
  const parent = strAt(source, 'parentToolCallId');
  const patch: JObj = {};
  let any = false;
  const existingParent = strAt(part.raw, 'parentToolCallId');
  if ((existingParent === null || existingParent.length === 0) && parent !== null && parent.length > 0) {
    patch['parentToolCallId'] = parent;
    any = true;
  }
  if (boolOr(part.raw, 'asyncAgentLaunched', false) !== true && boolOr(source, 'asyncAgentLaunched', false) === true) {
    patch['asyncAgentLaunched'] = true;
    any = true;
  }
  if (!any) {
    return part;
  }
  const next = copyPart(part);
  next.raw = mergeObj(part.raw, patch);
  return next;
}

/** Applies message_delta batches in seq order, buffering gaps, and keeps the
 * streamed message ahead of the lagging DB snapshots message_updated carries. */
export class DeltaAccumulator {
  message: ChatMessage;
  epoch: string | null = null;
  lastSeq: number = 0;
  private seeded: boolean = false;
  private pending: Map<number, MessageDelta> = new Map<number, MessageDelta>();
  private orphanStreaming: Map<string, MessageDelta[]> = new Map<string, MessageDelta[]>();
  private parts: Part[] = [];

  constructor(message: ChatMessage) {
    this.message = message;
    for (let i = 0; i < message.parts.length; i++) {
      this.parts.push(copyPart(message.parts[i]));
    }
    const wm = watermarkOf(message);
    this.epoch = wm.epoch;
    this.lastSeq = wm.seq;
    this.seeded = wm.hasSeq;
  }

  private commit(): void {
    this.message = withParts(this.message, this.parts.slice());
  }

  hasGap(): boolean {
    return this.pending.size > 0;
  }

  isStalled(): boolean {
    return this.pending.size >= 20;
  }

  apply(deltas: MessageDelta[]): boolean {
    const sorted = deltas.slice().sort((a: MessageDelta, b: MessageDelta) => a.seq - b.seq);
    let changed = false;
    for (let i = 0; i < sorted.length; i++) {
      const d = sorted[i];
      if (isOutOfBand(d)) {
        if (d.streamEpoch !== null && this.epoch !== null && d.streamEpoch !== this.epoch) {
          continue;
        }
        changed = this.applyOne(d) || changed;
        continue;
      }
      if (d.streamEpoch !== null) {
        if (this.epoch === null) {
          this.epoch = d.streamEpoch;
        } else if (d.streamEpoch !== this.epoch) {
          continue;
        }
      }
      const started = this.lastSeq > 0 || this.seeded;
      if (started && d.seq <= this.lastSeq) {
        continue;
      }
      if (started && d.seq > this.lastSeq + 1) {
        if (!this.pending.has(d.seq) && this.pending.size < MAX_PENDING_DELTAS) {
          this.pending.set(d.seq, d);
        }
        continue;
      }
      changed = this.applyOne(d) || changed;
      this.lastSeq = d.seq;
      if (this.drainPending()) {
        changed = true;
      }
    }
    if (changed) {
      this.commit();
    }
    return changed;
  }

  /** Whether [deltas] only add words to the answer (not thinking / tools). */
  onlyWords(deltas: MessageDelta[]): boolean {
    for (let i = 0; i < deltas.length; i++) {
      const d = deltas[i];
      if (d.type !== 'text_append') {
        return false;
      }
      const idx = numAt(d.json, 'partIndex') ?? -1;
      if (idx < 0 || idx >= this.parts.length || this.parts[idx].kind !== PartKind.Text) {
        return false;
      }
    }
    return true;
  }

  private drainPending(): boolean {
    let changed = false;
    while (true) {
      const next = this.pending.get(this.lastSeq + 1);
      if (next === undefined) {
        break;
      }
      this.pending.delete(this.lastSeq + 1);
      changed = this.applyOne(next) || changed;
      this.lastSeq = next.seq;
    }
    return changed;
  }

  private resolveIndex(d: MessageDelta): number {
    const explicit = numAt(d.json, 'partIndex');
    if (explicit !== null && explicit >= 0 && explicit < this.parts.length) {
      return explicit;
    }
    const callId = strAt(d.json, 'toolCallId');
    if (callId === null || callId.length === 0) {
      return -1;
    }
    for (let i = 0; i < this.parts.length; i++) {
      if (this.parts[i].toolCallId === callId) {
        return i;
      }
    }
    return -1;
  }

  private applyOne(d: MessageDelta): boolean {
    if (d.type === 'text_append') {
      const idx = numAt(d.json, 'partIndex') ?? -1;
      if (idx < 0 || idx >= this.parts.length) {
        return false;
      }
      const p = this.parts[idx];
      if (p.kind !== PartKind.Text && p.kind !== PartKind.Reasoning) {
        return false;
      }
      const next = copyPart(p);
      next.text = p.text + (strAt(d.json, 'text') ?? '');
      next.state = 'streaming';
      this.parts[idx] = next;
      return true;
    }
    if (d.type === 'text_done') {
      const idx = this.resolveIndex(d);
      if (idx < 0) {
        return false;
      }
      const next = copyPart(this.parts[idx]);
      next.state = 'done';
      this.parts[idx] = next;
      return true;
    }
    if (d.type === 'part_add') {
      const pj = objAt(d.json, 'part');
      if (pj === null) {
        return false;
      }
      const p = partFrom(pj, this.parts.length);
      const callId = p.toolCallId;
      if (callId !== null && callId.length > 0) {
        for (let i = 0; i < this.parts.length; i++) {
          if (this.parts[i].toolCallId === callId) {
            return false;
          }
        }
      }
      const explicit = d.explicitPartIndex;
      if (explicit !== null && explicit >= 0 && explicit < this.parts.length) {
        return false;
      }
      this.parts.push(p);
      if (callId !== null && callId.length > 0) {
        const orphans = this.orphanStreaming.get(callId);
        if (orphans !== undefined) {
          this.orphanStreaming.delete(callId);
          for (let i = 0; i < orphans.length; i++) {
            this.applyOne(orphans[i]);
          }
        }
      }
      return true;
    }
    if (d.type === 'part_update') {
      const idx = this.resolveIndex(d);
      if (idx < 0) {
        return false;
      }
      const updates = objAt(d.json, 'updates');
      if (updates === null) {
        return false;
      }
      const old = this.parts[idx];
      const merged = mergeObj(old.raw, updates);
      const p = partFrom(merged, idx);
      if (updates['input'] === undefined) {
        p.input = old.input;
      }
      if (updates['output'] === undefined) {
        p.output = old.output;
      }
      if (updates['state'] === undefined) {
        p.state = old.state;
      }
      if (updates['errorText'] === undefined) {
        p.errorText = old.errorText;
      }
      p.hasStreamingOutput = old.hasStreamingOutput;
      p.stdout = old.stdout;
      p.stderr = old.stderr;
      this.parts[idx] = p;
      return true;
    }
    if (d.type === 'tool_input_append') {
      const idx = this.resolveIndex(d);
      if (idx < 0) {
        return false;
      }
      const key = strAt(d.json, 'inputKey');
      if (key === null) {
        return false;
      }
      const text = strAt(d.json, 'text') ?? '';
      const obj: JObj = mergeObj(asObj(this.parts[idx].input), {});
      const prev = obj[key];
      const prevStr = typeof prev === 'string' ? prev as string : '';
      obj[key] = prevStr + text;
      const next = copyPart(this.parts[idx]);
      next.input = obj;
      this.parts[idx] = next;
      return true;
    }
    if (d.type === 'tool_output_set') {
      const idx = this.resolveIndex(d);
      if (idx < 0) {
        return false;
      }
      let p = copyPart(this.parts[idx]);
      if (d.json['output'] !== undefined) {
        p.output = stripMarkersInValue(d.json['output']);
      }
      const st = strAt(d.json, 'state');
      if (st !== null) {
        p.state = st;
      }
      const et = strAt(d.json, 'errorText');
      if (et !== null) {
        p.errorText = et;
      }
      const input = asObj(d.json['input']);
      if (input !== null) {
        p.input = asObj(mergeObj(asObj(p.input), input));
      }
      p = mergeAcpFlags(p, d.json);
      this.parts[idx] = p;
      return true;
    }
    if (d.type === 'tool_output_streaming') {
      const stream = objAt(d.json, 'stream');
      if (stream === null) {
        return false;
      }
      const idx = this.resolveIndex(d);
      if (idx < 0) {
        const callId = strAt(d.json, 'toolCallId');
        if (callId !== null && callId.length > 0) {
          const list = this.orphanStreaming.get(callId);
          if (list === undefined) {
            this.orphanStreaming.set(callId, [d]);
          } else {
            list.push(d);
          }
        }
        return false;
      }
      const p = copyPart(this.parts[idx]);
      p.hasStreamingOutput = true;
      const out = strAt(stream, 'stdout');
      if (out !== null) {
        p.stdout = tailText(p.stdout + out);
      }
      const err = strAt(stream, 'stderr');
      if (err !== null) {
        p.stderr = tailText(p.stderr + err);
      }
      this.parts[idx] = p;
      return true;
    }
    if (d.type === 'metadata_update') {
      const meta = objAt(d.json, 'metadata');
      if (meta === null) {
        return false;
      }
      this.message = withMetadata(this.message, mergeObj(this.message.metadata, meta));
      return true;
    }
    return false;
  }

  /** A streaming row whose message_added never came; its buffered deltas wait behind a gap. */
  adopt(early: MessageDelta[], row: ChatMessage): void {
    const wm = watermarkOf(row);
    if (wm.hasSeq || wm.epoch !== null) {
      this.reconcile(row, true);
      this.apply(early);
      return;
    }
    for (let i = 0; i < early.length; i++) {
      const d = early[i];
      if (!isOutOfBand(d) && !this.pending.has(d.seq) && this.pending.size < MAX_PENDING_DELTAS) {
        this.pending.set(d.seq, d);
      }
    }
    this.reconcile(row, true);
  }

  private mergeMetadataAndTools(snapshot: ChatMessage, appendTrailing: boolean): void {
    const snapMeta = snapshot.metadata;
    let rawMeta: JObj = snapMeta;
    if (snapMeta['streamEpoch'] !== undefined || snapMeta['streamSeq'] !== undefined) {
      rawMeta = {};
      const keys = Object.keys(snapMeta);
      for (let i = 0; i < keys.length; i++) {
        if (keys[i] !== 'streamEpoch' && keys[i] !== 'streamSeq') {
          rawMeta[keys[i]] = snapMeta[keys[i]];
        }
      }
    }
    this.message = withMetadata(this.message, mergeObj(this.message.metadata, rawMeta));
    for (let s = 0; s < snapshot.parts.length; s++) {
      const sp = snapshot.parts[s];
      if (sp.kind !== PartKind.Tool || sp.toolCallId === null) {
        continue;
      }
      let idx = -1;
      for (let i = 0; i < this.parts.length; i++) {
        if (this.parts[i].toolCallId === sp.toolCallId) {
          idx = i;
          break;
        }
      }
      if (idx < 0) {
        continue;
      }
      const p = copyPart(this.parts[idx]);
      if (p.state !== sp.state && !stateRegresses(p.state, sp.state)) {
        p.state = sp.state;
        p.output = sp.output;
        p.errorText = sp.errorText;
      }
      p.input = asObj(mergeObj(asObj(p.input), asObj(sp.input)));
      this.parts[idx] = mergeAcpFlags(p, sp.raw);
    }
    if (appendTrailing && snapshot.parts.length > this.parts.length) {
      for (let i = this.parts.length; i < snapshot.parts.length; i++) {
        const sp = copyPart(snapshot.parts[i]);
        sp.index = this.parts.length;
        this.parts.push(sp);
      }
    }
    this.commit();
  }

  private replacePreservingLiveTools(snapshot: ChatMessage): void {
    const next: Part[] = [];
    for (let s = 0; s < snapshot.parts.length; s++) {
      const np = copyPart(snapshot.parts[s]);
      let old: Part | null = null;
      if (np.toolCallId !== null) {
        for (let i = 0; i < this.parts.length; i++) {
          if (this.parts[i].toolCallId !== null && this.parts[i].toolCallId === np.toolCallId) {
            old = this.parts[i];
            break;
          }
        }
      }
      if (old === null) {
        next.push(np);
      } else if (stateRegresses(old.state, np.state)) {
        np.state = old.state;
        np.output = old.output;
        np.errorText = old.errorText;
        np.hasStreamingOutput = old.hasStreamingOutput;
        np.stdout = old.stdout;
        np.stderr = old.stderr;
        next.push(mergeAcpFlags(np, old.raw));
      } else {
        np.hasStreamingOutput = old.hasStreamingOutput;
        np.stdout = old.stdout;
        np.stderr = old.stderr;
        next.push(mergeAcpFlags(np, old.raw));
      }
    }
    this.parts = next;
    this.message = withParts(snapshot, this.parts.slice());
  }

  /** message_updated / message_sync / fetched snapshot reconciliation. */
  reconcile(snapshot: ChatMessage, authoritative: boolean): void {
    const wm = watermarkOf(snapshot);
    const snapEpoch = wm.epoch;
    const snapSeq = wm.seq;
    if (snapEpoch !== null && this.epoch !== null && snapEpoch !== this.epoch) {
      this.epoch = snapEpoch;
      this.lastSeq = snapSeq;
      this.seeded = wm.hasSeq;
      this.pending.clear();
      this.orphanStreaming.clear();
      this.parts = [];
      for (let i = 0; i < snapshot.parts.length; i++) {
        this.parts.push(copyPart(snapshot.parts[i]));
      }
      this.message = withParts(snapshot, this.parts.slice());
      return;
    }
    if (wm.hasSeq && (snapSeq > 0 || snapEpoch !== null)) {
      if (this.epoch === null) {
        this.epoch = snapEpoch;
      }
      this.seeded = true;
      const curEpoch = this.epoch;
      if (curEpoch !== null) {
        const drop: number[] = [];
        this.pending.forEach((d: MessageDelta, k: number) => {
          if (d.streamEpoch !== null && d.streamEpoch !== curEpoch) {
            drop.push(k);
          }
        });
        for (let i = 0; i < drop.length; i++) {
          this.pending.delete(drop[i]);
        }
      }
      if (snapSeq < this.lastSeq) {
        this.mergeMetadataAndTools(snapshot, false);
        return;
      }
      this.replacePreservingLiveTools(snapshot);
      this.lastSeq = snapSeq;
      const stale: number[] = [];
      this.pending.forEach((d: MessageDelta, k: number) => {
        if (k <= snapSeq) {
          stale.push(k);
        }
      });
      for (let i = 0; i < stale.length; i++) {
        this.pending.delete(stale[i]);
      }
      if (this.drainPending()) {
        this.commit();
      }
      return;
    }
    if (this.epoch === null) {
      this.epoch = snapEpoch;
    }
    let accText = 0;
    for (let i = 0; i < this.parts.length; i++) {
      accText += this.parts[i].text.length;
    }
    let snapText = 0;
    for (let i = 0; i < snapshot.parts.length; i++) {
      snapText += snapshot.parts[i].text.length;
    }
    const ahead = this.lastSeq > 0 && accText >= snapText && this.parts.length >= snapshot.parts.length;
    if (ahead && !authoritative) {
      this.mergeMetadataAndTools(snapshot, true);
    } else {
      const finished: MessageDelta[] = [];
      if (authoritative && this.pending.size > 0) {
        let newest = 0;
        this.pending.forEach((d: MessageDelta, k: number) => {
          if (k > newest) {
            newest = k;
          }
          if (d.type === 'tool_output_set' && isTerminalState(strAt(d.json, 'state'))) {
            finished.push(d);
          }
        });
        if (newest > this.lastSeq) {
          this.lastSeq = newest;
        }
        finished.sort((a: MessageDelta, b: MessageDelta) => a.seq - b.seq);
        this.pending.clear();
      }
      this.replacePreservingLiveTools(snapshot);
      for (let i = 0; i < finished.length; i++) {
        const idx = this.resolveIndex(finished[i]);
        if (idx < 0) {
          continue;
        }
        if (this.parts[idx].kind === PartKind.Tool && !isTerminalState(this.parts[idx].state)) {
          this.applyOne(finished[i]);
        }
      }
      this.message = withParts(snapshot, this.parts.slice());
    }
  }
}
