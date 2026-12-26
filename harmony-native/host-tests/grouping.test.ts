// Sidebar grouping rules: what is listable, section order, project filter,
// title search, archive and Recently Deleted lists.

import test from 'node:test';
import assert from 'node:assert/strict';
import { buildSections, archivedThreads, isListable, projectChoices } from '../entry/src/main/ets/state/ThreadGrouping';
import { threadFrom, workspaceFrom } from '../entry/src/main/ets/model/Models';

function thread(id: string, extra: Record<string, Object> = {}) {
  return threadFrom(Object.assign({ id: id, title: id, createdAt: '2026-12-26T01:00:00Z', updatedAt: '2026-12-26T01:00:00Z' }, extra))!;
}

const ws1 = workspaceFrom({ id: 'w1', name: 'Alma', path: '/code/alma', threadCount: 1 })!;
const ws2 = workspaceFrom({ id: 'w2', name: 'Website', path: '/code/site', threadCount: 1 })!;

const threads = [
  thread('loose-new', { updatedAt: '2026-12-26T03:00:00Z' }),
  thread('loose-old', { updatedAt: '2026-12-26T01:00:00Z' }),
  thread('p1-old', { workspaceId: 'w1', updatedAt: '2026-12-26T01:00:00Z' }),
  thread('p1-new', { workspaceId: 'w1', updatedAt: '2026-12-26T04:00:00Z' }),
  thread('p2-one', { workspaceId: 'w2', updatedAt: '2026-12-26T02:00:00Z' }),
  thread('archived', { workspaceId: 'w1', metadata: { gtdStatus: 'archived' } }),
  thread('hidden', { metadata: { botLane: 'Room lane' } }),
  thread('bg', { metadata: { personalRun: { kind: 'dispatch' } } }),
];

test('hidden, background and archived threads are not listed', () => {
  assert.equal(isListable(threads[0]), true);
  assert.equal(isListable(threads[5]), false); // archived
  assert.equal(isListable(threads[6]), false); // bot lane
  assert.equal(isListable(threads[7]), false); // background run
});

test('sections: loose chats first (newest first), then projects by latest activity', () => {
  const secs = buildSections(threads, [ws1, ws2], null, '');
  assert.deepEqual(secs.map((s) => s.key), ['loose', 'project:w1', 'project:w2']);
  assert.deepEqual(secs[0].threads.map((t) => t.id), ['loose-new', 'loose-old']);
  assert.deepEqual(secs[1].threads.map((t) => t.id), ['p1-new', 'p1-old']);
  assert.equal(secs[1].title, 'Alma');
  assert.deepEqual(secs[2].threads.map((t) => t.id), ['p2-one']);
});

test('project filter narrows to that project only', () => {
  const w1 = buildSections(threads, [ws1, ws2], 'w1', '');
  assert.deepEqual(w1.map((s) => s.key), ['project:w1']);
  assert.deepEqual(w1[0].threads.map((t) => t.id), ['p1-new', 'p1-old']);
  const loose = buildSections(threads, [ws1, ws2], '', '');
  assert.deepEqual(loose.map((s) => s.key), ['loose']);
});

test('search matches titles case-insensitively and keeps section structure', () => {
  const hit = buildSections(threads, [ws1, ws2], null, 'P1-');
  assert.deepEqual(hit.map((s) => s.key), ['project:w1']);
  assert.deepEqual(hit[0].threads.map((t) => t.id), ['p1-new', 'p1-old']);
  assert.deepEqual(buildSections(threads, [ws1, ws2], null, 'zzz'), []);
});

test('archived list holds only archived, non-hidden threads; project choices start with No project', () => {
  assert.deepEqual(archivedThreads(threads).map((t) => t.id), ['archived']);
  const choices = projectChoices([ws1, ws2]);
  assert.deepEqual(choices.map((c) => c.label), ['No project', 'Alma', 'Website']);
  assert.equal(choices[0].id, null);
});
