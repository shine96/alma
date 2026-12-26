// QA-BUG-006 / QA-BUG-007 (source-level guards).
//
// 006: the tablet (674vp >= 600vp) stayed single-pane because the width class
// came from the global mediaquery.matchMediaSync() wrapped in a silent
// try/catch. Index.ets must use the page's UIContext media query, log any
// failure, and also derive the class from the measured width (onAreaChange).
//
// 007: with the default keyboard avoid mode (OFFSET) the soft keyboard lifted
// the whole page up, so the chat header and message list went off screen.
// The app must switch to KeyboardAvoidMode.RESIZE.

import test from 'node:test';
import assert from 'node:assert/strict';
import { readFileSync } from 'node:fs';
import { dirname, join } from 'node:path';
import { fileURLToPath } from 'node:url';

const here = dirname(fileURLToPath(import.meta.url));
const ets = join(here, '..', '..', 'entry', 'src', 'main', 'ets');
const index = readFileSync(join(ets, 'pages', 'Index.ets'), 'utf-8');
const ability = readFileSync(join(ets, 'entryability', 'EntryAbility.ets'), 'utf-8');
const sidebar = readFileSync(join(ets, 'components', 'Sidebar.ets'), 'utf-8');

test('Index uses the UIContext media query, not the deprecated global one (QA-BUG-006)', () => {
  assert.ok(index.includes('this.getUIContext().getMediaQuery()'), 'getUIContext().getMediaQuery() missing');
  assert.ok(!/^[^\/\n]*\bmediaquery\.matchMediaSync\(/m.test(index.replace(/^\s*\/\/.*$/gm, '')),
    'still calls the global mediaquery.matchMediaSync()');
  assert.ok(index.includes("hilog.warn(0x0000, 'Alma', 'media query"), 'media-query failure is swallowed silently');
});

test('width class also follows the measured width in vp (QA-BUG-006)', () => {
  const m = /\.onAreaChange\(\([^)]*\)\s*=>\s*\{([\s\S]*?)\}\)/.exec(index);
  assert.ok(m !== null, 'root Stack has no onAreaChange');
  const body = m![1];
  assert.ok(body.includes('now.width'), 'onAreaChange does not read the new width');
  assert.ok(body.includes('updateClass('), 'onAreaChange does not update the width class');
  assert.ok(/updateClass\(\s*w\s*>=\s*600\s*,\s*w\s*>=\s*840\s*\)/.test(body),
    'breakpoints must be 600vp (medium / two panes) and 840vp (expanded)');
});

test('soft keyboard resizes the page instead of shifting it up (QA-BUG-007)', () => {
  assert.ok(index.includes('setKeyboardAvoidMode(KeyboardAvoidMode.RESIZE)'), 'Index does not set RESIZE');
  assert.ok(ability.includes('setKeyboardAvoidMode(KeyboardAvoidMode.RESIZE)'), 'EntryAbility does not set RESIZE');
  assert.ok(!/KeyboardAvoidMode\.OFFSET/.test(index + ability), 'OFFSET mode is still requested');
});

test('Sidebar ForEach keys carry the sort and the row order (QA-BUG-004)', () => {
  assert.ok(/=>\s*sectionRenderKey\(sec,\s*this\.isCollapsed\(sec\.key\),\s*this\.sort\(\)\)/.test(sidebar),
    'section ForEach key does not use sectionRenderKey(sec, collapsed, sort)');
  assert.ok(/=>\s*threadRenderKey\(t,\s*index\)/.test(sidebar),
    'thread ForEach key does not use threadRenderKey(t, index)');
});
