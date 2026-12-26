// Minimal stand-ins for the @kit.* modules the pure-logic .ets files import.
// Only what those files touch at import time (or in the paths under test).

import { randomUUID } from 'node:crypto';

export class TextEncoder {
  encodeInto(s: string): Uint8Array {
    return new Uint8Array(Buffer.from(s, 'utf8'));
  }

  encode(s?: string): Uint8Array {
    return new Uint8Array(Buffer.from(s ?? '', 'utf8'));
  }
}

export class TextDecoder {
  static create(_encoding?: string): TextDecoder {
    return new TextDecoder();
  }

  decodeToString(b: Uint8Array): string {
    return Buffer.from(b.buffer, b.byteOffset, b.byteLength).toString('utf8');
  }
}

export class Base64Helper {
  decodeSync(s: string): Uint8Array {
    return new Uint8Array(Buffer.from(s, 'base64'));
  }

  encodeToStringSync(b: Uint8Array): string {
    return Buffer.from(b.buffer, b.byteOffset, b.byteLength).toString('base64');
  }
}

export const util = {
  generateRandomUUID: (_entropyCache?: boolean): string => randomUUID(),
  TextEncoder,
  TextDecoder,
  Base64Helper,
};
