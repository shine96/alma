// M2a-5 visual parity guards (source-level).
//
// Android parity: icons come from the same Lucide symbol table as
// android-native (design/SymIcons.kt), colours and radii come from
// design/Theme.kt (Magpie graphite, not the indigo palette the first
// HarmonyOS pass used). No Unicode glyph may stand in for an icon.

import test from 'node:test';
import assert from 'node:assert/strict';
import { readFileSync, readdirSync } from 'node:fs';
import { dirname, join } from 'node:path';
import { fileURLToPath } from 'node:url';

const here = dirname(fileURLToPath(import.meta.url));
const ets = join(here, '..', '..', 'entry', 'src', 'main', 'ets');
const componentsDir = join(ets, 'components');

const theme = readFileSync(join(ets, 'theme', 'Theme.ets'), 'utf-8');
const icons = readFileSync(join(ets, 'components', 'Icon.ets'), 'utf-8');
const sym = readFileSync(join(ets, 'theme', 'SymIcons.ets'), 'utf-8');

test('components draw icons with Icon, never with a Unicode glyph placeholder', () => {
  for (const f of readdirSync(componentsDir)) {
    if (!f.endsWith('.ets')) continue;
    const src = readFileSync(join(componentsDir, f), 'utf-8');
    const hits = src.match(/Text\('[^\w\s]{1,3}'\)/g) ?? [];
    assert.deepEqual(hits, [], `${f} still renders a glyph as an icon: ${hits.join(', ')}`);
    const quoted = src.match(/'[＋💬★↕⚙↑■✕✓▸▾⋯]+'/gu) ?? [];
    assert.deepEqual(quoted, [], `${f} still uses a Unicode glyph placeholder: ${quoted.join(', ')}`);
  }
});

test('Theme carries the Android graphite palette (design/Theme.kt P.*)', () => {
  for (const hex of ['#45474E', '#C6C8CE', '#F4F4F6', '#1C1C21', '#EDEDF1', '#F1F1F4', '#2D2D33', '#E3E3E8', '#333339', '#D64545', '#F28B82', '#C9923A', '#C99A4C']) {
    assert.ok(theme.includes(hex), `Theme.ets is missing the Android token ${hex}`);
  }
  assert.ok(!theme.includes('#4F46E5') && !theme.includes('#8B90FF'), 'indigo accent from the pre-parity theme is still there');
});

test('Theme exposes the Android Radius / Spacing tokens', () => {
  assert.ok(theme.includes('static readonly bubble: number = 20'), 'Radius.bubble must be 20');
  assert.ok(theme.includes('static readonly composer: number = 22'), 'Radius.composer must be 22');
  assert.ok(theme.includes('static readonly code: number = 12'), 'Radius.code must be 12');
  assert.ok(theme.includes('static readonly chip: number = 14'), 'Radius.chip must be 14');
  assert.ok(theme.includes('static readonly gutter: number = 16'), 'Spacing.gutter must be 16');
  assert.ok(theme.includes('static readonly messageGap: number = 18'), 'Spacing.messageGap must be 18');
  assert.ok(theme.includes('static readonly card: number = 26'), 'Radius.card must be 26');
  assert.ok(theme.includes('static readonly row: number = 12'), 'Radius.row must be 12');
});

