// C3 send failure rules: a failed send keeps its bubble marked "Not sent",
// Retry leaves exactly one message for that text, Undo drops it, and the row
// key changes when the bubble turns failed so the list redraws.

import test from 'node:test';
import assert from 'node:assert/strict';
import { ThreadModel, ThreadHost } from '../entry/src/main/ets/state/ThreadModel';
import { ThreadSocket } from '../entry/src/main/ets/service/ThreadSocket';

function hostStub(): ThreadHost {
  return {
    api: () => null,
    socket: () => null,
    defaultModel: () => 'test-model',
    defaultReasoningEffort: () => null,
    defaultFastMode: () => null,
    modelsList: () => [],
    bump: () => {},
    onDraftAdopted: () => {},
    onUnreadable: () => {},
  } as ThreadHost;
}

test('failed send keeps one bubble marked Not sent; retry replaces it with exactly one', async () => {
  const model = new ThreadModel('t1', null, hostStub());
  await model.send('hello');
  assert.equal(model.messages.length, 1);
  const failedId = model.messages[0].id;
  assert.equal(model.isFailed(failedId), true);
  assert.equal(model.failedSends.length, 1);
  assert.equal(model.isGenerating, false);

  await model.retrySend(failedId);
  assert.equal(model.messages.length, 1); // 重发只产生一条
  assert.equal(model.failedSends.length, 1);
  assert.notEqual(model.messages[0].id, failedId);
  assert.equal(model.isFailed(model.messages[0].id), true);
  assert.equal(model.failedSends[0].text, 'hello');
});

test('undo removes the failed bubble and clears the banner', async () => {
  const model = new ThreadModel('t1', null, hostStub());
  await model.send('bye');
  const id = model.messages[0].id;
  model.undoFailed(id);
  assert.equal(model.messages.length, 0);
  assert.equal(model.failedSends.length, 0);
  assert.equal(model.lastError, null);
});

test('row keys change when a bubble turns failed so the list redraws', async () => {
  const model = new ThreadModel('t1', null, hostStub());
  await model.send('hi');
  assert.ok(model.keys()[0].endsWith('!F'));
  model.undoFailed(model.messages[0].id);
  assert.equal(model.keys().length, 0);
});

// QA-BUG-005: the optimistic bubble is `optimistic-<uuid>` (so isOptimistic() is
// true) and the server's confirmed user message — which comes back carrying
// metadata.optimisticId — replaces it instead of being appended next to it.
function okHost(onSend: (optimisticId: string | null) => void): ThreadHost {
  const socket = {
    generate: async (r: { optimisticId: string | null }) => {
      onSend(r.optimisticId);
      return 1;
    },
    stopGeneration: async () => 1
  };
  const host = hostStub();
  host.socket = () => socket as unknown as ThreadSocket;
  return host;
}

test('optimistic bubble uses the optimistic- id prefix (QA-BUG-005)', async () => {
  let sent: string | null = null;
  const model = new ThreadModel('t1', null, okHost((id) => { sent = id; }));
  await model.send('hello');
  assert.equal(model.messages.length, 1);
  assert.ok(model.messages[0].id.startsWith('optimistic-'), 'bubble id: ' + model.messages[0].id);
  assert.equal(sent, model.messages[0].id); // the server is told the same id
});

test('confirmed user message merges into the optimistic bubble — one bubble (QA-BUG-005)', async () => {
  let sent: string | null = null;
  const model = new ThreadModel('t1', null, okHost((id) => { sent = id; }));
  await model.send('hello-from-tablet');
  assert.equal(model.messages.length, 1);

  // message_added: the user message as the server stores it (new id, same optimisticId).
  model.handleEvent({
    type: 'message_added',
    timestamp: Date.now(),
    data: {
      'id': 'srv-user-1',
      'threadId': 't1',
      'createdAt': new Date().toISOString(),
      'message': { 'role': 'user', 'parts': [{ 'type': 'text', 'text': 'hello-from-tablet' }] },
      'metadata': { 'optimisticId': sent }
    }
  });
  assert.equal(model.messages.length, 1);
  assert.equal(model.messages[0].id, 'srv-user-1');

  // The assistant reply streams in as its own row: exactly two bubbles.
  model.handleEvent({
    type: 'message_added',
    timestamp: Date.now(),
    data: {
      'id': 'srv-assistant-1',
      'threadId': 't1',
      'createdAt': new Date().toISOString(),
      'message': { 'role': 'assistant', 'parts': [{ 'type': 'text', 'text': '' }] },
      'metadata': {}
    }
  });
  assert.deepEqual(model.messages.map((m) => m.id), ['srv-user-1', 'srv-assistant-1']);
});
