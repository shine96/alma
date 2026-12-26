// Wire models for threads and messages — port of android-native
// chat/Models.kt. Parts are decoded tolerantly from AI SDK v5 UIMessage JSON;
// unknown part types survive as PartKind.Other.

import {
  JObj, arrAt, asObj, boolAt, boolOr, mergeObj, numAt, objAt, objArrAt, strAt, strArrAt, strOr, cloneJson
} from '../common/Json';
import { parseTime } from '../common/Util';

// ---------------------------------------------------------------------------
// Tool output markers (chat/ToolOutputMarkers.kt)

const COMPACTED_DOTTED = new RegExp('\\n?\\.{3}\\[alma compacted\\b[^\\n]*?\\]\\.{3}\\n?', 'g');
const COMPACTED_BARE = new RegExp('\\.{0,3}\\[alma compacted\\b[^\\]\\n]*\\]\\.{0,3}', 'g');
const STORAGE_TRUNCATED = new RegExp('\\n*\\[TRUNCATED for storage:[^\\n]*\\]', 'g');

export function hasToolMarkers(text: string): boolean {
  return text.includes('[alma compacted') || text.includes('[TRUNCATED for storage:');
}

export function stripToolMarkers(text: string): string {
  if (!hasToolMarkers(text)) {
    return text;
  }
  return text
    .replace(COMPACTED_DOTTED, '\n…\n')
    .replace(COMPACTED_BARE, '…')
    .replace(STORAGE_TRUNCATED, '\n…');
}

export function stripMarkersInValue(v: Object | null | undefined): Object | null {
  if (v === null || v === undefined) {
    return null;
  }
  if (typeof v === 'string') {
    const s = v as string;
    return hasToolMarkers(s) ? stripToolMarkers(s) : s;
  }
  if (Array.isArray(v)) {
    const src = v as Object[];
    const out: (Object | null)[] = [];
    for (let i = 0; i < src.length; i++) {
      out.push(stripMarkersInValue(src[i]));
    }
    return out;
  }
  if (asObj(v) !== null) {
    const src = v as JObj;
    const out: JObj = {};
    const keys = Object.keys(src);
    for (let i = 0; i < keys.length; i++) {
      out[keys[i]] = stripMarkersInValue(src[keys[i]]);
    }
    return out;
  }
  return v;
}

// ---------------------------------------------------------------------------
// Threads

export interface ThreadGroup {
  id: string;
  name: string;
}

export interface ChatThread {
  id: string;
  title: string;
  model: string | null;
  reasoningEffort: string | null;
  /** The chat's own Fast (priority tier) choice; null: the model's default. */
  fastMode: boolean | null;
  isGenerating: boolean;
  isFavorited: boolean;
  workspaceId: string | null;
  artifactWorkspaceId: string | null;
  enableArtifacts: boolean;
  activePath: string[];
  createdAt: number;
  updatedAt: number;
  raw: JObj;
  // Derived from `raw`, computed once at decode time (chat/ChatThread.kt).
  isBackgroundRun: boolean;
  isHidden: boolean;
  botDmId: string | null;
  gtdStatus: string;
  isArchived: boolean;
  labelIds: string[];
  isFavoritePinned: boolean;
  titleByUser: boolean;
  readAt: number | null;
  threadGroup: ThreadGroup | null;
  leadParentId: string | null;
}

