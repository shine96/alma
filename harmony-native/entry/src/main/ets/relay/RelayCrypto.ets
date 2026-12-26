// E2E crypto for the relay tunnel — a port of android-native relay/
// RelayCrypto.kt, itself a port of shared/lib/relayE2E/crypto.ts. Byte-for-byte
// compatible with the desktop responder (electron/relay-e2e-responder.ts):
//
//   protocol label   alma-relay-e2e/v1
//   ECDH             P-256, uncompressed 65-byte points on the wire
//   KDF              HKDF-SHA256, salt = utf8(connect code)
//   AEAD             AES-256-GCM, nonce = 4 zero bytes || BE u64 counter
//   routing token    HKDF(ikm: utf8(code), salt: "alma-relay-e2e/v1/routing", 16 bytes)

import { cryptoFramework } from '@kit.CryptoArchitectureKit';
import { util } from '@kit.ArkTS';

export const PROTOCOL_LABEL = 'alma-relay-e2e/v1';
export const PAIRING_REPLACED = 'pairing-replaced';

/** The error kinds of the tunnel, as one class with a kind tag (ArkTS: no sealed classes). */
export class RelayError extends Error {
  kind: string;

  constructor(kind: string, message: string) {
    super(message);
    this.name = 'RelayError';
    this.kind = kind;
  }
}

export function relayError(kind: string, message: string): RelayError {
  return new RelayError(kind, message);
}

// ---------------------------------------------------------------------------
// Bytes and base64url (pure logic — host-testable)
// ---------------------------------------------------------------------------

const textEncoder = new util.TextEncoder();
const textDecoder = util.TextDecoder.create('utf-8');
const base64 = new util.Base64Helper();

export function utf8Bytes(s: string): Uint8Array {
  return new Uint8Array(textEncoder.encodeInto(s));
}

export function utf8String(b: Uint8Array): string {
  return textDecoder.decodeToString(b);
}

const B64: string = 'ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789-_';

/** Unpadded base64url — what the phone always emits. */
export function base64UrlEncode(data: Uint8Array): string {
  let out = '';
  for (let i = 0; i < data.length; i += 3) {
    const b0 = data[i];
    const b1 = i + 1 < data.length ? data[i + 1] : -1;
    const b2 = i + 2 < data.length ? data[i + 2] : -1;
    out += B64.charAt(b0 >> 2);
    out += B64.charAt(((b0 & 0x03) << 4) | (b1 >= 0 ? b1 >> 4 : 0));
    if (b1 >= 0) {
      out += B64.charAt(((b1 & 0x0f) << 2) | (b2 >= 0 ? b2 >> 6 : 0));
    }
    if (b2 >= 0) {
      out += B64.charAt(b2 & 0x3f);
    }
  }
  return out;
}

/** Tolerant: accepts base64url and standard base64, padded or not. Null when the text is not valid base64. */
export function base64UrlDecode(text: string): Uint8Array | null {
  let s = text.replace(/-/g, '+').replace(/_/g, '/').replace(/=+$/, '');
  if (!/^[A-Za-z0-9+/]*$/.test(s)) {
    return null;
  }
  if (s.length % 4 === 1) {
    return null;
  }
  while (s.length % 4 !== 0) {
    s += '=';
  }
  try {
    return new Uint8Array(base64.decodeSync(s));
  } catch (e) {
    return null;
  }
}

export function timingSafeEqual(a: Uint8Array, b: Uint8Array): boolean {
  if (a.length !== b.length) {
    return false;
  }
  let diff = 0;
  for (let i = 0; i < a.length; i++) {
    diff = diff | (a[i] ^ b[i]);
  }
  return diff === 0;
}

export function concatBytes(parts: Uint8Array[]): Uint8Array {
  let total = 0;
  for (let i = 0; i < parts.length; i++) {
    total += parts[i].length;
  }
  const out = new Uint8Array(total);
  let at = 0;
  for (let i = 0; i < parts.length; i++) {
    out.set(parts[i], at);
    at += parts[i].length;
  }
  return out;
}

