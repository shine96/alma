// Equivalence tests for DeltaAccumulator — port of src/lib/deltaAccumulator.ts
// via android-native chat/DeltaAccumulator.kt: seq ordering, gap buffering,
// streamEpoch isolation, tool parts and snapshot reconciliation.

import test from 'node:test';
import assert from 'node:assert/strict';
import { JObj } from '../entry/src/main/ets/common/Json';
import { DeltaAccumulator, MessageDelta, deltaFrom, watermarkOf } from '../entry/src/main/ets/model/ChatDelta';
import { PartKind } from '../entry/src/main/ets/model/Models';
import { msg, textMsg, textOf, textPart } from './helpers';

function d(json: JObj): MessageDelta {
  const out = deltaFrom(json);
  if (out === null) {
    throw new Error('bad delta fixture');
  }
  return out;
}

function append(seq: number, text: string, epoch: string = 'e1', partIndex: number = 0): MessageDelta {
  return d({ type: 'text_append', seq: seq, streamEpoch: epoch, partIndex: partIndex, text: text });
}

test('text_append applies in seq order and commits text', () => {
  const acc = new DeltaAccumulator(textMsg('a1', 'assistant', 'A', { streamEpoch: 'e1', streamSeq: 1 }));
  const changed = acc.apply([append(2, 'B'), append(3, 'C')]);
  assert.equal(changed, true);
  assert.equal(textOf(acc.message), 'ABC');
  assert.equal(acc.lastSeq, 3);
  assert.equal(acc.message.parts[0].state, 'streaming');
});

test('out-of-order deltas wait in pending and drain once the gap fills', () => {
  const acc = new DeltaAccumulator(textMsg('a1', 'assistant', 'A', { streamEpoch: 'e1', streamSeq: 1 }));
  acc.apply([append(3, 'C'), append(4, 'D')]);
  assert.equal(textOf(acc.message), 'A');
  assert.equal(acc.hasGap(), true);
  assert.equal(acc.lastSeq, 1);
  acc.apply([append(2, 'B')]);
  assert.equal(textOf(acc.message), 'ABCD');
  assert.equal(acc.hasGap(), false);
  assert.equal(acc.lastSeq, 4);
});

test('duplicate and already-applied seqs are ignored; another streamEpoch is ignored', () => {
  const acc = new DeltaAccumulator(textMsg('a1', 'assistant', 'A', { streamEpoch: 'e1', streamSeq: 1 }));
  acc.apply([append(2, 'B')]);
  acc.apply([append(2, 'B')]);
  acc.apply([append(1, 'X')]);
  acc.apply([append(3, 'OTHER', 'e2')]);
  assert.equal(textOf(acc.message), 'AB');
  assert.equal(acc.lastSeq, 2);
});

test('a message without watermark seeds from its first delta', () => {
  const acc = new DeltaAccumulator(textMsg('a1', 'assistant', '', {}));
  acc.apply([append(1, 'Hi', 'e9')]);
  acc.apply([append(2, '!', 'e9')]);
  assert.equal(textOf(acc.message), 'Hi!');
  assert.equal(acc.epoch, 'e9');
});

