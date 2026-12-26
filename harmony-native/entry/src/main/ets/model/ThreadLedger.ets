// Port of shared/lib/threadStateLedger.ts (via android-native
// chat/ThreadLedger.kt). The invariant: a snapshot may only remove a message
// it can prove is outdated (tombstoned, or fetched after the message's last
// live write). Everything else is merge-only.

import { strAt } from '../common/Json';
import {
  ChatMessage, isOptimistic, metaNum, metaStr, messageSlotId
} from './Models';
import { withSlot } from './ChatDelta';

export interface FetchTicket {
  seq: number;
  requestedAt: number;
}

export interface Reconciled {
  messages: ChatMessage[];
  dropped: string[];
}

export interface Applied {
  messages: ChatMessage[];
  activePath: string[];
  dropped: string[];
}

export class ThreadLedger {
  private liveWrites: Map<string, number> = new Map<string, number>();
  private tombstones: Map<string, number> = new Map<string, number>();
  private pathDropped: Map<string, number> = new Map<string, number>();
  private fetchSeq: number = 0;
  private appliedSeq: number = 0;

  markLiveWrite(id: string, now: number = Date.now()): void {
    this.liveWrites.set(id, now);
    this.pathDropped.delete(id);
    this.trim(this.liveWrites);
  }

  addTombstone(id: string, now: number = Date.now()): void {
    this.tombstones.set(id, now);
    this.trim(this.tombstones);
  }

  markPathDropped(id: string, now: number = Date.now()): void {
    this.pathDropped.set(id, now);
    this.trim(this.pathDropped);
  }

  isTombstoned(id: string): boolean {
    return this.tombstones.has(id);
  }

  lastLiveWrite(id: string): number | null {
    const v = this.liveWrites.get(id);
    return v === undefined ? null : v;
  }

  private trim(map: Map<string, number>): void {
    if (map.size <= 1000) {
      return;
    }
    const entries: Array<[string, number]> = [];
    map.forEach((v: number, k: string) => {
      entries.push([k, v]);
    });
    entries.sort((a: [string, number], b: [string, number]) => a[1] - b[1]);
    const drop = map.size - 1000;
    for (let i = 0; i < drop; i++) {
      map.delete(entries[i][0]);
    }
  }

  /** Merge a live message into the list; same precedence as mergeMessageIntoThread(). */
  merge(incoming: ChatMessage, list: ChatMessage[]): void {
    let m = incoming;
    const keepSlot = (i: number): void => {
      if (metaStr(m, 'slotId') === null) {
        m = withSlot(m, metaStr(list[i], 'slotId'));
      }
    };
    let i = list.findIndex((x: ChatMessage) => x.id === m.id);
    if (i >= 0) {
      keepSlot(i);
      list[i] = m;
      return;
    }
    const opt = metaStr(m, 'optimisticId');
    if (opt !== null && opt.length > 0) {
      i = list.findIndex((x: ChatMessage) => x.id === opt && isOptimistic(x));
      if (i >= 0) {
        keepSlot(i);
        list[i] = m;
        return;
      }
    }
    const depth = metaNum(m, 'depth');
    if (depth !== null) {
      i = list.findIndex((x: ChatMessage) => isOptimistic(x) && metaNum(x, 'depth') === depth && x.role === m.role);
      if (i >= 0) {
        keepSlot(i);
        list[i] = m;
        return;
      }
    }
    const slot = metaStr(m, 'slotId');
    if (slot !== null && slot.length > 0) {
      i = list.findIndex((x: ChatMessage) => messageSlotId(x) === slot && x.id !== m.id);
      if (i >= 0) {
        for (let k = i; k < list.length; k++) {
          this.markPathDropped(list[k].id);
        }
        list.splice(i, list.length - i);
        list.push(m);
        return;
      }
    }
    list.push(m);
  }

  beginFetch(now: number = Date.now()): FetchTicket {
    this.fetchSeq += 1;
    return { seq: this.fetchSeq, requestedAt: now };
  }

