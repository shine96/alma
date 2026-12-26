import { util } from '@kit.ArkTS';
import { JObj, strAt, numAt } from './Json';

/** A UUID v4 for optimistic message ids and idempotency keys. */
export function uuid(): string {
  return util.generateRandomUUID(true);
}

/** Date.now() as seconds-free millis — the only clock the client keeps. */
export function nowMs(): number {
  return Date.now();
}

/** Parse an ISO-8601 timestamp (or epoch millis number) to millis; 0 when unknown. */
export function parseTime(v: Object | null | undefined): number {
  if (v === null || v === undefined) {
    return 0;
  }
  if (typeof v === 'number') {
    return v as number;
  }
  if (typeof v === 'string') {
    const t = Date.parse(v as string);
    return isNaN(t) ? 0 : t;
  }
  return 0;
}

export function pad2(n: number): string {
  return n < 10 ? '0' + n.toString() : n.toString();
}

/** "14:05" today, "Dec 24" this year, "2025-12-24" otherwise. */
export function shortTime(ms: number): string {
  if (ms <= 0) {
    return '';
  }
  const d = new Date(ms);
  const now = new Date();
  const sameDay = d.getFullYear() === now.getFullYear() && d.getMonth() === now.getMonth() && d.getDate() === now.getDate();
  if (sameDay) {
    return pad2(d.getHours()) + ':' + pad2(d.getMinutes());
  }
  const months = ['Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun', 'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec'];
  if (d.getFullYear() === now.getFullYear()) {
    return months[d.getMonth()] + ' ' + d.getDate().toString();
  }
  return d.getFullYear().toString() + '-' + pad2(d.getMonth() + 1) + '-' + pad2(d.getDate());
}

export function fullTime(ms: number): string {
  if (ms <= 0) {
    return '';
  }
  const d = new Date(ms);
  return d.getFullYear().toString() + '-' + pad2(d.getMonth() + 1) + '-' + pad2(d.getDate()) + ' ' +
    pad2(d.getHours()) + ':' + pad2(d.getMinutes());
}

/** The local timezone name the server expects in `sentAtTimeZone` (best effort). */
export function localTimeZone(): string {
  try {
    const tz = Intl.DateTimeFormat().resolvedOptions().timeZone;
    if (tz && tz.length > 0) {
      return tz;
    }
  } catch (err) {
    // fall through
  }
  return 'UTC';
}

export function errorMessage(err: Object | null | undefined, fallback: string): string {
  if (err === null || err === undefined) {
    return fallback;
  }
  const o = err as JObj;
  const msg = strAt(o, 'message');
  if (msg !== null && msg.length > 0) {
    return msg;
  }
  const code = numAt(o, 'code');
  if (code !== null) {
    return fallback + ' (' + code.toString() + ')';
  }
  if (typeof err === 'string') {
    const s = err as string;
    return s.length > 0 ? s : fallback;
  }
  return fallback;
}

/** A display title for a thread row: a blank or sentinel title reads "New chat". */
export function displayTitle(title: string): string {
  const t = title.trim();
  if (t.length === 0 || t === 'New Chat') {
    return 'New chat';
  }
  return t;
}

/** Splits a model id "provider:model" into its two halves. */
export function splitModelId(id: string): string[] {
  const i = id.indexOf(':');
  if (i < 0) {
    return ['', id];
  }
  return [id.substring(0, i), id.substring(i + 1)];
}
