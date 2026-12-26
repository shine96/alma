// Equivalence tests for ThreadLedger — the rules of shared/lib/threadStateLedger.ts
// (postmortem/011 and postmortem/364): a snapshot may only remove a message it
// can prove is outdated; live writes win over older snapshots; tombstones
// never come back; row identity is the send identity.

import test from 'node:test';
import assert from 'node:assert/strict';
import { ThreadLedger, rowKeys } from '../entry/src/main/ets/model/ThreadLedger';
import { ids, msg, textMsg, textOf, textPart } from './helpers';

test('snapshot merge keeps a message live-written after the fetch was requested', () => {
  const ledger = new ThreadLedger();
  const m1 = textMsg('m1', 'user', 'hello');
  const m2 = textMsg('m2', 'assistant', 'wor');
  ledger.markLiveWrite('m2', 1000);
  const r = ledger.reconcile([m1, m2], [m1], 500);
  assert.deepEqual(ids(r.messages), ['m1', 'm2']);
  assert.deepEqual(r.dropped, []);
});

test('snapshot drops a missing message only when it was not written after the request', () => {
  const ledger = new ThreadLedger();
  const m1 = textMsg('m1', 'user', 'hello');
  const m2 = textMsg('m2', 'assistant', 'old reply');
  ledger.markLiveWrite('m2', 100);
  const r = ledger.reconcile([m1, m2], [m1], 500);
  assert.deepEqual(ids(r.messages), ['m1']);
  assert.deepEqual(r.dropped, ['m2']);
});

test('a tombstoned message never comes back from a snapshot', () => {
  const ledger = new ThreadLedger();
  const m1 = textMsg('m1', 'user', 'hello');
  const m2 = textMsg('m2', 'assistant', 'deleted');
  ledger.addTombstone('m2');
  const r = ledger.reconcile([m1], [m1, m2], 500);
  assert.deepEqual(ids(r.messages), ['m1']);
  assert.equal(ledger.isTombstoned('m2'), true);
});

test('a live-written message wins over the older snapshot content', () => {
  const ledger = new ThreadLedger();
  const live = textMsg('m1', 'assistant', 'streamed further');
  const stale = textMsg('m1', 'assistant', 'older');
  ledger.markLiveWrite('m1', 1000);
  const r = ledger.reconcile([live], [stale], 500);
  assert.equal(textOf(r.messages[0]), 'streamed further');
});

test('a fetch requested after the live write takes the snapshot content', () => {
  const ledger = new ThreadLedger();
  const old = textMsg('m1', 'assistant', 'partial');
  const fresh = textMsg('m1', 'assistant', 'complete answer');
  ledger.markLiveWrite('m1', 1000);
  const r = ledger.reconcile([old], [fresh], 2000);
  assert.equal(textOf(r.messages[0]), 'complete answer');
});

test('optimistic bubble is replaced by the server row carrying its optimisticId', () => {
  const ledger = new ThreadLedger();
  const opt = textMsg('optimistic-1', 'user', 'hi there');
  const server = msg('srv-1', 'user', [textPart('hi there')], { optimisticId: 'optimistic-1' });
  const r = ledger.reconcile([opt], [server], 500);
  assert.deepEqual(ids(r.messages), ['srv-1']);
  assert.deepEqual(r.dropped, []);
});

test('an optimistic bubble survives a snapshot that does not carry it (send still in flight)', () => {
  const ledger = new ThreadLedger();
  const opt = textMsg('optimistic-2', 'user', 'waiting');
  const other = textMsg('a1', 'assistant', 'older answer');
  const r = ledger.reconcile([opt], [other], 500);
  assert.deepEqual(ids(r.messages), ['a1', 'optimistic-2']);
});

test('a live-written row missing from the snapshot goes back to its old place, not the end', () => {
  const ledger = new ThreadLedger();
  // Live list: user message (live) followed by the reply streaming under it.
  const user = textMsg('u2', 'user', 'second question');
  const streaming = textMsg('a2', 'assistant', 'partial reply');
  ledger.markLiveWrite('u2', 1000);
  ledger.markLiveWrite('a2', 1000);
  const a1 = textMsg('a1', 'assistant', 'first answer');
  // The snapshot only knows the older turn and the streaming row.
  const r = ledger.reconcile([a1, user, streaming], [a1, streaming], 500);
  assert.deepEqual(ids(r.messages), ['a1', 'u2', 'a2']);
});

