// PairingLink / server URL parsing and the wire-model decoders
// (threadFrom / modelFrom / messageFrom) — the parts of the Android client's
// pairing/PairingLink.kt and chat/Models.kt the phone shares with the computer.

import test from 'node:test';
import assert from 'node:assert/strict';
import { JObj } from '../entry/src/main/ets/common/Json';
import { normalizeServerUrl, parsePairingLink } from '../entry/src/main/ets/service/Backend';
import { displayTitle } from '../entry/src/main/ets/common/Util';
import {
  ModelInfo, listingWith, modelFrom, threadFrom, workspaceFrom
} from '../entry/src/main/ets/model/Models';

test('parses a plaintext direct pairing link', () => {
  const link = parsePairingLink('alma://connect?u=http%3A%2F%2F192.168.1.5%3A23001');
  assert.notEqual(link, null);
  assert.equal(link?.url, 'http://192.168.1.5:23001');
  assert.equal(link?.e2e, false);
});

test('parses an encrypted relay link (u, k, e2e=1)', () => {
  const link = parsePairingLink('alma://connect?u=https%3A%2F%2Frelay.alma.now&k=s3cr%2Bt&e2e=1');
  assert.notEqual(link, null);
  assert.equal(link?.url, 'https://relay.alma.now');
  assert.equal(link?.e2e, true);
  assert.equal(link?.code, 's3cr+t');
});

test('e2e without a code is not treated as encrypted', () => {
  const link = parsePairingLink('alma://connect?u=https%3A%2F%2Frelay.alma.now&e2e=1');
  assert.equal(link?.e2e, false);
});

test('rejects other routes, other schemes and non-http targets', () => {
  assert.equal(parsePairingLink('alma://settings?u=http%3A%2F%2Fhost'), null);
  assert.equal(parsePairingLink('https://alma.now/connect?u=http%3A%2F%2Fhost'), null);
  assert.equal(parsePairingLink('alma://connect?u=ftp%3A%2F%2Fhost'), null);
  assert.equal(parsePairingLink('alma://connect'), null);
  assert.equal(parsePairingLink(''), null);
});

test('normalizeServerUrl: bare host:port → http URL, trailing slash trimmed', () => {
  assert.equal(normalizeServerUrl('192.168.1.5:23001'), 'http://192.168.1.5:23001');
  assert.equal(normalizeServerUrl('  http://192.168.1.5:23001/  '), 'http://192.168.1.5:23001');
  assert.equal(normalizeServerUrl('https://alma.example.com///'), 'https://alma.example.com');
  assert.equal(normalizeServerUrl(''), null);
  assert.equal(normalizeServerUrl('ftp://host'), 'http://ftp://host');
});

test('normalizeServerUrl accepts a direct pairing link but refuses an e2e one', () => {
  assert.equal(normalizeServerUrl('alma://connect?u=http%3A%2F%2F10.0.0.2%3A23001'), 'http://10.0.0.2:23001');
  assert.equal(normalizeServerUrl('alma://connect?u=https%3A%2F%2Frelay.alma.now&k=abc&e2e=1'), null);
});

test('displayTitle: blank and the "New Chat" sentinel read "New chat"', () => {
  assert.equal(displayTitle(''), 'New chat');
  assert.equal(displayTitle('   '), 'New chat');
  assert.equal(displayTitle('New Chat'), 'New chat');
  assert.equal(displayTitle(' Fix the build '), 'Fix the build');
});

test('threadFrom decodes flags, archive status, metadata and hides nothing it should not', () => {
  const j: JObj = {
    id: 't1', title: 'Plan', model: 'openai:gpt-5', isGenerating: true, workspaceId: 'w1',
    createdAt: '2026-12-26T01:00:00.000Z', updatedAt: '2026-12-26T02:00:00.000Z',
    metadata: { gtdStatus: 'archived', activePath: ['m1', 'm2'], labelIds: ['l1'], titleByUser: true },
  };
  const t = threadFrom(j);
  assert.notEqual(t, null);
  assert.equal(t?.id, 't1');
  assert.equal(t?.isGenerating, true);
  assert.equal(t?.isArchived, true);
  assert.deepEqual(t?.activePath, ['m1', 'm2']);
  assert.equal(t?.isHidden, false);
  assert.equal(t?.titleByUser, true);
  assert.equal(threadFrom({ title: 'no id' }), null);
});

test('threadFrom marks botLane / teamChannel / personalRun threads', () => {
  const lane = threadFrom({ id: 't2', metadata: { botLane: 'Room lane' } });
  assert.equal(lane?.isHidden, true);
  const team = threadFrom({ id: 't3', metadata: { teamChannel: true } });
  assert.equal(team?.isHidden, true);
  const run = threadFrom({ id: 't4', metadata: { personalRun: { kind: 'dispatch' } } });
  assert.equal(run?.isBackgroundRun, true);
});

test('thread list delta applies removed and replaced rows, rejecting a foreign base', () => {
  const listing = {
    etag: 'e1',
    threads: ['a', 'b', 'c', 'd'].map((id) => threadFrom({ id: id, title: id })!),
  };
  // drop "b" (base index 1); insert c2 and e at output positions 1 and 2
  const delta: JObj = {
    base: 'e1', count: 5, gone: [1], rows: [[1, { id: 'c2', title: 'c2' }], [2, { id: 'e', title: 'e' }]],
  };
  const next = listingWith(listing, delta, 'e2');
  assert.notEqual(next, null);
  assert.deepEqual(next?.threads.map((t) => t.id), ['a', 'c2', 'e', 'c', 'd']);
  assert.equal(next?.etag, 'e2');
  assert.equal(listingWith(listing, delta, 'e2') !== null, true);
  // wrong base etag: not a difference from this list
  const wrongBase: JObj = { base: 'other', count: 4, gone: [], rows: [] };
  assert.equal(listingWith(listing, wrongBase, 'e2'), null);
});

test('modelFrom: id, capabilities, fast tiers and ACP models', () => {
  const m = modelFrom({
    providerId: 'anthropic', providerName: 'Anthropic', id: 'claude-sonnet-4-5', name: 'Claude Sonnet 4.5',
    capabilities: { reasoning: true, vision: true, reasoningLevels: ['low', 'high'], serviceTiers: ['priority', 'standard'] },
  }) as ModelInfo | null;
  assert.notEqual(m, null);
  assert.equal(m?.id, 'anthropic:claude-sonnet-4-5');
  assert.equal(m?.reasoning, true);
  assert.equal(m?.vision, true);
  assert.equal(m?.fast, true);
  assert.deepEqual(m?.reasoningLevels, ['low', 'high']);
  assert.equal(m?.agent, false);

  const acp = modelFrom({
    providerId: 'codex', id: 'gpt-5-codex', name: '', providerType: 'acp',
    capabilities: { acpFastMode: true, acpUltrafast: true },
  });
  assert.equal(acp?.agent, true);
  assert.equal(acp?.fast, true);
  assert.equal(acp?.ultrafast, true);
  assert.equal(modelFrom({ providerId: 'x' }), null);
});

test('workspaceFrom: displayName falls back to the folder base name', () => {
  const w = workspaceFrom({ id: 'w1', name: 'acme/web', path: '/Users/me/code/acme/web', threadCount: 3 });
  assert.equal(w?.displayName, 'web');
  const plain = workspaceFrom({ id: 'w2', name: 'Alma', path: '/Users/me/code/alma' });
  assert.equal(plain?.displayName, 'Alma');
});
