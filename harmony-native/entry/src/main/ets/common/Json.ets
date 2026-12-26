// Tolerant JSON access over the objects JSON.parse returns.
// ArkTS has no `any`: every value coming out of JSON.parse is an `Object`
// here, and the typed getters below narrow it the way Android's
// JsonValue.string / .int / .bool / .array / .obj do.

export type JObj = Record<string, Object | null>;

export function isObj(v: Object | null | undefined): boolean {
  return v !== null && v !== undefined && typeof v === 'object' && !Array.isArray(v);
}

export function asObj(v: Object | null | undefined): JObj | null {
  if (isObj(v)) {
    return v as JObj;
  }
  return null;
}

export function parseJson(text: string): Object | null {
  try {
    const v: Object | null = JSON.parse(text) as Object | null;
    return v;
  } catch (err) {
    return null;
  }
}

export function parseObj(text: string): JObj | null {
  return asObj(parseJson(text));
}

export function objAt(o: JObj | null | undefined, key: string): JObj | null {
  if (o === null || o === undefined) {
    return null;
  }
  const v: Object | null | undefined = o[key];
  return asObj(v);
}

export function strAt(o: JObj | null | undefined, key: string): string | null {
  if (o === null || o === undefined) {
    return null;
  }
  const v: Object | null | undefined = o[key];
  if (typeof v === 'string') {
    return v as string;
  }
  return null;
}

export function strOr(o: JObj | null | undefined, key: string, fallback: string): string {
  const v = strAt(o, key);
  return v === null ? fallback : v;
}

export function numAt(o: JObj | null | undefined, key: string): number | null {
  if (o === null || o === undefined) {
    return null;
  }
  const v: Object | null | undefined = o[key];
  if (typeof v === 'number') {
    return v as number;
  }
  return null;
}

export function boolAt(o: JObj | null | undefined, key: string): boolean | null {
  if (o === null || o === undefined) {
    return null;
  }
  const v: Object | null | undefined = o[key];
  if (typeof v === 'boolean') {
    return v as boolean;
  }
  return null;
}

export function boolOr(o: JObj | null | undefined, key: string, fallback: boolean): boolean {
  const v = boolAt(o, key);
  return v === null ? fallback : v;
}

export function arrAt(o: JObj | null | undefined, key: string): Object[] {
  if (o === null || o === undefined) {
    return [];
  }
  const v: Object | null | undefined = o[key];
  if (Array.isArray(v)) {
    return v as Object[];
  }
  return [];
}

export function strArrAt(o: JObj | null | undefined, key: string): string[] {
  const out: string[] = [];
  const a = arrAt(o, key);
  for (let i = 0; i < a.length; i++) {
    const v: Object = a[i];
    if (typeof v === 'string') {
      out.push(v as string);
    }
  }
  return out;
}

export function objArrAt(o: JObj | null | undefined, key: string): JObj[] {
  const out: JObj[] = [];
  const a = arrAt(o, key);
  for (let i = 0; i < a.length; i++) {
    const j = asObj(a[i]);
    if (j !== null) {
      out.push(j);
    }
  }
  return out;
}

/** Shallow merge of two JSON objects (b's keys win). Neither input is changed. */
export function mergeObj(a: JObj | null | undefined, b: JObj | null | undefined): JObj {
  const out: JObj = {};
  if (a !== null && a !== undefined) {
    const keys = Object.keys(a);
    for (let i = 0; i < keys.length; i++) {
      out[keys[i]] = a[keys[i]];
    }
  }
  if (b !== null && b !== undefined) {
    const keys = Object.keys(b);
    for (let i = 0; i < keys.length; i++) {
      out[keys[i]] = b[keys[i]];
    }
  }
  return out;
}

/** A deep copy of a JSON value (objects and arrays cloned, primitives shared). */
export function cloneJson(v: Object | null | undefined): Object | null {
  if (v === null || v === undefined) {
    return null;
  }
  if (Array.isArray(v)) {
    const src = v as Object[];
    const out: (Object | null)[] = [];
    for (let i = 0; i < src.length; i++) {
      out.push(cloneJson(src[i]));
    }
    return out;
  }
  if (isObj(v)) {
    const src = v as JObj;
    const out: JObj = {};
    const keys = Object.keys(src);
    for (let i = 0; i < keys.length; i++) {
      out[keys[i]] = cloneJson(src[keys[i]]);
    }
    return out;
  }
  return v;
}

export function encodeQuery(pairs: string[][]): string {
  const parts: string[] = [];
  for (let i = 0; i < pairs.length; i++) {
    const p = pairs[i];
    if (p.length >= 2) {
      parts.push(encodeURIComponent(p[0]) + '=' + encodeURIComponent(p[1]));
    }
  }
  return parts.length === 0 ? '' : '?' + parts.join('&');
}

export function shorten(text: string, max: number): string {
  if (text.length <= max) {
    return text;
  }
  return text.substring(0, max) + '…';
}

/** One-line pretty print of any JSON value, for tool cards. */
export function jsonSummary(v: Object | null | undefined, max: number): string {
  if (v === null || v === undefined) {
    return '';
  }
  if (typeof v === 'string') {
    return shorten(v as string, max);
  }
  let text = '';
  try {
    text = JSON.stringify(v);
  } catch (err) {
    text = '';
  }
  return shorten(text, max);
}