/** RFC 5869 HKDF-SHA256. An empty salt is HashLen zero bytes. */
export function hkdfSha256(ikm: Uint8Array, salt: Uint8Array, info: Uint8Array, length: number): Uint8Array {
  const effective = salt.length === 0 ? new Uint8Array(32) : salt;
  const prk = hmacSha256(effective, ikm);
  const out: number[] = [];
  let t = new Uint8Array(0);
  let i = 1;
  while (out.length < length) {
    t = hmacSha256(prk, concatBytes([t, info, new Uint8Array([i])]));
    for (let k = 0; k < t.length && out.length < length; k++) {
      out.push(t[k]);
    }
    i += 1;
  }
  return new Uint8Array(out);
}

/** HMAC-SHA256 through the platform Mac; empty key = 32 zero bytes (as the Kotlin port). */
export function hmacSha256(key: Uint8Array, data: Uint8Array): Uint8Array {
  const effective = key.length === 0 ? new Uint8Array(32) : key;
  const macKey = cryptoFramework.createSymKeyGenerator('HMAC').convertKeySync({ data: effective });
  const mac = cryptoFramework.createMac('SHA256');
  mac.initSync(macKey);
  mac.updateSync({ data: data });
  return new Uint8Array(mac.doFinalSync().data);
}

export function sha256(parts: Uint8Array[]): Uint8Array {
  const md = cryptoFramework.createMd('SHA256');
  md.updateSync({ data: concatBytes(parts) });
  return new Uint8Array(md.digestSync().data);
}

/** The `err` a Mac answers with for a code it replaced. */
export function pairingReplacedProof(code: string, nonce: Uint8Array): Uint8Array {
  return hmacSha256(utf8Bytes(code), concatBytes([utf8Bytes('alma-pairing-replaced'), nonce]));
}

export function isPairingReplaced(message: string, proofB64: string, code: string, nonce: Uint8Array): boolean {
  if (message !== PAIRING_REPLACED) {
    return false;
  }
  const proof = base64UrlDecode(proofB64);
  if (proof === null) {
    return false;
  }
  return timingSafeEqual(proof, pairingReplacedProof(code, nonce));
}

/** Routing token: put in the relay URL path in place of the raw connect code. */
export function routingToken(code: string): string {
  const salt = utf8Bytes(PROTOCOL_LABEL + '/routing');
  return base64UrlEncode(hkdfSha256(utf8Bytes(code), salt, new Uint8Array(0), 16));
}

// ---------------------------------------------------------------------------
// Replay window (pure logic — host-testable): a DTLS/IPsec-style sliding window
// (yetone/alma-relay#2). Counters before `next - SIZE` are stale; gaps pass.
// ---------------------------------------------------------------------------

export class ReplayWindow {
  /** One past the newest accepted counter. */
  next: number = 0;
  private seen: Uint32Array = new Uint32Array(ReplayWindow.SIZE / 32);

  fresh(c: number): boolean {
    // Counters are treated as unsigned 32-bit; JS numbers hold them exactly.
    if (c >= this.next) {
      return true;
    }
    if (this.next - c > ReplayWindow.SIZE) {
      return false;
    }
    const i = this.slot(c);
    return (this.seen[i >> 5] & (1 << (i % 32))) === 0;
  }

  /** Record [c], which passed [fresh] and authenticated. */
  accept(c: number): void {
    if (c >= this.next) {
      if (c - this.next >= ReplayWindow.SIZE) {
        this.seen.fill(0);
      } else {
        let n = this.next;
        while (n !== c) {
          const i = this.slot(n);
          this.seen[i >> 5] = this.seen[i >> 5] & ~(1 << (i % 32));
          n += 1;
        }
      }
      this.next = c + 1;
    }
    const i = this.slot(c);
    this.seen[i >> 5] = this.seen[i >> 5] | (1 << (i % 32));
  }

  private slot(c: number): number {
    return c % ReplayWindow.SIZE;
  }

  static readonly SIZE = 1024;
}

// ---------------------------------------------------------------------------
// ECDH P-256
// ---------------------------------------------------------------------------

/** Uncompressed X9.63 point: 0x04 || X(32) || Y(32). */
export function rawPublicKeyFromDer(der: Uint8Array): Uint8Array | null {
  if (der.length === 65 && der[0] === 4) {
    return der;
  }
  // A P-256 SPKI is 26 header bytes + the 65-byte point; take the last 65.
  if (der.length < 65 || der[der.length - 65] !== 4) {
    return null;
  }
  return der.subarray(der.length - 65, der.length);
}