test('the Lucide symbol table is the full Android set (206 symbols)', () => {
  const names = sym.match(/m\.set\('/g) ?? [];
  assert.equal(names.length, 206, `expected 206 symbols, got ${names.length}`);
  for (const name of ['StarFill', 'FolderFill', 'SquareFill', 'CircleCheckFill', 'CircleXFill', 'CircleAlertFill', 'HandFill', 'CameraFill', 'ArrowUpBold', 'ChevronLeft', 'Settings', 'RotateCw']) {
    assert.ok(sym.includes(`m.set('${name}'`), `symbol ${name} missing from SymIcons.ets`);
  }
  assert.ok(sym.includes('export const SYM_STROKE: number = 1.55'), 'default stroke must stay 1.55');
});

test('Icon renders through Path in the 24 viewport mapped by Shape.viewPort', () => {
  assert.ok(icons.includes('SYM_VIEWPORT'), 'Icon must use the 24-unit viewport');
  assert.ok(icons.includes('strokeLineCap(LineCapStyle.Round)') && icons.includes('strokeLineJoin(LineJoinStyle.Round)'),
    'stroke caps/joins must be round like Compose ImageVector');
  assert.ok(icons.includes('.viewPort({ x: 0, y: 0, width: SYM_VIEWPORT, height: SYM_VIEWPORT })'),
    'Icon must map the 24-unit glyph through Shape.viewPort so geometry and strokes scale together');
  assert.ok(icons.includes('iconSize'), 'property must be iconSize (not size — collides with CustomComponent.size)');
});

test('layout metrics follow the Android source (checklist §3)', () => {
  const read = (f: string) => readFileSync(join(ets, f), 'utf-8');
  const sidebar = read('components/Sidebar.ets');
  const msg = read('components/MessageItem.ets');
  const chat = read('components/ChatView.ets');
  const connect = read('components/ConnectView.ets');
  const index = read('pages/Index.ets');

  // B2: sidebar width = max(260, w*0.4) below 820, else 340 (ThreadsView.kt:2157)
  assert.ok(index.includes('Math.max(260, w * 0.4)'), 'sidebar width formula missing');
  // B5: selected sidebar row is 12dp rounded (ThreadsView.kt:1847)
  assert.ok(sidebar.includes('.borderRadius(12)'), 'sidebar selected row radius must be 12');
  assert.ok(sidebar.includes('this.isOpen(t) ? 6 : 16'), 'selected row must keep the 16dp gutter');
  // C1/C2: user bubble 20dp radius, 15/10 padding (MessageRow.kt:566-567)
  assert.ok(msg.includes('.borderRadius(20)'), 'bubble radius must be 20');
  assert.ok(msg.includes('left: 15, right: 15, top: 10, bottom: 10'), 'bubble padding must be 15/10');
  // C4: 16dp gutter (MessageRow.kt:502) and C3: 48dp right reserve (MessageRow.kt:512)
  assert.ok(msg.includes('.padding({ left: 16, right: 16 })'), 'message gutter must be 16');
  assert.ok(msg.includes('.padding({ left: 48 })'), 'bubble must leave 48vp on the left');
  // C5: messageGap 18 (Theme.kt:161), C6: composer radius 22 (ComposerBarLayout.kt:44)
  assert.ok(chat.includes('List({ space: 18'), 'message gap must be 18');
  assert.ok(chat.includes('.borderRadius(22)'), 'composer radius must be 22');
  // A2/A6: 88dp app icon on 22dp corners, primary button 64dp / 14dp radius (PairingView.kt:51-66)
  assert.ok(connect.includes("$r('app.media.app_icon')") && connect.includes('.borderRadius(22)'), 'app icon block missing');
  assert.ok(connect.includes('.height(64)') && connect.includes('.borderRadius(14)'), 'primary button must be 64/14');
});

test('layout follow-ups from checklist v1 (A7, C4/C9/C10/C11)', () => {
  const read = (f: string) => readFileSync(join(ets, f), 'utf-8');
  const chat = read('components/ChatView.ets');
  const connect = read('components/ConnectView.ets');
  // A7: "Paste a pairing link" entry (PairingView.kt:69-72)
  assert.ok(connect.includes("Text('Paste a pairing link')"), 'Paste a pairing link entry missing');
  assert.ok(connect.includes("name: 'ScanQrCode'"), 'primary scan button must carry the qrcode symbol');
  assert.ok(connect.includes('@Builder\n  PasteDialog()') && connect.includes("TextInput({ text: this.pastedLink, placeholder: 'alma://connect?…' })"), 'paste dialog must mirror the PairingView IosAlert field');
  // A9: footnote copy + 13sp (PairingView.kt:74-77, Type.kt footnote)
  assert.ok(connect.includes("Text('On your computer, open Alma → Settings → Remote Access.')"), 'footnote copy must match PairingView');
  // C4: message gutter 16 (MessageRow.kt:502)
  assert.ok(chat.includes('.padding({ left: 16, right: 16, top: 10 })'), 'message list gutter must be 16');
  // C9: input 36 min / 6 lines max (ComposerView.kt:1561, 1623)
  assert.ok(chat.includes('.constraintSize({ minHeight: 36, maxHeight: 146 })') && chat.includes('.maxLines(6)'), 'composer input height limits must match');
  // C10: placeholder "Message Alma" (ComposerView.kt:1573)
  assert.ok(chat.includes("placeholder: 'Message Alma'"), 'placeholder must be "Message Alma"');
  // C11: top bar title 15sp semibold (TitleCapsule.kt:79, Type.kt:131)
  assert.ok(chat.includes('Text(this.titleText())\n          .fontSize(15)\n          .fontWeight(600)'), 'header title must be 15sp semibold');
});

test('Icon keeps Android Sym size semantics (design/Sym.kt:237-296)', () => {
  // Sym(name, size) draws the glyph at size * canvas inside a size * 1.25 box:
  // without these multipliers every button icon renders ~26-35% smaller than Android.
  assert.ok(icons.includes('const SYM_BOX: number = 1.25'), 'SYM_BOX must be 1.25');
  assert.ok(icons.includes('const SYM_CANVAS: number = 1.35'), 'SYM_CANVAS must be 1.35');
  assert.ok(icons.includes('const SYM_CANVAS_CIRCLE: number = 1.15'), 'circle canvas must be 1.15');
  assert.ok(icons.includes('const SYM_CANVAS_VCHEVRON: number = 2.15'), 'v-chevron canvas must be 2.15');
  // Paint through Shape.viewPort so the 24-unit glyph maps onto glyphSize in one step;
  // a 24vp inner Stack + transform scale got clamped by the parent constraint when
  // glyphSize < 24 (send/stop/search/model chevron/star stayed small).
  assert.ok(icons.includes('.viewPort({ x: 0, y: 0, width: SYM_VIEWPORT, height: SYM_VIEWPORT })'), 'glyph must be painted via Shape.viewPort(24)');
  assert.ok(icons.includes('.width(this.glyphSize())') && icons.includes('.height(this.glyphSize())'), 'shape must be sized to glyphSize()');
  assert.ok(icons.includes('.width(this.layoutSize())') && icons.includes('.height(this.layoutSize())'), 'container must be layoutSize() = max(box, glyph)');
  assert.ok(!icons.includes('.scale('), 'Icon must not rely on transform scale (clamped by parent constraint)');
  // Call sites hand Icon the Android `size` argument, never the raw glyph size.
  const chat = readFileSync(join(ets, 'components', 'ChatView.ets'), 'utf-8');
  assert.ok(chat.includes("Icon({ name: 'ArrowUpBold', iconSize: 15,"), 'send icon must carry Android size 15 (ComposerView.kt:1849)');
  assert.ok(chat.includes("Icon({ name: 'SquareFill', iconSize: 15,"), 'stop icon must carry Android size 15 (ComposerView.kt:1849)');
  const sidebar = readFileSync(join(ets, 'components', 'Sidebar.ets'), 'utf-8');
  assert.ok(sidebar.includes("Icon({ name: 'Settings', iconSize: 21,"), 'settings icon must carry toolbarSymbolSize(gearshape) 20.9');
  assert.ok(sidebar.includes("Icon({ name: 'SquarePen', iconSize: 19,"), 'new chat icon must carry toolbarSymbolSize default 19');
  // checklist §13 I1–I9: canvas = Android nominal size * canvas factor, tolerance ±1vp.
  const I_ROWS: Array<[string, string, number, number]> = [
    ['I1 send', chat, "Icon({ name: 'ArrowUpBold', iconSize: 15,", 20.25],
    ['I2 stop', chat, "Icon({ name: 'SquareFill', iconSize: 15,", 20.25],
    ['I3 settings', sidebar, "Icon({ name: 'Settings', iconSize: 21,", 28.2],
    ['I4 new chat', sidebar, "Icon({ name: 'SquarePen', iconSize: 19,", 25.65],
    ['I5 refresh', sidebar, "Icon({ name: 'RotateCw', iconSize: 19,", 25.65],
    ['I6 search', sidebar, "Icon({ name: 'Search', iconSize: 15,", 20.25],
    ['I7 back', chat, "Icon({ name: 'ChevronLeft', iconSize: 25,", 33.75],
    ['I8 model chevron', chat, "Icon({ name: 'ChevronDown', iconSize: 8,", 17.2],
    ['I9 star', sidebar, "Icon({ name: 'StarFill', iconSize: 11,", 14.85],
  ];
  for (const [label, src, needle, expected] of I_ROWS) {
    assert.ok(src.includes(needle), `§13 ${label}: call site must pass Android nominal size (${needle})`);
    const nominal = Number(needle.match(/iconSize: ([0-9.]+)/)![1]);
    const factor = needle.includes("'ChevronDown'") ? 2.15 : 1.35;
    const canvas = nominal * factor;
    assert.ok(Math.abs(canvas - expected) <= 1, `§13 ${label}: canvas ${canvas} must be within ±1vp of ${expected}`);
  }
});