test('part_add + tool_input_append + tool_output_set + text_done build a tool part', () => {
  const acc = new DeltaAccumulator(msg('a1', 'assistant', [textPart('')], { streamEpoch: 'e1', streamSeq: 1 }));
  acc.apply([append(2, 'Let me look.', 'e1')]);
  acc.apply([d({
    type: 'part_add', seq: 3, streamEpoch: 'e1',
    part: { type: 'tool-bash', toolCallId: 'call-1', state: 'input-streaming', input: { command: '' } },
  })]);
  assert.equal(acc.message.parts.length, 2);
  const tool = acc.message.parts[1];
  assert.equal(tool.kind, PartKind.Tool);
  assert.equal(tool.toolName, 'bash');

  acc.apply([d({ type: 'tool_input_append', seq: 4, streamEpoch: 'e1', toolCallId: 'call-1', inputKey: 'command', text: 'ls -la' })]);
  const input = acc.message.parts[1].input as { command: string };
  assert.equal(input.command, 'ls -la');

  acc.apply([d({
    type: 'tool_output_set', seq: 5, streamEpoch: 'e1', toolCallId: 'call-1', state: 'output-available',
    output: { stdout: 'file.txt\n...[alma compacted 40000 chars — INCOMPLETE MODEL-VISIBLE OUTPUT; Full output saved to /tmp/x.log]...' },
  })]);
  const done = acc.message.parts[1];
  assert.equal(done.state, 'output-available');
  const outText = JSON.stringify(done.output);
  assert.equal(outText.includes('[alma compacted'), false, 'model-only marker must be stripped');
  assert.equal(outText.includes('…'), true);

  acc.apply([d({ type: 'text_done', seq: 6, streamEpoch: 'e1', partIndex: 0 })]);
  assert.equal(acc.message.parts[0].state, 'done');
  assert.equal(textOf(acc.message), 'Let me look.');
});

test('duplicate part_add for the same toolCallId is ignored', () => {
  const acc = new DeltaAccumulator(msg('a1', 'assistant', [], { streamEpoch: 'e1', streamSeq: 1 }));
  const part: JObj = { type: 'tool-bash', toolCallId: 'call-1', state: 'input-streaming', input: {} };
  acc.apply([d({ type: 'part_add', seq: 2, streamEpoch: 'e1', part: part })]);
  acc.apply([d({ type: 'part_add', seq: 3, streamEpoch: 'e1', part: part })]);
  assert.equal(acc.message.parts.length, 1);
});

test('tool_output_streaming appends stdout without needing a seq', () => {
  const acc = new DeltaAccumulator(msg('a1', 'assistant', [], { streamEpoch: 'e1', streamSeq: 1 }));
  acc.apply([d({ type: 'part_add', seq: 2, streamEpoch: 'e1', part: { type: 'tool-bash', toolCallId: 'call-1', state: 'input-available', input: {} } })]);
  acc.apply([d({ type: 'tool_output_streaming', seq: 0, streamEpoch: 'e1', toolCallId: 'call-1', stream: { stdout: 'line1\n' } })]);
  acc.apply([d({ type: 'tool_output_streaming', seq: 0, streamEpoch: 'e1', toolCallId: 'call-1', stream: { stdout: 'line2\n' } })]);
  const p = acc.message.parts[0];
  assert.equal(p.stdout, 'line1\nline2\n');
  assert.equal(p.hasStreamingOutput, true);
});

test('part_update patches only the given fields and keeps earlier input/output', () => {
  const acc = new DeltaAccumulator(msg('a1', 'assistant', [], { streamEpoch: 'e1', streamSeq: 1 }));
  acc.apply([d({ type: 'part_add', seq: 2, streamEpoch: 'e1', part: { type: 'tool-bash', toolCallId: 'c1', state: 'input-available', input: { command: 'pwd' } } })]);
  acc.apply([d({ type: 'part_update', seq: 3, streamEpoch: 'e1', partIndex: 0, updates: { state: 'output-available', output: 'aGk=' } })]);
  const p = acc.message.parts[0];
  assert.equal(p.state, 'output-available');
  assert.equal(p.output, 'aGk=');
  assert.equal((p.input as { command: string }).command, 'pwd');
});

test('metadata_update merges metadata (watermark moves forward)', () => {
  const acc = new DeltaAccumulator(msg('a1', 'assistant', [], { streamEpoch: 'e1', streamSeq: 1 }));
  acc.apply([append(2, 'x', 'e1'), d({ type: 'metadata_update', seq: 3, streamEpoch: 'e1', metadata: { streamSeq: 3, streamEpoch: 'e1', note: 'n' } })]);
  assert.equal(acc.message.metadata['note'], 'n');
  assert.equal(watermarkOf(acc.message).seq, 3);
});