/** The fixed SPKI header of P-256: wraps a raw point so the platform can import it. */
const P256_SPKI_HEADER: number[] = [
  0x30, 0x59, 0x30, 0x13, 0x06, 0x07, 0x2a, 0x86, 0x48, 0xce, 0x3d, 0x02, 0x01, 0x06, 0x08,
  0x2a, 0x86, 0x48, 0xce, 0x3d, 0x03, 0x01, 0x07,
];

export function publicKeyFromRaw(raw: Uint8Array): cryptoFramework.PubKey {
  if (raw.length !== 65 || raw[0] !== 4) {
    throw relayError('crypto', 'Bad peer public key');
  }
  const spki = concatBytes([new Uint8Array(P256_SPKI_HEADER), raw]);
  return cryptoFramework.createAsyKeyGenerator('ECC256').convertKeySync({ data: spki }, null).pubKey;
}

export function rawPublicKeyOf(pub: cryptoFramework.PubKey): Uint8Array {
  const der = new Uint8Array(pub.getEncoded().data);
  const raw = rawPublicKeyFromDer(der);
  if (raw === null) {
    throw relayError('crypto', 'Bad local public key');
  }
  return raw;
}

export function randomNonce16(): Uint8Array {
  return new Uint8Array(cryptoFramework.createRandom().generateRandomSync(16).data);
}

/** An ephemeral ECDH keypair; raw = the 65-byte uncompressed public point on the wire. */
export class EphemeralKeyPair {
  priKey: cryptoFramework.PriKey;
  pubKey: cryptoFramework.PubKey;
  publicKeyRaw: Uint8Array;

  constructor(priKey: cryptoFramework.PriKey, pubKey: cryptoFramework.PubKey, publicKeyRaw: Uint8Array) {
    this.priKey = priKey;
    this.pubKey = pubKey;
    this.publicKeyRaw = publicKeyRaw;
  }
}

export function generateKeyPair(): EphemeralKeyPair {
  const kp = cryptoFramework.createAsyKeyGenerator('ECC256').generateKeyPairSync();
  return new EphemeralKeyPair(kp.priKey, kp.pubKey, rawPublicKeyOf(kp.pubKey));
}

export interface SessionKeys {
  c2s: Uint8Array;
  s2c: Uint8Array;
  confirmResponder: Uint8Array;
  confirmInitiator: Uint8Array;
}

/**
 * Derive the four session secrets from the ECDH shared secret, the connect code
 * (HKDF salt — what authenticates the handshake), and the full transcript.
 * Public keys and nonces are passed by role (initiator/responder).
 */
export function deriveSessionKeys(
  keyPair: EphemeralKeyPair,
  peerPublicKeyRaw: Uint8Array,
  code: string,
  initiatorPublicKeyRaw: Uint8Array,
  responderPublicKeyRaw: Uint8Array,
  initiatorNonce: Uint8Array,
  responderNonce: Uint8Array,
): SessionKeys {
  const peer = publicKeyFromRaw(peerPublicKeyRaw);
  const ka = cryptoFramework.createKeyAgreement('ECC256');
  const ikm = new Uint8Array(ka.generateSecretSync(keyPair.priKey, peer).data);
  const transcript = sha256([
    utf8Bytes(PROTOCOL_LABEL),
    initiatorPublicKeyRaw,
    responderPublicKeyRaw,
    initiatorNonce,
    responderNonce,
  ]);
  const salt = utf8Bytes(code);
  const c2s = hkdfSha256(ikm, salt, concatBytes([utf8Bytes('c2s|'), transcript]), 32);
  const s2c = hkdfSha256(ikm, salt, concatBytes([utf8Bytes('s2c|'), transcript]), 32);
  const confirmResponder = hkdfSha256(ikm, salt, concatBytes([utf8Bytes('confirm-r|'), transcript]), 32);
  const confirmInitiator = hkdfSha256(ikm, salt, concatBytes([utf8Bytes('confirm-i|'), transcript]), 32);
  return { c2s: c2s, s2c: s2c, confirmResponder: confirmResponder, confirmInitiator: confirmInitiator };
}

