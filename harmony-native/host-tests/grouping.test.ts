// Sidebar grouping rules: what is listable, section order, project filter,
// title search, archive and Recently Deleted lists.

import test from 'node:test';
import assert from 'node:assert/strict';
import { buildSections, archivedThreads, isListable, projectChoices, sortThreads, paletteItems, paletteMove, sectionRenderKey, threadRenderKey } from '../entry/src/main/ets/state/ThreadGrouping';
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

test('sort: Pinned puts starred chats first then newest; Recent is newest-first only', () => {
  const fav = thread('fav', { isFavorited: true, updatedAt: '2026-12-26T01:00:00Z' });
  const fresh = thread('fresh', { updatedAt: '2026-12-26T05:00:00Z' });
  const mid = thread('mid', { updatedAt: '2026-12-26T03:00:00Z' });
  assert.deepEqual(sortThreads([fresh, mid, fav], 'pinned').map((t) => t.id), ['fav', 'fresh', 'mid']);
  assert.deepEqual(sortThreads([fresh, mid, fav], 'recent').map((t) => t.id), ['fresh', 'mid', 'fav']);
});

test('buildSections honours the sort and searches project names too', () => {
  const a = thread('a', { workspaceId: 'w1', updatedAt: '2026-12-26T01:00:00Z' });
  const fav = thread('fav', { workspaceId: 'w1', isFavorited: true, updatedAt: '2026-12-26T00:00:00Z' });
  const pinned = buildSections([a, fav], [ws1], null, '', 'pinned');
  assert.deepEqual(pinned[0].threads.map((t) => t.id), ['fav', 'a']);
  const recent = buildSections([a, fav], [ws1], null, '', 'recent');
  assert.deepEqual(recent[0].threads.map((t) => t.id), ['a', 'fav']);
  const byProject = buildSections(threads, [ws1, ws2], null, 'website');
  assert.deepEqual(byProject.map((s) => s.key), ['project:w2']);
});

test('child workspaces roll up to their root project', () => {
  const child = workspaceFrom({ id: 'w1-child', name: 'worktree', path: '/code/alma-wt', threadCount: 1, parentWorkspaceId: 'w1' })!;
  const t = thread('wt', { workspaceId: 'w1-child', updatedAt: '2026-12-26T01:00:00Z' });
  const secs = buildSections([t], [ws1, child], null, '');
  assert.deepEqual(secs.map((s) => s.key), ['project:w1']);
  assert.deepEqual(secs[0].threads.map((x) => x.id), ['wt']);
  assert.deepEqual(buildSections([t], [ws1, child], 'w1', '').map((s) => s.key), ['project:w1']);
  assert.deepEqual(buildSections([t], [ws1, child], '', '').map((s) => s.key), ['loose']);
  assert.deepEqual(buildSections([t], [ws1, child], '', '')[0].threads, []);
});

test('palette: New Chat plus up to nine recent chats, or matching chats when typing', () => {
  const rows = paletteItems(threads, '');
  assert.equal(rows[0].id, 'new');
  assert.equal(rows[0].thread, null);
  assert.equal(rows.length, 1 + 5); // 5 listable threads
  assert.deepEqual(rows.slice(1).map((r) => r.shortcut), [1, 2, 3, 4, 5]);
  assert.equal(rows[1].id, 'p1-new'); // newest first
  const hit = paletteItems(threads, 'p1-');
  assert.deepEqual(hit.map((r) => r.id), ['p1-new', 'p1-old']);
  assert.equal(paletteItems(threads, 'zzz').length, 0);
  const newHit = paletteItems(threads, 'new');
  assert.equal(newHit[0].id, 'new');
});

test('paletteMove wraps around and handles an empty list', () => {
  assert.equal(paletteMove(0, 1, 3), 1);
  assert.equal(paletteMove(2, 1, 3), 0);
  assert.equal(paletteMove(0, -1, 3), 2);
  assert.equal(paletteMove(0, 1, 0), 0);
});

test('render keys carry the order: toggling Pinned/Recent changes every section key (QA-BUG-004)', () => {
  const fav = thread('fav', { workspaceId: 'w1', isFavorited: true, updatedAt: '2026-12-26T00:00:00Z' });
  const newer = thread('newer', { workspaceId: 'w1', updatedAt: '2026-12-26T02:00:00Z' });
  const pinned = buildSections([fav, newer], [ws1], null, '', 'pinned');
  const recent = buildSections([fav, newer], [ws1], null, '', 'recent');
  assert.deepEqual(pinned[0].threads.map((t) => t.id), ['fav', 'newer']);
  assert.deepEqual(recent[0].threads.map((t) => t.id), ['newer', 'fav']);
  const kPinned = sectionRenderKey(pinned[0], false, 'pinned');
  const kRecent = sectionRenderKey(recent[0], false, 'recent');
  assert.notEqual(kPinned, kRecent); // ForEach rebuilds the section → list reorders at once
  // Same sort, same order, same collapse → same key (no needless rebuilds).
  assert.equal(kPinned, sectionRenderKey(pinned[0], false, 'pinned'));
  assert.notEqual(kPinned, sectionRenderKey(pinned[0], true, 'pinned'));
});

test('thread row keys include the row position so a reorder moves the rows (QA-BUG-004)', () => {
  const a = thread('a', { updatedAt: '2026-12-26T02:00:00Z' });
  const b = thread('b', { updatedAt: '2026-12-26T01:00:00Z' });
  assert.notEqual(threadRenderKey(a, 0), threadRenderKey(a, 1));
  assert.notEqual(threadRenderKey(a, 0), threadRenderKey(b, 0));
  const k = threadRenderKey(a, 0);
  assert.equal(k, '0:a');
  assert.equal(threadRenderKey({ ...a, isFavorited: true }, 0), '0:a*');
});