test('merge: a row with the same slotId replaces the tail from that slot on', () => {
  const ledger = new ThreadLedger();
  const m1 = textMsg('m1', 'user', 'q');
  const a1 = msg('a1', 'assistant', [textPart('v1')], { slotId: 'slot-1' });
  const a2 = msg('a2', 'assistant', [textPart('v2')], { slotId: 'slot-1' });
  const list = [m1, a1];
  ledger.merge(a2, list);
  assert.deepEqual(ids(list), ['m1', 'a2']);
});

test('merge: same id replaces in place; optimisticId replaces the optimistic row', () => {
  const ledger = new ThreadLedger();
  const list = [textMsg('m1', 'user', 'q'), textMsg('optimistic-5', 'user', 'new')];
  const echo = msg('srv-5', 'user', [textPart('new')], { optimisticId: 'optimistic-5' });
  ledger.merge(echo, list);
  assert.deepEqual(ids(list), ['m1', 'srv-5']);
  ledger.merge(textMsg('srv-5', 'user', 'edited', { optimisticId: 'optimistic-5' }), list);
  assert.deepEqual(ids(list), ['m1', 'srv-5']);
  assert.equal(textOf(list[1]), 'edited');
});

test('orderedByPath puts path rows in path order and leaves the rest at the end', () => {
  const a = textMsg('a', 'assistant', 'a');
  const b = textMsg('b', 'user', 'b');
  const extra = textMsg('x', 'user', 'pending');
  const out = ThreadLedger.orderedByPath([extra, b, a], ['a', 'b']);
  assert.deepEqual(ids(out), ['a', 'b', 'x']);
});

test('placedByPath moves a late-arriving older row above later rows only', () => {
  const a = textMsg('a', 'assistant', 'a');
  const b = textMsg('b', 'user', 'b');
  const late = textMsg('a0', 'assistant', 'older');
  const out = ThreadLedger.placedByPath([a, b, late], ['a0', 'a', 'b']);
  assert.deepEqual(ids(out), ['a0', 'a', 'b']);
});

test('withLiveIds inserts a live id right before the id that followed it on the live path', () => {
  const out = ThreadLedger.withLiveIds(['a', 'c'], ['a', 'b', 'c'], new Set(['b']));
  assert.deepEqual(out, ['a', 'b', 'c']);
});

test('orderedKeepingExtras keeps a sent message before the reply that followed it', () => {
  const u = textMsg('u', 'user', 'q');
  const a = textMsg('a', 'assistant', 'partial');
  const out = ThreadLedger.orderedKeepingExtras([u, a], ['a']);
  assert.deepEqual(ids(out), ['u', 'a']);
});

test('RowKeys: send identity is the optimisticId, unique even when two rows claim one send', () => {
  const opt = textMsg('optimistic-7', 'user', 'hi');
  const echo = msg('srv-7', 'user', [textPart('hi')], { optimisticId: 'optimistic-7' });
  assert.deepEqual(rowKeys([opt]), ['optimistic-7']);
  assert.deepEqual(rowKeys([echo]), ['optimistic-7']);
  const keys = rowKeys([opt, echo]);
  assert.equal(new Set(keys).size, 2);
  assert.equal(keys[0], 'optimistic-7');
  assert.equal(keys[1], 'srv-7');
});

test('fetch race: a fetch that started before one already applied is stale and changes nothing', () => {
  const ledger = new ThreadLedger();
  const t1 = ledger.beginFetch(100);
  const t2 = ledger.beginFetch(200);
  const m1 = textMsg('m1', 'user', 'newer');
  const m2 = textMsg('m1', 'user', 'older');
  const applied = ledger.applyFetch(t2, [], [m1], ['m1'], ['m1']);
  assert.notEqual(applied, null);
  assert.equal(textOf((applied as { messages: { parts: { text: string }[] }[] }).messages[0]), 'newer');
  const stale = ledger.applyFetch(t1, [m1], [m2], ['m1'], ['m1']);
  assert.equal(stale, null);
});

test('applyFetch keeps live path ids the snapshot is too old to know', () => {
  const ledger = new ThreadLedger();
  const t = ledger.beginFetch(1000);
  const a = textMsg('a', 'assistant', 'answer');
  const live = textMsg('live1', 'user', 'just sent');
  // The snapshot predates the optimistic/live row but the client already has it.
  const prev = [a, live];
  ledger.markLiveWrite('live1', 1500);
  const applied = ledger.applyFetch(t, prev, [a], ['a'], ['a', 'live1']);
  assert.notEqual(applied, null);
  const ap = applied as { messages: { id: string }[]; activePath: string[] };
  assert.deepEqual(ap.messages.map((m) => m.id), ['a', 'live1']);
  assert.deepEqual(ap.activePath, ['a', 'live1']);
});