// ---------------------------------------------------------------------------
// AES-256-GCM frame stream. Frame layout: nonce(12) || ciphertext || tag(16).
// ---------------------------------------------------------------------------

/** The counter in a sealed frame's nonce (bytes 4-11, big-endian). */
export function frameCounter(frame: Uint8Array): number {
  let c = 0;
  for (let i = 4; i < 12; i++) {
    c = c * 256 + frame[i];
  }
  return c;
}

function gcmSpec(iv: Uint8Array, tag: Uint8Array): cryptoFramework.GcmParamsSpec {
  return {
    algName: 'GcmParamsSpec',
    iv: { data: iv },
    aad: { data: new Uint8Array(0) },
    authTag: { data: tag },
  };
}

/**
 * One direction of AEAD traffic. The counter is the nonce suffix (never reused
 * under one key); the receiving side keeps a replay window. A stream lives for
 * one handshake, so new keys always come with a new window.
 */
export class AeadStream {
  private key: cryptoFramework.SymKey;
  private counter: number = 0;
  private window: ReplayWindow = new ReplayWindow();

  constructor(key: Uint8Array) {
    this.key = cryptoFramework.createSymKeyGenerator('AES256').convertKeySync({ data: key });
  }

  seal(plaintext: Uint8Array): Uint8Array {
    const nonce = new Uint8Array(12);
    let c = this.counter;
    for (let i = 11; i >= 4; i--) {
      nonce[i] = c % 256;
      c = Math.floor(c / 256);
    }
    this.counter += 1;
    const cipher = cryptoFramework.createCipher('AES256|GCM|NoPadding');
    cipher.initSync(cryptoFramework.CryptoMode.ENCRYPT_MODE, this.key, gcmSpec(nonce, new Uint8Array(16)));
    // The platform appends the 16-byte tag to the ciphertext, as the frame wants it.
    const sealed = new Uint8Array(cipher.doFinalSync({ data: plaintext }).data);
    return concatBytes([nonce, sealed]);
  }

  /**
   * Decrypt one frame, or null for a replay: a frame whose counter was already
   * accepted, or is older than the window. A replay is dropped, never fails
   * the session (that would hand the relay a kill switch).
   */
  open(frame: Uint8Array): Uint8Array | null {
    if (frame.length < 12 + 16) {
      throw relayError('crypto', 'E2E frame too short');
    }
    const c = frameCounter(frame);
    if (!this.window.fresh(c)) {
      return null;
    }
    const nonce = frame.subarray(0, 12);
    const tag = frame.subarray(frame.length - 16, frame.length);
    const ct = frame.subarray(12, frame.length - 16);
    let pt: Uint8Array;
    try {
      const cipher = cryptoFramework.createCipher('AES256|GCM|NoPadding');
      cipher.initSync(cryptoFramework.CryptoMode.DECRYPT_MODE, this.key, gcmSpec(nonce, tag));
      pt = new Uint8Array(cipher.doFinalSync({ data: ct }).data);
    } catch (e) {
      throw relayError('crypto', 'E2E frame failed authentication');
    }
    // Checked again: another open of the same frame may have finished meanwhile.
    if (!this.window.fresh(c)) {
      return null;
    }
    this.window.accept(c);
    return pt;
  }

  /**
   * [open] that also requires the frames numbered 0, 1, 2… with none missing:
   * a frame lost on the way fails the next one. A frame from before the
   * expected one is a replay: null, as with [open].
   */
  openInOrder(frame: Uint8Array): Uint8Array | null {
    if (frame.length < 12 + 16) {
      throw relayError('crypto', 'E2E frame too short');
    }
    const got = frameCounter(frame);
    const next = this.window.next;
    if (got > next) {
      throw relayError('crypto', 'E2E frame out of order (expected #' + next + ', got #' + got + ')');
    }
    return this.open(frame);
  }

  /** The counter in a sealed frame's nonce (bytes 4-11, big-endian). */
  static counterOf(frame: Uint8Array): number {
    return frameCounter(frame);
  }
}
