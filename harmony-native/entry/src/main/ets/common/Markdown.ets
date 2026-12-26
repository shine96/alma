// A small Markdown reader for assistant replies: fenced code blocks,
// headings, lists, quotes, rules and paragraphs, plus inline code / bold /
// italic / links. Deliberately small — tables, math and Mermaid are not
// drawn yet (Android renders those with its own parser in markdown/).

export enum BlockKind {
  Paragraph,
  Heading,
  Code,
  ListItem,
  Quote,
  Rule,
}

export interface MdBlock {
  kind: BlockKind;
  text: string;
  level: number;
  lang: string;
  ordered: boolean;
  marker: string;
  indent: number;
}

export enum InlineKind {
  Plain,
  Code,
  Bold,
  Italic,
  Link,
}

export interface InlineSpan {
  kind: InlineKind;
  text: string;
}

const FENCE = new RegExp('^\\s*(```|~~~)\\s*([A-Za-z0-9_+.#-]*)\\s*$');
const HEADING = new RegExp('^(#{1,6})\\s+(.*)$');
const RULE = new RegExp('^\\s*([-*_])(\\s*\\1){2,}\\s*$');
const UL = new RegExp('^(\\s*)[-*+]\\s+(.*)$');
const OL = new RegExp('^(\\s*)(\\d+)[.)]\\s+(.*)$');
const QUOTE = new RegExp('^\\s*>\\s?(.*)$');

export function parseMarkdown(src: string): MdBlock[] {
  const blocks: MdBlock[] = [];
  const lines = src.replace(/\r\n/g, '\n').split('\n');
  let i = 0;
  let para: string[] = [];
  const flushPara = (): void => {
    if (para.length > 0) {
      blocks.push({ kind: BlockKind.Paragraph, text: para.join('\n'), level: 0, lang: '', ordered: false, marker: '', indent: 0 });
      para = [];
    }
  };
  while (i < lines.length) {
    const line = lines[i];
    const fence = line.match(FENCE);
    if (fence !== null) {
      flushPara();
      const fenceMark = fence[1];
      const lang = fence[2];
      const code: string[] = [];
      i++;
      while (i < lines.length) {
        const l = lines[i];
        if (l.trim().startsWith(fenceMark)) {
          i++;
          break;
        }
        code.push(l);
        i++;
      }
      blocks.push({ kind: BlockKind.Code, text: code.join('\n'), level: 0, lang: lang, ordered: false, marker: '', indent: 0 });
      continue;
    }
    if (line.trim().length === 0) {
      flushPara();
      i++;
      continue;
    }
    const h = line.match(HEADING);
    if (h !== null) {
      flushPara();
      blocks.push({ kind: BlockKind.Heading, text: h[2].trim(), level: h[1].length, lang: '', ordered: false, marker: '', indent: 0 });
      i++;
      continue;
    }
    if (RULE.test(line)) {
      flushPara();
      blocks.push({ kind: BlockKind.Rule, text: '', level: 0, lang: '', ordered: false, marker: '', indent: 0 });
      i++;
      continue;
    }
    const q = line.match(QUOTE);
    if (q !== null) {
      flushPara();
      const quote: string[] = [q[1]];
      i++;
      while (i < lines.length) {
        const q2 = lines[i].match(QUOTE);
        if (q2 === null) {
          break;
        }
        quote.push(q2[1]);
        i++;
      }
      blocks.push({ kind: BlockKind.Quote, text: quote.join('\n'), level: 0, lang: '', ordered: false, marker: '', indent: 0 });
      continue;
    }
    const ul = line.match(UL);
    if (ul !== null) {
      flushPara();
      blocks.push({
        kind: BlockKind.ListItem, text: ul[2], level: 0, lang: '', ordered: false, marker: '•',
        indent: Math.floor(ul[1].length / 2)
      });
      i++;
      continue;
    }
    const ol = line.match(OL);
    if (ol !== null) {
      flushPara();
      blocks.push({
        kind: BlockKind.ListItem, text: ol[3], level: 0, lang: '', ordered: true, marker: ol[2] + '.',
        indent: Math.floor(ol[1].length / 2)
      });
      i++;
      continue;
    }
    para.push(line);
    i++;
  }
  flushPara();
  return blocks;
}

/** Inline spans: `code`, **bold**, *italic*, [label](url). */
export function parseInline(text: string): InlineSpan[] {
  const out: InlineSpan[] = [];
  let i = 0;
  let plain = '';
  const flush = (): void => {
    if (plain.length > 0) {
      out.push({ kind: InlineKind.Plain, text: plain });
      plain = '';
    }
  };
  while (i < text.length) {
    const c = text.charAt(i);
    if (c === '`') {
      const end = text.indexOf('`', i + 1);
      if (end > i) {
        flush();
        out.push({ kind: InlineKind.Code, text: text.substring(i + 1, end) });
        i = end + 1;
        continue;
      }
    }
    if (c === '*' && i + 1 < text.length && text.charAt(i + 1) === '*') {
      const end = text.indexOf('**', i + 2);
      if (end > i + 1) {
        flush();
        out.push({ kind: InlineKind.Bold, text: text.substring(i + 2, end) });
        i = end + 2;
        continue;
      }
    }
    if (c === '*') {
      const end = text.indexOf('*', i + 1);
      if (end > i + 1 && text.charAt(i + 1) !== ' ') {
        flush();
        out.push({ kind: InlineKind.Italic, text: text.substring(i + 1, end) });
        i = end + 1;
        continue;
      }
    }
    if (c === '[') {
      const close = text.indexOf(']', i + 1);
      if (close > i && close + 1 < text.length && text.charAt(close + 1) === '(') {
        const end = text.indexOf(')', close + 2);
        if (end > close + 1) {
          flush();
          out.push({ kind: InlineKind.Link, text: text.substring(i + 1, close) });
          i = end + 1;
          continue;
        }
      }
    }
    plain += c;
    i++;
  }
  flush();
  return out;
}

/** A one-line summary of a tool's input for the collapsed card. */
export function toolSummary(toolName: string | null, input: Object | null): string {
  if (input === null) {
    return '';
  }
  if (typeof input === 'string') {
    const s = input as string;
    return s.length > 200 ? s.substring(0, 200) + '…' : s;
  }
  try {
    const text = JSON.stringify(input);
    return text.length > 200 ? text.substring(0, 200) + '…' : text;
  } catch (err) {
    return '';
  }
}