export function threadFrom(json: JObj | null): ChatThread | null {
  if (json === null) {
    return null;
  }
  const id = strAt(json, 'id');
  if (id === null || id.length === 0) {
    return null;
  }
  const created = parseTime(strAt(json, 'createdAt'));
  const updated = parseTime(strAt(json, 'updatedAt'));
  const meta = objAt(json, 'metadata');
  const gtd = strAt(meta, 'gtdStatus');
  const gtdStatus = gtd !== null && gtd.length > 0 ? gtd : 'inbox';
  const tgroup = objAt(meta, 'threadGroup');
  let threadGroup: ThreadGroup | null = null;
  if (tgroup !== null) {
    const gid = (strAt(tgroup, 'id') ?? '').trim();
    const gname = (strAt(tgroup, 'name') ?? '').trim();
    if (gid.length > 0 && gname.length > 0) {
      threadGroup = { id: gid, name: gname };
    }
  }
  const leadParent = (strAt(meta, 'leadParentId') ?? '').trim();
  const botDm = objAt(meta, 'botDm');
  const readAtRaw = numAt(meta, 'readAt');
  const raw: JObj = cloneJson(json) as JObj;
  return {
    id: id,
    title: strOr(json, 'title', ''),
    model: strAt(json, 'model'),
    reasoningEffort: strAt(json, 'reasoningEffort'),
    fastMode: boolAt(json, 'fastMode'),
    isGenerating: boolOr(json, 'isGenerating', false),
    isFavorited: boolOr(json, 'isFavorited', false),
    workspaceId: strAt(json, 'workspaceId'),
    artifactWorkspaceId: strAt(json, 'artifactWorkspaceId'),
    enableArtifacts: boolOr(json, 'enableArtifacts', false),
    activePath: strArrAt(meta, 'activePath'),
    createdAt: created > 0 ? created : Date.now(),
    updatedAt: updated > 0 ? updated : (created > 0 ? created : Date.now()),
    raw: raw,
    isBackgroundRun: meta !== null && meta['personalRun'] !== undefined && meta['personalRun'] !== null,
    isHidden: (meta !== null && meta['botLane'] !== undefined && meta['botLane'] !== null) ||
      (meta !== null && boolOr(meta, 'teamChannel', false)),
    botDmId: botDm !== null ? strAt(botDm, 'botId') : null,
    gtdStatus: gtdStatus,
    isArchived: gtdStatus === 'archived',
    labelIds: strArrAt(meta, 'labelIds'),
    isFavoritePinned: boolOr(json, 'isFavoritePinned', false),
    titleByUser: meta !== null && boolOr(meta, 'titleByUser', false),
    readAt: readAtRaw !== null ? readAtRaw : null,
    threadGroup: threadGroup,
    leadParentId: leadParent.length > 0 && leadParent !== id ? leadParent : null,
  };
}

/** A thread copy with its title changed. */
export function withTitle(t: ChatThread, title: string): ChatThread {
  return {
    id: t.id, title: title, model: t.model, reasoningEffort: t.reasoningEffort, fastMode: t.fastMode,
    isGenerating: t.isGenerating, isFavorited: t.isFavorited, workspaceId: t.workspaceId,
    artifactWorkspaceId: t.artifactWorkspaceId, enableArtifacts: t.enableArtifacts, activePath: t.activePath,
    createdAt: t.createdAt, updatedAt: t.updatedAt, raw: t.raw, isBackgroundRun: t.isBackgroundRun,
    isHidden: t.isHidden, botDmId: t.botDmId, gtdStatus: t.gtdStatus, isArchived: t.isArchived,
    labelIds: t.labelIds, isFavoritePinned: t.isFavoritePinned, titleByUser: t.titleByUser,
    readAt: t.readAt, threadGroup: t.threadGroup, leadParentId: t.leadParentId,
  };
}

export function withGenerating(t: ChatThread, on: boolean): ChatThread {
  return {
    id: t.id, title: t.title, model: t.model, reasoningEffort: t.reasoningEffort, fastMode: t.fastMode,
    isGenerating: on, isFavorited: t.isFavorited, workspaceId: t.workspaceId,
    artifactWorkspaceId: t.artifactWorkspaceId, enableArtifacts: t.enableArtifacts, activePath: t.activePath,
    createdAt: t.createdAt, updatedAt: t.updatedAt, raw: t.raw, isBackgroundRun: t.isBackgroundRun,
    isHidden: t.isHidden, botDmId: t.botDmId, gtdStatus: t.gtdStatus, isArchived: t.isArchived,
    labelIds: t.labelIds, isFavoritePinned: t.isFavoritePinned, titleByUser: t.titleByUser,
    readAt: t.readAt, threadGroup: t.threadGroup, leadParentId: t.leadParentId,
  };
}