  /** Fold a landed fetch into [prev], the live list. Null when it is stale. */
  applyFetch(ticket: FetchTicket, prev: ChatMessage[], snapshot: ChatMessage[], snapshotPath: string[],
    livePath: string[]): Applied | null {
    if (ticket.seq <= this.appliedSeq) {
      return null;
    }
    this.appliedSeq = ticket.seq;
    const r = this.reconcile(prev, snapshot, ticket.requestedAt);
    if (snapshotPath.length === 0) {
      return { messages: r.messages, activePath: snapshotPath, dropped: r.dropped };
    }
    const known: Set<string> = new Set<string>();
    for (let i = 0; i < snapshotPath.length; i++) {
      known.add(snapshotPath[i]);
    }
    const ids: Set<string> = new Set<string>();
    for (let i = 0; i < r.messages.length; i++) {
      ids.add(r.messages[i].id);
    }
    const live: Set<string> = new Set<string>();
    for (let i = 0; i < livePath.length; i++) {
      const id = livePath[i];
      if (!known.has(id) && ids.has(id)) {
        live.add(id);
      }
    }
    const path = ThreadLedger.withLiveIds(snapshotPath, livePath, live);
    return {
      messages: ThreadLedger.orderedKeepingExtras(r.messages, path),
      activePath: path,
      dropped: r.dropped,
    };
  }

  /** Whether a fetch requested at [requestedAt] may stand in for [id]'s content. */
  snapshotIsCurrent(id: string, requestedAt: number): boolean {
    const w = this.liveWrites.get(id);
    return w === undefined || w <= requestedAt;
  }

  /** Reconcile a server snapshot requested at [requestedAt] against the live list. */
  reconcile(prev: ChatMessage[] | null, snapshot: ChatMessage[], requestedAt: number): Reconciled {
    if (prev === null) {
      const out: ChatMessage[] = [];
      for (let i = 0; i < snapshot.length; i++) {
        if (!this.isTombstoned(snapshot[i].id)) {
          out.push(snapshot[i]);
        }
      }
      return { messages: out, dropped: [] };
    }
    const prevById: Map<string, ChatMessage> = new Map<string, ChatMessage>();
    for (let i = 0; i < prev.length; i++) {
      prevById.set(prev[i].id, prev[i]);
    }
    const base: ChatMessage[] = [];
    for (let i = 0; i < snapshot.length; i++) {
      const s = snapshot[i];
      if (this.isTombstoned(s.id)) {
        continue;
      }
      const live = prevById.get(s.id);
      if (live !== undefined) {
        const written = this.liveWrites.get(s.id);
        let chosen = written !== undefined && written > requestedAt ? live : s;
        const slot = metaStr(live, 'slotId');
        if (slot !== null && slot.length > 0) {
          chosen = withSlot(chosen, slot);
        }
        base.push(chosen);
      } else {
        base.push(s);
      }
    }
    const dropped: string[] = [];
    const baseIds: Set<string> = new Set<string>();
    const baseOptimistic: Set<string> = new Set<string>();
    const baseSlots: Set<string> = new Set<string>();
    for (let i = 0; i < base.length; i++) {
      baseIds.add(base[i].id);
      const opt = metaStr(base[i], 'optimisticId');
      if (opt !== null) {
        baseOptimistic.add(opt);
      }
      baseSlots.add(messageSlotId(base[i]));
    }
    for (let k = 0; k < prev.length; k++) {
      const p = prev[k];
      if (baseIds.has(p.id) || this.isTombstoned(p.id)) {
        continue;
      }
      if (isOptimistic(p)) {
        if (baseOptimistic.has(p.id) || baseSlots.has(messageSlotId(p))) {
          continue;
        }
        this.mergeHeld(p, k, prev, base);
        continue;
      }
      const written = this.liveWrites.get(p.id);
      if (written !== undefined && written > requestedAt) {
        this.mergeHeld(p, k, prev, base);
      } else {
        dropped.push(p.id);
        this.markPathDropped(p.id);
      }
    }
    return { messages: base, dropped: dropped };
  }

  /** [merge] for prev[k], a message the list already held that a snapshot lacks:
   * it goes back where it was (before the next row still in the list), not at the end. */
  private mergeHeld(m: ChatMessage, k: number, prev: ChatMessage[], list: ChatMessage[]): void {
    const n = list.length;
    this.merge(m, list);
    if (list.length !== n + 1 || list[list.length - 1].id !== m.id) {
      return;
    }
    for (let a = k + 1; a < prev.length; a++) {
      const after = prev[a];
      let at = -1;
      for (let i = 0; i < list.length - 1; i++) {
        if (list[i].id === after.id || (isOptimistic(after) && metaStr(list[i], 'optimisticId') === after.id)) {
          at = i;
          break;
        }
      }
      if (at >= 0) {
        const last = list.pop() as ChatMessage;
        list.splice(at, 0, last);
        return;
      }
    }
  }

