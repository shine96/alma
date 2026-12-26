// Plaintext layout of inner frames inside the E2E AEAD envelope. Port of
// android-native relay/InnerFrame.kt (itself a byte-for-byte port of
// shared/lib/relayE2E/frames.ts):
//
//   JSON    `{...}`   bytes travel as base64url in "b"; every computer understands it
//   binary  0x00 | u32 BE headerLen | header JSON | payload
//           header is the frame without its payload field, plus "$": "b" (raw bytes)
//           or "$": "s" (UTF-8 text) naming the field the payload fills.
//
// Binary goes out only when the desktop answered our `hi` with `bin: 1`, so
// older desktops keep getting JSON. Decoding accepts either form.
// Compression ("z": 1) is NOT offered by this client, so inflate is not
// implemented; a compressed frame is a protocol violation and fails loudly.

import { JObj, asObj, strAt } from '../common/Json';
import { utf8Bytes, utf8String, base64UrlEncode, base64UrlDecode, relayError } from './RelayCrypto';

export interface InnerDecoded {
  header: JObj;
  /** Raw payload bytes when the frame carried "$": "b". */
  bytes: Uint8Array | null;
  /** UTF-8 payload text when the frame carried "$": "s". */
  text: string | null;
}

const MARKER = 0;
const MAX_DECOMPRESSED_FRAME = 64 * 1024 * 1024;

function jsonBytes(obj: JObj): Uint8Array {
  return utf8Bytes(JSON.stringify(obj));
}

/**
 * Encode a frame carrying optional raw binary [bytes] (field "b") or a UTF-8
 * [textPayload] (field "s"). [fields] is copied, never mutated.
 */
export function innerEncode(fields: JObj, binary: boolean, bytes: Uint8Array | null = null,
  textPayload: string | null = null): Uint8Array {
  if (binary && (bytes !== null || textPayload !== null)) {
    const fieldName = bytes !== null ? 'b' : 's';
    const payload = bytes !== null ? bytes : utf8Bytes(textPayload as string);
    const head: JObj = {};
    const keys = Object.keys(fields);
    for (let i = 0; i < keys.length; i++) {
      const k = keys[i];
      const v = fields[k];
      if (v !== null && v !== undefined) {
        head[k] = v;
      }
    }
    head['$'] = fieldName;
    const headBytes = jsonBytes(head);
    const out = new Uint8Array(5 + headBytes.length + payload.length);
    const dv = new DataView(out.buffer);
    dv.setUint8(0, MARKER);
    dv.setUint32(1, headBytes.length, false);
    out.set(headBytes, 5);
    out.set(payload, 5 + headBytes.length);
    return out;
  }
  const all: JObj = {};
  const keys = Object.keys(fields);
  for (let i = 0; i < keys.length; i++) {
    const k = keys[i];
    const v = fields[k];
    if (v !== null && v !== undefined) {
      all[k] = v;
    }
  }
  if (bytes !== null) {
    all['b'] = base64UrlEncode(bytes);
  } else if (textPayload !== null) {
    all['s'] = textPayload;
  }
  return jsonBytes(all);
}

/** Decode either a binary (0x00 …) or a JSON plaintext inner frame; null when empty or not an object. */
export function innerDecode(plaintext: Uint8Array): InnerDecoded | null {
  if (plaintext.length === 0) {
    return null;
  }
  if (plaintext[0] === MARKER) {
    if (plaintext.length < 5) {
      throw relayError('crypto', 'E2E frame header truncated');
    }
    const dv = new DataView(plaintext.buffer, plaintext.byteOffset, plaintext.byteLength);
    const headLen = dv.getUint32(1, false);
    if (headLen < 0 || 5 + headLen > plaintext.length) {
      throw relayError('crypto', 'E2E frame header truncated');
    }
    const obj = asObj(JSON.parse(utf8String(plaintext.subarray(5, 5 + headLen))) as Object);
    if (obj === null) {
      throw relayError('crypto', 'E2E frame header is not an object');
    }
    const payloadOffset = 5 + headLen;
    const payloadLen = plaintext.length - payloadOffset;
    if (strAt(obj, 'z') !== null && numIsOne(obj['z'])) {
      throw relayError('crypto', 'E2E compressed frame received but compression was not negotiated');
    }
    void MAX_DECOMPRESSED_FRAME;
    const field = strAt(obj, '$');
    if (field === 's') {
      return { header: obj, bytes: null, text: utf8String(plaintext.subarray(payloadOffset, plaintext.length)) };
    }
    return {
      header: obj,
      bytes: plaintext.slice(payloadOffset, plaintext.length),
      text: null,
    };
  }
  const parsed = JSON.parse(utf8String(plaintext)) as Object;
  const obj = asObj(parsed);
  if (obj === null) {
    return null;
  }
  const b = strAt(obj, 'b');
  return {
    header: obj,
    bytes: b !== null ? base64UrlDecode(b) : null,
    text: strAt(obj, 's'),
  };
}

function numIsOne(v: Object | null | undefined): boolean {
  return typeof v === 'number' && (v as number) === 1;
}