// How the sidebar turns the flat thread list into sections: the loose chats
// first, then one section per project (workspace). Mirrors the shape of
// android-native threads/ThreadGrouping.kt: child workspaces roll up to their
// root project, "Pinned" puts starred chats first while "Recent" is pure
// newest-first (ChatSort.kt), and the jump palette (ChatPalette.kt) reuses
// the same title search. GTD statuses and drag order are not ported yet.

import { ChatThread, Workspace } from '../model/Models';
import { displayTitle } from '../common/Util';

/** ChatSort.kt on the phone: starred chats first, or plain newest-first. */
export type ThreadSort = 'pinned' | 'recent';

export interface ThreadSection {
  key: string;
  title: string;
  projectId: string | null;
  threads: ChatThread[];
}

function mostRecent(t: ChatThread[]): number {
  let m = 0;
  for (let i = 0; i < t.length; i++) {
    if (t[i].updatedAt > m) {
      m = t[i].updatedAt;
    }
  }
  return m;
}

/** Threads a person sees in the main list: not hidden, not background runs, not archived. */
export function isListable(t: ChatThread): boolean {
  return !t.isHidden && !t.isBackgroundRun && !t.isArchived;
}

/** Follows parentWorkspaceId up to the root project (ThreadGrouping.rootId), guarding cycles. */
export function rootId(id: string, byId: Map<string, Workspace>): string {
  let current = id;
  const seen: Set<string> = new Set<string>();
  while (true) {
    const ws = byId.get(current);
    if (ws === undefined) {
      break;
    }
    const parent = ws.parentWorkspaceId;
    if (parent === null || parent.length === 0) {
      break;
    }
    if (seen.has(current)) {
      break;
    }
    seen.add(current);
    current = parent;
  }
  return current;
}

export function matchesQuery(t: ChatThread, query: string): boolean {
  const q = query.trim().toLowerCase();
  if (q.length === 0) {
    return true;
  }
  return displayTitle(t.title).toLowerCase().includes(q);
}

/** Pinned: favourite (starred) chats first, then newest; Recent: newest only. */
export function sortThreads(threads: ChatThread[], sort: ThreadSort): ChatThread[] {
  const out = threads.slice();
  if (sort === 'pinned') {
    out.sort((a: ChatThread, b: ChatThread) => {
      if (a.isFavorited !== b.isFavorited) {
        return a.isFavorited ? -1 : 1;
      }
      return b.updatedAt - a.updatedAt;
    });
  } else {
    out.sort((a: ChatThread, b: ChatThread) => b.updatedAt - a.updatedAt);
  }
  return out;
}

export function archivedThreads(threads: ChatThread[]): ChatThread[] {
  const out: ChatThread[] = [];
  for (let i = 0; i < threads.length; i++) {
    const t = threads[i];
    if (!t.isHidden && !t.isBackgroundRun && t.isArchived) {
      out.push(t);
    }
  }
  out.sort((a: ChatThread, b: ChatThread) => b.updatedAt - a.updatedAt);
  return out;
}

/** The sidebar sections for [projectFilter] (null = all, '' = chats without a project) and [query]. */
export function buildSections(threads: ChatThread[], workspaces: Workspace[], projectFilter: string | null,
  query: string, sort: ThreadSort = 'pinned'): ThreadSection[] {
  const byId: Map<string, Workspace> = new Map<string, Workspace>();
  for (let i = 0; i < workspaces.length; i++) {
    byId.set(workspaces[i].id, workspaces[i]);
  }
  const q = query.trim().toLowerCase();
  const loose: ChatThread[] = [];
  const perProject: Map<string, ChatThread[]> = new Map<string, ChatThread[]>();
  for (let i = 0; i < threads.length; i++) {
    const t = threads[i];
    if (!isListable(t)) {
      continue;
    }
    const wid = t.workspaceId;
    let root = '';
    if (wid !== null && wid.length > 0 && byId.has(wid)) {
      root = rootId(wid, byId);
    }
    if (q.length > 0) {
      const ws = root.length > 0 ? byId.get(root) : undefined;
      const inTitle = displayTitle(t.title).toLowerCase().includes(q);
      const inProject = ws !== undefined && ws.displayName.toLowerCase().includes(q);
      if (!inTitle && !inProject) {
        continue;
      }
    }
    if (root.length > 0) {
      // '' means the loose "Chats" view only: project threads are left out there.
      if (projectFilter !== null && projectFilter !== root) {
        continue;
      }
      const list = perProject.get(root);
      if (list === undefined) {
        perProject.set(root, [t]);
      } else {
        list.push(t);
      }
    } else {
      if (projectFilter !== null && projectFilter !== '') {
        continue;
      }
      loose.push(t);
    }
  }
  const sections: ThreadSection[] = [];
  if (projectFilter === null || projectFilter === '') {
    if (loose.length > 0 || projectFilter === '') {
      sections.push({ key: 'loose', title: 'Chats', projectId: '', threads: sortThreads(loose, sort) });
    }
  }
  // Projects that survived the filter, most recently active first.
  const pids: string[] = [];
  perProject.forEach((_v: ChatThread[], k: string) => {
    pids.push(k);
  });
  pids.sort((a: string, b: string) => {
    const ta = mostRecent(perProject.get(a) ?? []);
    const tb = mostRecent(perProject.get(b) ?? []);
    return tb - ta;
  });
  for (let i = 0; i < pids.length; i++) {
    const pid = pids[i];
    const ws = byId.get(pid);
    const list = perProject.get(pid) ?? [];
    sections.push({
      key: 'project:' + pid,
      title: ws !== undefined ? ws.displayName : 'Project',
      projectId: pid,
      threads: sortThreads(list, sort),
    });
  }
  return sections;
}