  /** The server's active path orders the messages on it; the rest follow in arrival order. */
  static orderedByPath(list: ChatMessage[], path: string[]): ChatMessage[] {
    if (path.length === 0 || list.length < 2) {
      return list;
    }
    const rank: Map<string, number> = new Map<string, number>();
    for (let i = 0; i < path.length; i++) {
      if (!rank.has(path[i])) {
        rank.set(path[i], i);
      }
    }
    const onPath: ChatMessage[] = [];
    const extras: ChatMessage[] = [];
    for (let i = 0; i < list.length; i++) {
      if (rank.has(list[i].id)) {
        onPath.push(list[i]);
      } else {
        extras.push(list[i]);
      }
    }
    onPath.sort((a: ChatMessage, b: ChatMessage) => (rank.get(a.id) ?? 0) - (rank.get(b.id) ?? 0));
    const ordered = onPath.concat(extras);
    let same = true;
    for (let i = 0; i < list.length; i++) {
      if (ordered[i].id !== list[i].id) {
        same = false;
        break;
      }
    }
    return same ? list : ordered;
  }

  /** [path] with the [live] ids the snapshot is too old to know, each where [livePath] had it. */
  static withLiveIds(path: string[], livePath: string[], live: Set<string>): string[] {
    if (live.size === 0) {
      return path;
    }
    const out = path.slice();
    for (let k = 0; k < livePath.length; k++) {
      const id = livePath[k];
      if (!live.has(id)) {
        continue;
      }
      let next: string | null = null;
      for (let j = k + 1; j < livePath.length; j++) {
        if (out.includes(livePath[j])) {
          next = livePath[j];
          break;
        }
      }
      const at = next === null ? out.length : out.indexOf(next);
      out.splice(at, 0, id);
    }
    return out;
  }

  /** [orderedByPath], with rows the path does not list kept before the row that followed them. */
  static orderedKeepingExtras(list: ChatMessage[], path: string[]): ChatMessage[] {
    const ordered = ThreadLedger.orderedByPath(list, path);
    if (ordered === list) {
      return list;
    }
    const rank: Set<string> = new Set<string>();
    for (let i = 0; i < path.length; i++) {
      rank.add(path[i]);
    }
    const out: ChatMessage[] = [];
    for (let i = 0; i < ordered.length; i++) {
      if (rank.has(ordered[i].id)) {
        out.push(ordered[i]);
      }
    }
    for (let i = 0; i < list.length; i++) {
      const m = list[i];
      if (rank.has(m.id)) {
        continue;
      }
      let next: string | null = null;
      for (let j = i + 1; j < list.length; j++) {
        if (rank.has(list[j].id)) {
          next = list[j].id;
          break;
        }
      }
      let at = -1;
      if (next !== null) {
        for (let k = 0; k < out.length; k++) {
          if (out[k].id === next) {
            at = k;
            break;
          }
        }
      }
      if (at < 0) {
        out.push(m);
      } else {
        out.splice(at, 0, m);
      }
    }
    return out;
  }

  /** A live row just added at the end: moved up to where the active path puts it, if older. */
  static placedByPath(list: ChatMessage[], path: string[]): ChatMessage[] {
    if (path.length === 0 || list.length < 2) {
      return list;
    }
    const last = list[list.length - 1];
    const r = path.indexOf(last.id);
    if (r < 0) {
      return list;
    }
    const rank: Map<string, number> = new Map<string, number>();
    for (let i = 0; i < path.length; i++) {
      if (!rank.has(path[i])) {
        rank.set(path[i], i);
      }
    }
    let at = -1;
    for (let i = 0; i < list.length - 1; i++) {
      const rr = rank.get(list[i].id);
      if (rr !== undefined && rr > r) {
        at = i;
        break;
      }
    }
    if (at < 0) {
      return list;
    }
    const out = list.slice();
    const moved = out.splice(out.length - 1, 1)[0];
    out.splice(at, 0, moved);
    return out;
  }
}

/** Row keys keyed by send identity (postmortem/364); unique even on repeats. */
export function rowKeys(messages: ChatMessage[]): string[] {
  const seen: Set<string> = new Set<string>();
  const out: string[] = [];
  for (let i = 0; i < messages.length; i++) {
    const m = messages[i];
    const opt = strAt(m.metadata, 'optimisticId');
    let k = opt !== null && opt.length > 0 ? opt : m.id;
    if (seen.has(k)) {
      k = m.id;
      if (seen.has(k)) {
        k = m.id + '#' + i.toString();
      }
    }
    seen.add(k);
    out.push(k);
  }
  return out;
}