export function withModel(t: ChatThread, model: string | null): ChatThread {
  return {
    id: t.id, title: t.title, model: model, reasoningEffort: t.reasoningEffort, fastMode: t.fastMode,
    isGenerating: t.isGenerating, isFavorited: t.isFavorited, workspaceId: t.workspaceId,
    artifactWorkspaceId: t.artifactWorkspaceId, enableArtifacts: t.enableArtifacts, activePath: t.activePath,
    createdAt: t.createdAt, updatedAt: t.updatedAt, raw: t.raw, isBackgroundRun: t.isBackgroundRun,
    isHidden: t.isHidden, botDmId: t.botDmId, gtdStatus: t.gtdStatus, isArchived: t.isArchived,
    labelIds: t.labelIds, isFavoritePinned: t.isFavoritePinned, titleByUser: t.titleByUser,
    readAt: t.readAt, threadGroup: t.threadGroup, leadParentId: t.leadParentId,
  };
}

export function withEffort(t: ChatThread, effort: string | null): ChatThread {
  return {
    id: t.id, title: t.title, model: t.model, reasoningEffort: effort, fastMode: t.fastMode,
    isGenerating: t.isGenerating, isFavorited: t.isFavorited, workspaceId: t.workspaceId,
    artifactWorkspaceId: t.artifactWorkspaceId, enableArtifacts: t.enableArtifacts, activePath: t.activePath,
    createdAt: t.createdAt, updatedAt: t.updatedAt, raw: t.raw, isBackgroundRun: t.isBackgroundRun,
    isHidden: t.isHidden, botDmId: t.botDmId, gtdStatus: t.gtdStatus, isArchived: t.isArchived,
    labelIds: t.labelIds, isFavoritePinned: t.isFavoritePinned, titleByUser: t.titleByUser,
    readAt: t.readAt, threadGroup: t.threadGroup, leadParentId: t.leadParentId,
  };
}

export function withWorkspace(t: ChatThread, workspaceId: string | null): ChatThread {
  return {
    id: t.id, title: t.title, model: t.model, reasoningEffort: t.reasoningEffort, fastMode: t.fastMode,
    isGenerating: t.isGenerating, isFavorited: t.isFavorited, workspaceId: workspaceId,
    artifactWorkspaceId: t.artifactWorkspaceId, enableArtifacts: t.enableArtifacts, activePath: t.activePath,
    createdAt: t.createdAt, updatedAt: t.updatedAt, raw: t.raw, isBackgroundRun: t.isBackgroundRun,
    isHidden: t.isHidden, botDmId: t.botDmId, gtdStatus: t.gtdStatus, isArchived: t.isArchived,
    labelIds: t.labelIds, isFavoritePinned: t.isFavoritePinned, titleByUser: t.titleByUser,
    readAt: t.readAt, threadGroup: t.threadGroup, leadParentId: t.leadParentId,
  };
}

/** A thread copy with `activePath` replaced (used after a fetch or a server event). */
export function withActivePath(t: ChatThread, path: string[]): ChatThread {
  const raw = cloneJson(t.raw) as JObj;
  const meta: JObj = mergeObj(objAt(raw, 'metadata'), {});
  meta['activePath'] = path;
  raw['metadata'] = meta;
  return {
    id: t.id, title: t.title, model: t.model, reasoningEffort: t.reasoningEffort, fastMode: t.fastMode,
    isGenerating: t.isGenerating, isFavorited: t.isFavorited, workspaceId: t.workspaceId,
    artifactWorkspaceId: t.artifactWorkspaceId, enableArtifacts: t.enableArtifacts, activePath: path,
    createdAt: t.createdAt, updatedAt: t.updatedAt, raw: raw, isBackgroundRun: t.isBackgroundRun,
    isHidden: t.isHidden, botDmId: t.botDmId, gtdStatus: t.gtdStatus, isArchived: t.isArchived,
    labelIds: t.labelIds, isFavoritePinned: t.isFavoritePinned, titleByUser: t.titleByUser,
    readAt: t.readAt, threadGroup: t.threadGroup, leadParentId: t.leadParentId,
  };
}