// ------------------------------------------------------- ForEach keys (QA-BUG-004)
//
// ArkUI V1's ForEach reuses an item's subtree while its key stays the same.
// The sidebar is an ordered list, so the keys must carry the order itself: a
// change of threadSort (Pinned <-> Recent), of the collapse flag, or of which
// threads sit where must change the keys — otherwise the list keeps its old
// order until the app is restarted (only a cold start rendered the new sort).

/** Key for a section row: section, collapsed flag, active sort, and the ordered thread ids. */
export function sectionRenderKey(sec: ThreadSection, collapsed: boolean, sort: ThreadSort): string {
  const ids: string[] = [];
  for (let i = 0; i < sec.threads.length; i++) {
    ids.push(sec.threads[i].id);
  }
  return sec.key + ':' + (collapsed ? 'c' : 'o') + ':' + sort + ':' + sec.threads.length.toString() + ':' + ids.join(',');
}

/** Key for a thread row: its position in the section, its id, and the flags drawn on it. */
export function threadRenderKey(t: ChatThread, index: number): string {
  return index.toString() + ':' + t.id + (t.isFavorited ? '*' : '') + (t.isGenerating ? '~' : '');
}

export interface ProjectChoice {
  id: string | null;
  label: string;
}

/** The "move to project" menu: No project, then every project. */
export function projectChoices(workspaces: Workspace[]): ProjectChoice[] {
  const out: ProjectChoice[] = [{ id: null, label: 'No project' }];
  for (let i = 0; i < workspaces.length; i++) {
    out.push({ id: workspaces[i].id, label: workspaces[i].displayName });
  }
  return out;
}

// ------------------------------------------------------------------ jump palette (B5, ChatPalette.kt)

export interface PaletteItem {
  /** Thread id, or 'new' for the New Chat row (unique ForEach key). */
  id: string;
  /** null = the New Chat row. */
  thread: ChatThread | null;
  /** Ctrl+1..9 hint on the first nine chats when nothing is typed; 0 = none. */
  shortcut: number;
}

/** Rows shown in the Ctrl+K palette: New Chat first, then the chats that match [query]. */
export function paletteItems(threads: ChatThread[], query: string): PaletteItem[] {
  const q = query.trim().toLowerCase();
  const chats: ChatThread[] = [];
  for (let i = 0; i < threads.length; i++) {
    if (isListable(threads[i])) {
      chats.push(threads[i]);
    }
  }
  chats.sort((a: ChatThread, b: ChatThread) => b.updatedAt - a.updatedAt);
  const out: PaletteItem[] = [];
  const newRow: PaletteItem = { id: 'new', thread: null, shortcut: 0 };
  if (q.length === 0) {
    out.push(newRow);
    const n = chats.length < 9 ? chats.length : 9;
    for (let i = 0; i < n; i++) {
      out.push({ id: chats[i].id, thread: chats[i], shortcut: i + 1 });
    }
    return out;
  }
  if ('new chat'.includes(q)) {
    out.push(newRow);
  }
  let added = 0;
  for (let i = 0; i < chats.length && added < 12; i++) {
    const t = chats[i];
    if (displayTitle(t.title).toLowerCase().includes(q)) {
      out.push({ id: t.id, thread: t, shortcut: 0 });
      added += 1;
    }
  }
  return out;
}

/** The next selection index after moving [by] rows in a list of [n] (wraps around). */
export function paletteMove(selection: number, by: number, n: number): number {
  if (n <= 0) {
    return 0;
  }
  return (selection + by + n) % n;
}
