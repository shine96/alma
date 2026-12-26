// QA-BUG-002 regression guard (source-level): ArkUI V1 only re-renders the
// element that actually read a state variable during build. AppState is a
// plain singleton, so a component must read `rev` (@StorageLink('almaRev'),
// bumped by AppState.bump()) from build() — directly or through an accessor —
// and must not read AppState.I directly inside build()/@Builder.
//
// Callbacks (event handlers, arrow closures passed as props) do not run during
// build, so their AppState.I reads are blanked out before checking.

import test from 'node:test';
import assert from 'node:assert/strict';
import { readFileSync, readdirSync } from 'node:fs';
import { dirname, join } from 'node:path';
import { fileURLToPath } from 'node:url';

const here = dirname(fileURLToPath(import.meta.url));
const etsRoot = join(here, '..', '..', 'entry', 'src', 'main', 'ets');

function uiFiles(): string[] {
  const out: string[] = [];
  for (const dir of ['components', 'pages']) {
    for (const f of readdirSync(join(etsRoot, dir))) {
      if (f.endsWith('.ets')) {
        out.push(join(etsRoot, dir, f));
      }
    }
  }
  return out;
}

/** Blank out event-handler callbacks (`.onClick(...)` etc.) — code that runs
 *  after render, not during it. Keeps newlines so indexes stay stable. */