// ---------------------------------------------------------------------------
// Thread list with server deltas (threadshttp/listdelta.go)

export interface ThreadListing {
  etag: string | null;
  threads: ChatThread[];
}

export function listingFrom(json: Object | null, etag: string | null): ThreadListing | null {
  if (json === null) {
    return null;
  }
  if (!Array.isArray(json)) {
    return null;
  }
  const rows = json as Object[];
  const threads: ChatThread[] = [];
  for (let i = 0; i < rows.length; i++) {
    const t = threadFrom(asObj(rows[i]));
    if (t !== null) {
      threads.push(t);
    }
  }
  return { etag: threads.length === rows.length ? etag : null, threads: threads };
}

/**
 * This list with the server's difference applied: rows at `gone` dropped,
 * each of `rows` ([index, threadJson]) put at its index. Null when the delta
 * is not a difference from this list.
 */
export function listingWith(base: ThreadListing, delta: JObj, etag: string | null): ThreadListing | null {
  const count = numAt(delta, 'count');
  if (count === null || count < 0) {
    return null;
  }
  if (strAt(delta, 'base') !== base.etag) {
    return null;
  }
  const gone: number[] = [];
  const goneArr = arrAt(delta, 'gone');
  for (let i = 0; i < goneArr.length; i++) {
    const v: Object = goneArr[i];
    if (typeof v === 'number') {
      gone.push(v as number);
    } else {
      return null;
    }
  }
  const rows = arrAt(delta, 'rows');
  const out: ChatThread[] = [];
  let g = 0;
  let r = 0;
  const put = (): boolean => {
    while (r < rows.length) {
      const rowVal: Object = rows[r];
      if (!Array.isArray(rowVal)) {
        return false;
      }
      const row = rowVal as Object[];
      if (row.length < 2) {
        return false;
      }
      const at: Object = row[0];
      if (typeof at !== 'number' || (at as number) !== out.length) {
        break;
      }
      const t = threadFrom(asObj(row[1]));
      if (t === null) {
        return false;
      }
      out.push(t);
      r++;
    }
    return true;
  };
  for (let i = 0; i < base.threads.length; i++) {
    if (!put()) {
      return null;
    }
    if (g < gone.length && gone[g] === i) {
      g++;
    } else {
      out.push(base.threads[i]);
    }
  }
  if (!put() || g !== gone.length || r !== rows.length || out.length !== count) {
    return null;
  }
  return { etag: etag, threads: out };
}

// ---------------------------------------------------------------------------
// Workspaces (projects)

export interface Workspace {
  id: string;
  name: string;
  path: string;
  isTemporary: boolean;
  isSession: boolean;
  isWorktree: boolean;
  parentWorkspaceId: string | null;
  threadCount: number;
  displayName: string;
}

export function workspaceFrom(json: JObj | null): Workspace | null {
  if (json === null) {
    return null;
  }
  const id = strAt(json, 'id');
  if (id === null || id.length === 0) {
    return null;
  }
  const name = strOr(json, 'name', '');
  const path = strOr(json, 'path', '');
  const isSession = boolOr(json, 'isSession', false);
  let displayName = name;
  if (isSession || name.includes('/') || name.includes('\\')) {
    const parts = (path.length > 0 ? path : name).split(new RegExp('[/\\\\]'));
    let base = '';
    for (let i = parts.length - 1; i >= 0; i--) {
      if (parts[i].length > 0) {
        base = parts[i];
        break;
      }
    }
    displayName = base.length > 0 ? base : name;
  }
  return {
    id: id, name: name, path: path, isTemporary: boolOr(json, 'isTemporary', false), isSession: isSession,
    isWorktree: boolOr(json, 'isWorktree', false), parentWorkspaceId: strAt(json, 'parentWorkspaceId'),
    threadCount: numAt(json, 'threadCount') ?? 0, displayName: displayName,
  };
}

