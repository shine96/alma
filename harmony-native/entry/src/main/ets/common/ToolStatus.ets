// Tool status row: which symbol and label a tool part shows.
// Ported from android-native chat/MessageRow.kt — ToolStatusLine (:2830-2865)
// for the expanded detail row and ToolLine's trailing status symbol (:2588-2625).

import { Part } from '../model/Models';
import { JObj, asObj, boolOr, numAt, strAt } from './Json';

export interface ToolStatus {
  /** SymIcons name; empty while the spinner shows. */
  icon: string;
  label: string;
  /** Tone of the detail-row icon: danger / warn / accent / ok / muted. */
  tone: string;
  /** Tone of the collapsed row's symbol (MessageRow.kt:2588-2592). */
  headerTone: string;
  spinner: boolean;
  /** "" or "345 ms" / "1.2 s" (MessageRow.kt:2858-2861). */
  duration: string;
}

function isIso(s: string | null): number {
  if (s === null || s.length === 0) {
    return NaN;
  }
  return Date.parse(s);
}

/** shellDurationMs: output.durationMs, or finishedAt - startedAt (MessageRow.kt:2648-2653). */
function durationOf(o: JObj | null): number | null {
  if (o === null) {
    return null;
  }
  const d = numAt(o, 'durationMs');
  if (d !== null) {
    return d;
  }
  const a = isIso(strAt(o, 'startedAt'));
  const b = isIso(strAt(o, 'finishedAt'));
  if (isNaN(a) || isNaN(b)) {
    return null;
  }
  return b - a;
}

export function formatDuration(ms: number | null): string {
  if (ms === null || isNaN(ms) || ms < 0) {
    return '';
  }
  if (ms < 1000) {
    return String(Math.round(ms)) + ' ms';
  }
  return (ms / 1000).toFixed(1) + ' s';
}

export function toolStatusOf(part: Part): ToolStatus {
  const state = part.state !== null ? part.state : '';
  if (state === 'output-error' || state === 'error') {
    return { icon: 'CircleXFill', label: 'Failed', tone: 'danger', headerTone: 'danger', spinner: false, duration: '' };
  }
  if (state === 'approval-requested') {
    return { icon: 'HandFill', label: 'Waiting for approval', tone: 'warn', headerTone: 'warn', spinner: false, duration: '' };
  }
  if (state === 'output-available' || state === 'done') {
    const o = asObj(part.output);
    // shellResult (MessageRow.kt:2655-2673): an output carrying stdout / stderr is a shell run.
    const shell: boolean = o !== null && ((o['stdout'] !== undefined && o['stdout'] !== null) || (o['stderr'] !== undefined && o['stderr'] !== null));
    const dur = formatDuration(durationOf(o));
    if (shell && o !== null) {
      if (boolOr(o, 'running', false)) {
        return { icon: 'Clock', label: 'Running', tone: 'muted', headerTone: 'muted', spinner: false, duration: '' };
      }
      const timedOut = boolOr(o, 'timedOut', false);
      const code = numAt(o, 'exitCode');
      const signal = strAt(o, 'signal');
      const badCode = code !== null && code !== 0;
      const hasSignal = signal !== null && signal.length > 0;
      if (timedOut || badCode || hasSignal) {
        let label = 'Timed out';
        if (!timedOut) {
          label = badCode ? 'Exit ' + String(code) : 'Killed by ' + (signal !== null ? signal : '');
        }
        return { icon: 'CircleAlertFill', label: label, tone: 'warn', headerTone: 'warn', spinner: false, duration: dur };
      }
    }
    return { icon: 'CircleCheckFill', label: 'Done', tone: 'accent', headerTone: 'muted', spinner: false, duration: dur };
  }
  return { icon: '', label: 'Running', tone: 'muted', headerTone: 'muted', spinner: true, duration: '' };
}
