// Tool status rows (android-native chat/MessageRow.kt ToolStatusLine :2830-2865
// and ToolLine's status symbol :2588-2625): which symbol, label and tone a tool
// part shows in the collapsed row and the expanded detail.

import test from 'node:test';
import assert from 'node:assert/strict';
import { partFrom } from '../entry/src/main/ets/model/Models';
import { toolStatusOf, formatDuration } from '../entry/src/main/ets/common/ToolStatus';
import { JObj } from '../entry/src/main/ets/common/Json';

function toolPart(extra: JObj) {
  const row: JObj = { type: 'tool-bash', toolCallId: 'c1' };
  for (const k of Object.keys(extra)) row[k] = extra[k];
  return partFrom(row, 0);
}

test('output-error shows CircleXFill "Failed" in danger tone', () => {
  const s = toolStatusOf(toolPart({ state: 'output-error', errorText: 'boom' }));
  assert.equal(s.icon, 'CircleXFill');
  assert.equal(s.label, 'Failed');
  assert.equal(s.tone, 'danger');
  assert.equal(s.spinner, false);
});

test('output-available without a shell result shows CircleCheckFill "Done" (accent detail, muted row)', () => {
  const s = toolStatusOf(toolPart({ state: 'output-available', output: { content: 'hello' } }));
  assert.equal(s.icon, 'CircleCheckFill');
  assert.equal(s.label, 'Done');
  assert.equal(s.tone, 'accent');
  assert.equal(s.headerTone, 'muted');
  assert.equal(s.spinner, false);
});

test('shell exit 0 is Done with the run time', () => {
  const s = toolStatusOf(toolPart({ state: 'output-available', output: { stdout: 'ok', stderr: '', exitCode: 0, durationMs: 1200 } }));
  assert.equal(s.icon, 'CircleCheckFill');
  assert.equal(s.label, 'Done');
  assert.equal(s.duration, '1.2 s');
});

test('shell exit code != 0 shows CircleAlertFill "Exit N" in warn tone', () => {
  const s = toolStatusOf(toolPart({ state: 'output-available', output: { stdout: '', stderr: 'no such file', exitCode: 2, durationMs: 345 } }));
  assert.equal(s.icon, 'CircleAlertFill');
  assert.equal(s.label, 'Exit 2');
  assert.equal(s.tone, 'warn');
  assert.equal(s.duration, '345 ms');
});

test('shell timedOut shows CircleAlertFill "Timed out"', () => {
  const s = toolStatusOf(toolPart({ state: 'output-available', output: { stdout: '', stderr: '', timedOut: true } }));
  assert.equal(s.icon, 'CircleAlertFill');
  assert.equal(s.label, 'Timed out');
});

test('shell killed by a signal reads "Killed by <signal>"', () => {
  const s = toolStatusOf(toolPart({ state: 'output-available', output: { stdout: '', stderr: '', signal: 'SIGKILL' } }));
  assert.equal(s.icon, 'CircleAlertFill');
  assert.equal(s.label, 'Killed by SIGKILL');
});

test('a background shell still running shows Clock "Running" (no duration)', () => {
  const s = toolStatusOf(toolPart({ state: 'output-available', output: { stdout: 'ticks', stderr: '', running: true, durationMs: 9999 } }));
  assert.equal(s.icon, 'Clock');
  assert.equal(s.label, 'Running');
  assert.equal(s.duration, '');
});

test('approval-requested shows HandFill "Waiting for approval" in warn tone', () => {
  const s = toolStatusOf(toolPart({ state: 'approval-requested' }));
  assert.equal(s.icon, 'HandFill');
  assert.equal(s.label, 'Waiting for approval');
  assert.equal(s.tone, 'warn');
});

test('a streaming tool part shows the spinner with "Running"', () => {
  const s = toolStatusOf(toolPart({ state: 'input-streaming' }));
  assert.equal(s.spinner, true);
  assert.equal(s.icon, '');
  assert.equal(s.label, 'Running');
});

test('duration from startedAt/finishedAt when durationMs is absent', () => {
  const s = toolStatusOf(toolPart({ state: 'output-available', output: { stdout: 'x', stderr: '', exitCode: 0, startedAt: '2026-12-26T02:00:00.000Z', finishedAt: '2026-12-26T02:00:02.500Z' } }));
  assert.equal(s.duration, '2.5 s');
});

test('formatDuration: sub-second in ms, seconds with one decimal, empty for null', () => {
  assert.equal(formatDuration(345), '345 ms');
  assert.equal(formatDuration(1200), '1.2 s');
  assert.equal(formatDuration(1000), '1.0 s');
  assert.equal(formatDuration(null), '');
});