// ---------------------------------------------------------------------------
// Messages and parts

export enum Role {
  User = 'user',
  Assistant = 'assistant',
  System = 'system',
}

export function roleOf(s: string | null): Role {
  if (s === 'user') {
    return Role.User;
  }
  if (s === 'system') {
    return Role.System;
  }
  return Role.Assistant;
}

export enum PartKind {
  Text,
  Reasoning,
  File,
  StepStart,
  Tool,
  Other,
}

export interface Part {
  index: number;
  kind: PartKind;
  /** The raw wire `type` ("text", "reasoning", "tool-bash", "dynamic-tool", …). */
  type: string;
  text: string;
  state: string | null;
  mediaType: string | null;
  url: string | null;
  filename: string | null;
  toolName: string | null;
  toolCallId: string | null;
  input: Object | null;
  output: Object | null;
  errorText: string | null;
  hasStreamingOutput: boolean;
  stdout: string;
  stderr: string;
  reasoningDurationMs: number | null;
  raw: JObj;
}

export function partFrom(json: JObj, index: number): Part {
  const type = strAt(json, 'type') ?? '';
  let kind = PartKind.Other;
  let toolName: string | null = null;
  if (type === 'text') {
    kind = PartKind.Text;
  } else if (type === 'reasoning') {
    kind = PartKind.Reasoning;
  } else if (type === 'file') {
    kind = PartKind.File;
  } else if (type === 'step-start') {
    kind = PartKind.StepStart;
  } else if (type === 'dynamic-tool') {
    kind = PartKind.Tool;
    toolName = strAt(json, 'toolName') ?? 'tool';
  } else if (type.startsWith('tool-')) {
    kind = PartKind.Tool;
    toolName = type.substring(5);
  }
  const so = objAt(json, 'streamingOutput');
  const input = json['input'] !== undefined ? json['input'] : json['rawInput'];
  return {
    index: index,
    kind: kind,
    type: type,
    text: strOr(json, 'text', ''),
    state: strAt(json, 'state'),
    mediaType: strAt(json, 'mediaType'),
    url: strAt(json, 'url'),
    filename: strAt(json, 'filename'),
    toolName: toolName,
    toolCallId: strAt(json, 'toolCallId'),
    input: input !== undefined ? cloneJson(input) : null,
    output: stripMarkersInValue(json['output']),
    errorText: strAt(json, 'errorText'),
    hasStreamingOutput: so !== null,
    stdout: so !== null ? strOr(so, 'stdout', '') : '',
    stderr: so !== null ? strOr(so, 'stderr', '') : '',
    reasoningDurationMs: numAt(json, 'reasoningDurationMs'),
    raw: cloneJson(json) as JObj,
  };
}

export function partIsTool(p: Part): boolean {
  return p.kind === PartKind.Tool;
}

export function partIsCompletion(p: Part): boolean {
  return p.kind === PartKind.Tool && p.toolName === 'AttemptCompletion';
}

export function partCompletionResult(p: Part): string | null {
  if (!partIsCompletion(p)) {
    return null;
  }
  const fromInput = asObj(p.input) !== null ? strAt(asObj(p.input), 'result') : null;
  const outObj = asObj(p.output);
  const fromOutput = outObj !== null ? strAt(outObj, 'result') : (typeof p.output === 'string' ? p.output as string : null);
  const r = fromInput !== null && fromInput.length > 0 ? fromInput : fromOutput;
  return r !== null && r.length > 0 ? r : null;
}

