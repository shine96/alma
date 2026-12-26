// How the sidebar turns the flat thread list into sections: the loose chats
// first, then one section per project (workspace). Mirrors the shape of
// android-native threads/ThreadGrouping.kt (the GTD statuses, lead nesting
// and label filters are not ported yet).

import { ChatThread, Workspace } from '../model/Models';
import { displayTitle } from '../common/Util';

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

export function matchesQuery(t: ChatThread, query: string): boolean {
  const q = query.trim().toLowerCase();
  if (q.length === 0) {
    return true;
  }
  return displayTitle(t.title).toLowerCase().includes(q);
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
  query: string): ThreadSection[] {
  const byId: Map<string, Workspace> = new Map<string, Workspace>();
  for (let i = 0; i < workspaces.length; i++) {
    byId.set(workspaces[i].id, workspaces[i]);
  }
  const loose: ChatThread[] = [];
  const perProject: Map<string, ChatThread[]> = new Map<string, ChatThread[]>();
  for (let i = 0; i < threads.length; i++) {
    const t = threads[i];
    if (!isListable(t) || !matchesQuery(t, query)) {
      continue;
    }
    const wid = t.workspaceId;
    if (wid !== null && wid.length > 0 && byId.has(wid)) {
      // '' means the loose "Chats" view only: project threads are left out there.
      if (projectFilter !== null && projectFilter !== wid) {
        continue;
      }
      const list = perProject.get(wid);
      if (list === undefined) {
        perProject.set(wid, [t]);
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
    loose.sort((a: ChatThread, b: ChatThread) => b.updatedAt - a.updatedAt);
    if (loose.length > 0 || projectFilter === '') {
      sections.push({ key: 'loose', title: 'Chats', projectId: '', threads: loose });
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
    list.sort((a: ChatThread, b: ChatThread) => b.updatedAt - a.updatedAt);
    sections.push({
      key: 'project:' + pid,
      title: ws !== undefined ? ws.displayName : 'Project',
      projectId: pid,
      threads: list,
    });
  }
  return sections;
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
