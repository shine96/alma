import { JObj } from '../entry/src/main/ets/common/Json';
import { ChatMessage, messageFrom } from '../entry/src/main/ets/model/Models';

/** Builds a ChatMessage through the real wire parser (messageFrom). */
export function msg(id: string, role: string, parts: JObj[], meta: JObj = {}, threadId: string = 't1'): ChatMessage {
  const row: JObj = {
    id: id,
    threadId: threadId,
    message: { role: role, parts: parts },
    metadata: meta,
    createdAt: '2026-12-26T02:00:00.000Z',
  };
  const m = messageFrom(row);
  if (m === null) {
    throw new Error('bad message fixture ' + id);
  }
  return m;
}

export function textPart(text: string): JObj {
  return { type: 'text', text: text };
}

export function textMsg(id: string, role: string, text: string, meta: JObj = {}): ChatMessage {
  return msg(id, role, [textPart(text)], meta);
}

export function ids(list: ChatMessage[]): string[] {
  return list.map((m) => m.id);
}

export function textOf(m: ChatMessage): string {
  return m.parts.filter((p) => p.kind === 0).map((p) => p.text).join('');
}