export function partIsDone(p: Part): boolean {
  return p.state === 'done' || p.state === null;
}

export interface ChatMessage {
  id: string;
  threadId: string;
  role: Role;
  parts: Part[];
  metadata: JObj;
  createdAt: number;
}

export function messageFrom(json: JObj | null): ChatMessage | null {
  if (json === null) {
    return null;
  }
  const id = strAt(json, 'id');
  if (id === null || id.length === 0) {
    return null;
  }
  const m = objAt(json, 'message') ?? {};
  const partsJson = objArrAt(m, 'parts');
  const parts: Part[] = [];
  for (let i = 0; i < partsJson.length; i++) {
    parts.push(partFrom(partsJson[i], i));
  }
  const emptyMeta: JObj = {};
  const meta: JObj = (cloneJson(objAt(json, 'metadata') ?? emptyMeta) ?? emptyMeta) as JObj;
  const created = parseTime(strAt(json, 'createdAt'));
  const ts = parseTime(strAt(json, 'timestamp'));
  return {
    id: id,
    threadId: strOr(json, 'threadId', ''),
    role: roleOf(strAt(m, 'role') !== null ? strAt(m, 'role') : 'assistant'),
    parts: parts,
    metadata: meta,
    createdAt: created > 0 ? created : (ts > 0 ? ts : Date.now()),
  };
}

export function optimisticMessage(optimisticId: string, threadId: string, text: string, replyTo: JObj | null): ChatMessage {
  const textPart: JObj = { 'type': 'text', 'text': text };
  const parts: Part[] = [partFrom(textPart, 0)];
  const meta: JObj = {};
  if (replyTo !== null) {
    meta['replyTo'] = replyTo;
  }
  return {
    id: optimisticId,
    threadId: threadId,
    role: Role.User,
    parts: parts,
    metadata: meta,
    createdAt: Date.now(),
  };
}

export function isOptimistic(m: ChatMessage): boolean {
  return m.id.startsWith('optimistic-');
}

export function metaStr(m: ChatMessage, key: string): string | null {
  return strAt(m.metadata, key);
}

export function metaNum(m: ChatMessage, key: string): number | null {
  return numAt(m.metadata, key);
}

export function messageSlotId(m: ChatMessage): string {
  const slot = strAt(m.metadata, 'slotId');
  return slot !== null && slot.length > 0 ? slot : m.id;
}

/** The optimistic id the server kept, else the id itself (postmortem/364). */
export function sendKey(m: ChatMessage): string {
  const opt = strAt(m.metadata, 'optimisticId');
  return opt !== null && opt.length > 0 ? opt : m.id;
}

/** Concatenated visible text (copy / previews / plain replies). */
export function plainText(m: ChatMessage): string {
  const texts: string[] = [];
  for (let i = 0; i < m.parts.length; i++) {
    const p = m.parts[i];
    if (p.kind === PartKind.Text) {
      texts.push(p.text);
    } else if (partIsCompletion(p)) {
      const r = partCompletionResult(p);
      if (r !== null) {
        texts.push(r);
      }
    }
  }
  return texts.join('\n\n');
}

export function hasVisibleText(m: ChatMessage): boolean {
  for (let i = 0; i < m.parts.length; i++) {
    const p = m.parts[i];
    if (p.kind === PartKind.Text && p.text.trim().length > 0) {
      return true;
    }
    if (p.kind === PartKind.Tool || p.kind === PartKind.File) {
      return true;
    }
  }
  return false;
}

// ---------------------------------------------------------------------------
// Models

export interface ModelInfo {
  providerId: string;
  providerName: string;
  modelId: string;
  id: string;
  name: string;
  reasoning: boolean;
  vision: boolean;
  reasoningLevels: string[];
  fast: boolean;
  ultrafast: boolean;
  fastByDefault: boolean;
  agent: boolean;
}