test('reconcile: a stale snapshot does not roll back streamed text', () => {
  const acc = new DeltaAccumulator(textMsg('a1', 'assistant', 'A', { streamEpoch: 'e1', streamSeq: 1 }));
  acc.apply([append(2, 'B'), append(3, 'C')]);
  assert.equal(textOf(acc.message), 'ABC');
  // message_updated from the lagging DB: streamSeq 2, text only "AB".
  const stale = textMsg('a1', 'assistant', 'AB', { streamEpoch: 'e1', streamSeq: 2 });
  acc.reconcile(stale, false);
  assert.equal(textOf(acc.message), 'ABC');
  assert.equal(acc.lastSeq, 3);
});

test('reconcile: a newer snapshot is applied and pending deltas after it drain', () => {
  const acc = new DeltaAccumulator(textMsg('a1', 'assistant', 'A', { streamEpoch: 'e1', streamSeq: 1 }));
  acc.apply([append(4, 'D', 'e1')]); // waits behind gap at seq 3
  const snap = textMsg('a1', 'assistant', 'ABC', { streamEpoch: 'e1', streamSeq: 3 });
  acc.reconcile(snap, false);
  assert.equal(textOf(acc.message), 'ABCD');
  assert.equal(acc.lastSeq, 4);
  assert.equal(acc.hasGap(), false);
});

test('reconcile: a snapshot never puts a finished tool back to running', () => {
  const acc = new DeltaAccumulator(msg('a1', 'assistant', [], { streamEpoch: 'e1', streamSeq: 1 }));
  acc.apply([d({ type: 'part_add', seq: 2, streamEpoch: 'e1', part: { type: 'tool-bash', toolCallId: 'c1', state: 'input-available', input: {} } })]);
  acc.apply([d({ type: 'tool_output_set', seq: 3, streamEpoch: 'e1', toolCallId: 'c1', state: 'output-available', output: { ok: true } })]);
  // Snapshot at seq 2 still says input-available.
  const snap = msg('a1', 'assistant', [{ type: 'tool-bash', toolCallId: 'c1', state: 'input-available', input: {} }], { streamEpoch: 'e1', streamSeq: 2 });
  acc.reconcile(snap, false);
  assert.equal(acc.message.parts[0].state, 'output-available');
  assert.deepEqual(acc.message.parts[0].output, { ok: true });
});

test('reconcile with a new streamEpoch replaces the content (a retry started a new stream)', () => {
  const acc = new DeltaAccumulator(textMsg('a1', 'assistant', 'old text', { streamEpoch: 'e1', streamSeq: 5 }));
  const snap = textMsg('a1', 'assistant', 'new', { streamEpoch: 'e2', streamSeq: 1 });
  acc.reconcile(snap, true);
  assert.equal(textOf(acc.message), 'new');
  assert.equal(acc.epoch, 'e2');
  assert.equal(acc.lastSeq, 1);
  acc.apply([append(2, ' text', 'e2')]);
  assert.equal(textOf(acc.message), 'new text');
});

test('adopt: deltas buffered before the row arrived are applied once it does', () => {
  const row = textMsg('a1', 'assistant', '', {});
  const acc = new DeltaAccumulator(row);
  const early = [append(1, 'Hel', ''), append(2, 'lo', '')];
  acc.adopt(early, row);
  assert.equal(textOf(acc.message), 'Hello');
});

test('onlyWords is true only for text_append on a text part', () => {
  const acc = new DeltaAccumulator(textMsg('a1', 'assistant', 'A', { streamEpoch: 'e1', streamSeq: 1 }));
  assert.equal(acc.onlyWords([append(2, 'B')]), true);
  assert.equal(acc.onlyWords([d({ type: 'text_done', seq: 2, streamEpoch: 'e1', partIndex: 0 })]), false);
});

test('textPart fixture parses to one text part with streaming state unchanged', () => {
  const m = msg('u1', 'user', [textPart('hey')]);
  assert.equal(m.parts.length, 1);
  assert.equal(m.parts[0].kind, PartKind.Text);
  assert.equal(m.parts[0].state, null);
});