function stripHandlers(src: string): string {
  const re = /\.(onClick|onChange|onSubmit|onAppear|onDisappear|onCancel|onSelect|onBlur|onFocus)\(/g;
  const ranges: Array<[number, number]> = [];
  let m: RegExpExecArray | null;
  while ((m = re.exec(src)) !== null) {
    let i = m.index + m[0].length - 1; // at '('
    let depth = 0;
    let quote = '';
    for (; i < src.length; i++) {
      const c = src[i];
      if (quote.length > 0) {
        if (c === '\\') { i++; continue; }
        if (c === quote) { quote = ''; }
        continue;
      }
      if (c === '\'' || c === '"' || c === '`') { quote = c; continue; }
      if (c === '(') { depth++; continue; }
      if (c === ')') {
        depth--;
        if (depth === 0) { ranges.push([m.index, i + 1]); break; }
      }
    }
  }
  return blank(src, ranges);
}

/** Blank out arrow-function bodies (`=> { ... }`) — prop callbacks handed to
 *  child components, also not executed during build. */
function stripArrows(src: string): string {
  const ranges: Array<[number, number]> = [];
  for (let i = 0; i < src.length - 1; i++) {
    if (src[i] !== '=' || src[i + 1] !== '>') {
      continue;
    }
    let j = i + 2;
    while (j < src.length && (src[j] === ' ' || src[j] === '\n' || src[j] === '\t')) {
      j++;
    }
    if (src[j] !== '{') {
      continue;
    }
    let depth = 0;
    let quote = '';
    for (; j < src.length; j++) {
      const c = src[j];
      if (quote.length > 0) {
        if (c === '\\') { j++; continue; }
        if (c === quote) { quote = ''; }
        continue;
      }
      if (c === '\'' || c === '"' || c === '`') { quote = c; continue; }
      if (c === '{') { depth++; continue; }
      if (c === '}') {
        depth--;
        if (depth === 0) { ranges.push([i, j + 1]); break; }
      }
    }
  }
  return blank(src, ranges);
}

function blank(src: string, ranges: Array<[number, number]>): string {
  let out = src;
  for (const [a, b] of ranges) {
    const gap = out.slice(a, b).replace(/[^\n]/g, ' ');
    out = out.slice(0, a) + gap + out.slice(b);
  }
  return out;
}

interface Method { name: string; body: string; }

/** Collect `name(...) { ... }` method bodies at member indentation (2 spaces). */
function methods(src: string): Method[] {
  const out: Method[] = [];
  const lines = src.split('\n');
  const re = /^  (?:(?:private|public|protected)\s+)?(?:async\s+)?(?:get\s+)?(\w+)\s*\([^)]*\)\s*(?::[^{]+)?\{\s*$/;
  for (let i = 0; i < lines.length; i++) {
    const m = re.exec(lines[i]);
    if (m === null) {
      continue;
    }
    let depth = 0;
    let quote = '';
    let body = '';
    let started = false;
    for (let j = i; j < lines.length; j++) {
      const line = lines[j];
      for (let k = 0; k < line.length; k++) {
        const c = line[k];
        if (quote.length > 0) {
          if (c === '\\') { k++; continue; }
          if (c === quote) { quote = ''; }
          continue;
        }
        if (c === '\'' || c === '"' || c === '`') { quote = c; continue; }
        if (c === '{') { depth++; started = true; continue; }
        if (c === '}') { depth--; continue; }
      }
      body += line + '\n';
      if (started && depth === 0) {
        break;
      }
    }
    out.push({ name: m[1], body: body });
  }
  return out;
}

function calls(name: string, body: string): boolean {
  return new RegExp('\\.' + name + '\\s*\\(').test(body);
}

/** Names of methods annotated with @Builder (render code, same rule as build()). */
function builderNames(src: string): Set<string> {
  const out = new Set<string>();
  const lines = src.split('\n');
  for (let i = 0; i < lines.length; i++) {
    if (lines[i].trim() !== '@Builder') {
      continue;
    }
    for (let j = i + 1; j < lines.length; j++) {
      const t = lines[j].trim();
      if (t.length === 0) {
        continue;
      }
      const m = /^(?:(?:private|public|protected)\s+)?(?:async\s+)?(\w+)\s*\(/.exec(t);
      if (m !== null) {
        out.add(m[1]);
        break;
      }
      if (!t.startsWith('@')) {
        break;
      }
    }
  }
  return out;
}

test('every UI component that renders AppState reads rev during build (QA-BUG-002)', () => {
  const problems: string[] = [];
  for (const path of uiFiles()) {
    const raw = readFileSync(path, 'utf-8');
    if (!raw.includes('AppState.I') || !raw.includes('@Component')) {
      continue;
    }
    const file = path.split(/[\/]/).pop() as string;
    const clean = stripArrows(stripHandlers(raw));
    const ms = methods(clean);

    // Only components whose render path reads AppState need the rev wiring.
    const builders = builderNames(clean);
    const renderMs = ms.filter((m) => m.name === 'build' || builders.has(m.name));
    const renderReads = renderMs.some((m) => m.body.includes('AppState.I'));
    if (!renderReads && file === 'MessageItem.ets') {
      // AppState.I only appears in click callbacks here.
      continue;
    }

    // 1. rev must be declared via almaRev and actually read somewhere.
    if (!/@Storage(Link|Prop)\('almaRev'\)/.test(raw)) {
      problems.push(file + ': no @StorageLink/@StorageProp(almaRev) — AppState changes cannot refresh it');
      continue;
    }
    if (!ms.some((m) => m.body.includes('this.rev'))) {
      problems.push(file + ': declares rev but never reads this.rev');
      continue;
    }

    // 2. fixpoint: methods that read rev directly or through another such method.
    let names = new Set(ms.filter((m) => m.body.includes('this.rev')).map((m) => m.name));
    for (let round = 0; round < 6; round++) {
      const next = new Set(names);
      for (const m of ms) {
        for (const n of names) {
          if (calls(n, m.body)) {
            next.add(m.name);
          }
        }
      }
      if (next.size === names.size) {
        break;
      }
      names = next;
    }

    // 3. build() must call something that ends up reading rev.
    const build = ms.find((m) => m.name === 'build');
    if (build === undefined) {
      problems.push(file + ': @Component without build()');
      continue;
    }
    const builds = ms.filter((m) => m.name === 'build');
    const wired = builds.some((b) => Array.from(names).some((n) => calls(n, b.body)));
    if (!wired) {
      problems.push(file + ': build() never reads rev (no accessor that reads this.rev is called)');
    }

    // 4. no direct AppState.I read in build()/@Builder render code.
    for (const m of renderMs) {
      if (m.body.includes('AppState.I')) {
        problems.push(file + ': `' + m.name + '` reads AppState.I directly — wrap it in an accessor that reads rev');
      }
    }
  }
  assert.deepEqual(problems, []);
});

test('the rev accessors exist in every component that renders AppState (QA-BUG-002)', () => {
  const need: Array<[string, string[]]> = [
    ['ConnectView.ets', ['touch', 'connState', 'connError', 'servers']],
    ['ChatView.ets', ['touch', 's', 'connState']],
    ['Sidebar.ets', ['touch']],
    ['SettingsView.ets', ['touch', 's']],
    ['TrashView.ets', ['touch', 'trash']],
    ['Index.ets', ['touch', 'connState', 'viewMode', 'hasCurrent']]
  ];
  for (const [file, accessors] of need) {
    const dir = file === 'Index.ets' ? 'pages' : 'components';
    const raw = readFileSync(join(etsRoot, dir, file), 'utf-8');
    const ms = methods(stripArrows(stripHandlers(raw)));
    for (const a of accessors) {
      const m = ms.find((x) => x.name === a);
      assert.ok(m !== undefined, file + ': missing accessor ' + a);
      assert.ok(m!.body.includes('this.touch()') || m!.body.includes('this.rev'),
        file + ': accessor ' + a + ' does not read rev');
    }
  }
});
