// QA-BUG-003: /api/threads?fields=list and /api/workspaces?includeWorktrees=true
// answer with a top-level JSON array. The client must parse that array (an
// object-only parser returns null for arrays, which left the sidebar on
// "Bad thread list payload" and workspaces permanently empty).

import test from 'node:test';
import assert from 'node:assert/strict';
import { HttpResponse } from '../entry/src/main/ets/service/Backend';
import { AlmaApi } from '../entry/src/main/ets/service/AlmaApi';

function resp(status: number, body: string, headers: Record<string, string> = {}): HttpResponse {
  return { status: status, headers: headers, body: body };
}

interface Call {
  method: string;
  path: string;
}

// Minimal DirectBackend stand-in: replays scripted responses in order.
function fakeBackend(replies: HttpResponse[]): { backend: Object; calls: Call[] } {
  const calls: Call[] = [];
  let i = 0;
  const next = (method: string, path: string): HttpResponse => {
    calls.push({ method: method, path: path });
    const r = replies[i];
    i++;
    if (r === undefined) {
      throw new Error('unexpected request ' + method + ' ' + path);
    }
    return r;
  };
  const backend: Object = {
    request: async (method: string, path: string): Promise<HttpResponse> => next(method, path),
    get: async (path: string): Promise<HttpResponse> => next('GET', path),
    postJson: async (path: string): Promise<HttpResponse> => next('POST', path),
    putJson: async (path: string): Promise<HttpResponse> => next('PUT', path),
    delete: async (path: string): Promise<HttpResponse> => next('DELETE', path),
  };
  return { backend: backend, calls: calls };
}

const THREAD_A = { id: 't-a', title: 'Alpha', createdAt: '2026-12-26T01:00:00.000Z', updatedAt: '2026-12-26T03:00:00.000Z' };
const THREAD_B = { id: 't-b', title: 'Beta', createdAt: '2026-12-26T01:00:00.000Z', updatedAt: '2026-12-26T02:00:00.000Z' };

test('threads(): parses a top-level JSON array', async () => {
  const f = fakeBackend([resp(200, JSON.stringify([THREAD_A, THREAD_B]), { etag: 'e1' })]);
  const api = new AlmaApi(f.backend as never);
  const list = await api.threads();
  assert.deepEqual(list.map((t) => t.id), ['t-a', 't-b']);
  assert.equal(f.calls.length, 1);
  assert.equal(api.listing?.etag, 'e1');
});

test('threads(): an empty array is a valid empty list, not an error', async () => {
  const f = fakeBackend([resp(200, '[]', { etag: 'e0' })]);
  const api = new AlmaApi(f.backend as never);
  const list = await api.threads();
  assert.equal(list.length, 0);
  assert.equal(f.calls.length, 1);
});

test('threads(): revalidating with a held ETag still applies an object delta', async () => {
  const f = fakeBackend([
    resp(200, JSON.stringify([THREAD_A]), { etag: 'e1' }),
    resp(200, JSON.stringify({ count: 2, base: 'e1', gone: [], rows: [[1, THREAD_B]] }), { etag: 'e2' }),
  ]);
  const api = new AlmaApi(f.backend as never);
  const first = await api.threads();
  assert.deepEqual(first.map((t) => t.id), ['t-a']);
  const second = await api.threads();
  assert.deepEqual(second.map((t) => t.id), ['t-a', 't-b']);
  assert.equal(f.calls.length, 2);
});

test('threads(): falls back to a full fetch when the delta does not apply', async () => {
  const f = fakeBackend([
    resp(200, JSON.stringify([THREAD_A]), { etag: 'e1' }),
    resp(200, JSON.stringify({ count: 1, base: 'stale', gone: [], rows: [] }), { etag: 'e2' }),
    resp(200, JSON.stringify([THREAD_B]), { etag: 'e2' }),
  ]);
  const api = new AlmaApi(f.backend as never);
  await api.threads();
  const second = await api.threads();
  assert.deepEqual(second.map((t) => t.id), ['t-b']);
  assert.equal(f.calls.length, 3);
  assert.equal(f.calls[2].path, '/api/threads?fields=list');
});

test('workspaces(): parses a top-level JSON array (incl. worktree child)', async () => {
  const ws = [
    { id: 'w1', name: 'alma', path: '/d/code/alma', threadCount: 5 },
    { id: 'w2', name: 'alma-wt', path: '/d/code/alma-wt', threadCount: 2, isWorktree: true, parentWorkspaceId: 'w1' },
  ];
  const f = fakeBackend([resp(200, JSON.stringify(ws))]);
  const api = new AlmaApi(f.backend as never);
  const list = await api.workspaces();
  assert.deepEqual(list.map((w) => w.id), ['w1', 'w2']);
  assert.equal(list[0].threadCount, 5);
  assert.equal(list[1].isWorktree, true);
  assert.equal(list[1].parentWorkspaceId, 'w1');
});