function modelDisplayName(name: string | null, id: string): string {
  const n = (name ?? '').trim();
  if (n.length === 0) {
    return shortModelName(id);
  }
  if (!n.startsWith('·')) {
    return shortModelName(n);
  }
  const source = n.substring(1).trim();
  if (source.length === 0) {
    return shortModelName(id);
  }
  const slash = id.lastIndexOf('/');
  const base = source.toLowerCase() === 'routing group' && slash >= 0 && slash < id.length - 1
    ? id.substring(slash + 1) : shortModelName(id);
  return base + ' · ' + source;
}

function shortModelName(name: string): string {
  if (!name.startsWith('accounts/')) {
    return name;
  }
  const parts = name.split('/');
  if (parts.length !== 4 || parts[1].length === 0 || parts[3].length === 0) {
    return name;
  }
  if (parts[2] !== 'models' && parts[2] !== 'routers') {
    return name;
  }
  const model = parts[1] === 'fireworks' ? parts[3] : parts[1] + '/' + parts[3];
  return parts[2] === 'routers' ? model + ' · router' : model;
}

export function modelFrom(json: JObj | null): ModelInfo | null {
  if (json === null) {
    return null;
  }
  const p = strAt(json, 'providerId');
  const m = strAt(json, 'id');
  if (p === null || m === null) {
    return null;
  }
  const caps = objAt(json, 'capabilities');
  const tiers = strArrAt(caps, 'serviceTiers');
  const isAcp = strAt(json, 'providerType') === 'acp';
  const acpFast = isAcp && boolOr(caps, 'acpFastMode', false);
  return {
    providerId: p,
    providerName: strOr(json, 'providerName', p),
    modelId: m,
    id: p + ':' + m,
    name: modelDisplayName(strAt(json, 'name'), m),
    reasoning: boolOr(caps, 'reasoning', false),
    vision: boolOr(caps, 'vision', false),
    reasoningLevels: strArrAt(caps, 'reasoningLevels'),
    fast: tiers.includes('priority') || acpFast,
    ultrafast: acpFast && boolOr(caps, 'acpUltrafast', false),
    fastByDefault: strAt(caps, 'defaultServiceTier') === 'priority',
    agent: isAcp,
  };
}

// ---------------------------------------------------------------------------
// Settings

export interface AppSettings {
  defaultModel: string | null;
  theme: string;
  language: string;
  autoCollapseReasoning: boolean;
  companion: boolean;
}

export function settingsFrom(json: JObj | null): AppSettings {
  const chat = objAt(json, 'chat');
  const general = objAt(json, 'general');
  return {
    defaultModel: strAt(chat, 'defaultModel'),
    theme: strOr(general, 'theme', 'system'),
    language: strOr(general, 'language', 'en'),
    autoCollapseReasoning: boolOr(chat, 'autoCollapseReasoning', false),
    companion: boolOr(chat, 'companionEnabled', true),
  };
}

// ---------------------------------------------------------------------------
// Socket events

export interface ThreadEvent {
  type: string;
  data: JObj;
  timestamp: number;
}

export function threadEventFrom(json: JObj | null): ThreadEvent | null {
  if (json === null) {
    return null;
  }
  const type = strAt(json, 'type');
  if (type === null) {
    return null;
  }
  const data = objAt(json, 'data') ?? {};
  const ts = parseTime(strAt(json, 'timestamp'));
  return { type: type, data: data, timestamp: ts > 0 ? ts : Date.now() };
}

export function eventThreadId(e: ThreadEvent): string {
  return strAt(e.data, 'threadId') ?? strAt(e.data, 'id') ?? '';
}

// ---------------------------------------------------------------------------
// Models payloads

export interface ThreadPage {
  thread: ChatThread;
  messages: ChatMessage[];
  offset: number | null;
  total: number | null;
}

export interface TaskStatus {
  id: string;
  status: string;
}
