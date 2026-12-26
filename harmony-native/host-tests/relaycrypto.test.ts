// A3 layer 1 — relay/RelayCrypto.ets, the ArkTS port of android-native
// relay/RelayCrypto.kt (itself a port of shared/lib/relayE2E/crypto.ts).
//
// Two kinds of checks:
//   - pure logic against published vectors (RFC 5869 HKDF, RFC 4231 HMAC, FIPS SHA-256)
//   - byte-for-byte compatibility against the desktop implementation itself
//     (shared/lib/relayE2E/crypto.ts over WebCrypto, the code the Mac runs):
//     routing token, pairing-replaced proof, session keys from the same ECDH
//     keypair, and AES-GCM frames sealed by one side opening on the other.

import test from 'node:test';
import assert from 'node:assert/strict';
import { webcrypto } from 'node:crypto';
import {
  AeadStream,
  ReplayWindow,
  base64UrlDecode,
  base64UrlEncode,
  deriveSessionKeys,
  frameCounter,
  generateKeyPair,
  hkdfSha256,
  hmacSha256,
  isPairingReplaced,
  pairingReplacedProof,
  randomNonce16,
  rawPublicKeyFromDer,
  routingToken,
  sha256,
  utf8Bytes,
  utf8String,
} from '../entry/src/main/ets/relay/RelayCrypto';
import {
  AeadStream as SharedAeadStream,
  deriveRoutingToken,
  deriveSessionKeys as sharedDeriveSessionKeys,
  pairingReplacedProof as sharedPairingReplacedProof,
} from '../../shared/lib/relayE2E/crypto';

const subtle = webcrypto.subtle;

function hex(b: Uint8Array): string {
  return Buffer.from(b).toString('hex');
}

function fromHex(s: string): Uint8Array {
  return new Uint8Array(Buffer.from(s, 'hex'));
}

function b64u(b: Uint8Array): string {
  return Buffer.from(b).toString('base64url');
}

test('utf8 + base64url round-trip every byte value', () => {
  const all = new Uint8Array(256);
  for (let i = 0; i < 256; i++) all[i] = i;
  const enc = base64UrlEncode(all);
  assert.ok(!/[+/=]/.test(enc), 'unpadded base64url only');
  const dec = base64UrlDecode(enc);
  assert.ok(dec !== null);
  assert.deepEqual(dec, all);
  assert.equal(utf8String(utf8Bytes('alma 中继 🔐')), 'alma 中继 🔐');
});

test('base64url decode is tolerant but rejects non-base64', () => {
  const raw = new Uint8Array([0xfb, 0xff, 0xbf]);
  const std = Buffer.from(raw).toString('base64'); // has + and / and =
  assert.deepEqual(base64UrlDecode(std), raw);
  assert.deepEqual(base64UrlDecode(base64UrlEncode(raw)), raw);
  assert.equal(base64UrlDecode('a$b'), null);
  assert.equal(base64UrlDecode('abcde'), null); // length % 4 === 1
});

test('SHA-256 and HMAC-SHA256 match published vectors', () => {
  assert.equal(hex(sha256([utf8Bytes('abc')])),
    'ba7816bf8f01cfea414140de5dae2223b00361a396177a9cb410ff61f20015ad');
  // RFC 4231 test case 2
  const mac = hmacSha256(utf8Bytes('Jefe'), utf8Bytes('what do ya want for nothing?'));
  assert.equal(hex(mac), '5bdcc146bf60754e6a042426089575c75a003f089d2739839dec58b964ec3843');
  // an empty key is 32 zero bytes (as the Kotlin port)
  assert.deepEqual(hmacSha256(new Uint8Array(0), utf8Bytes('x')), hmacSha256(new Uint8Array(32), utf8Bytes('x')));
});

test('HKDF-SHA256 matches RFC 5869 test case 1', () => {
  const ikm = new Uint8Array(22).fill(0x0b);
  const salt = fromHex('000102030405060708090a0b0c');
  const info = fromHex('f0f1f2f3f4f5f6f7f8f9');
  const okm = hkdfSha256(ikm, salt, info, 42);
  assert.equal(hex(okm),
    '3cb25f25faacd57a90434f64d0362f2a2d2d0a90cf1a5a4c5db02d56ecc4c5bf34007208d5b887185865');
});

test('routing token equals the desktop implementation', async () => {
  for (const code of ['A', 'k7Qm2x', 'a'.repeat(43), '连接码-中文']) {
    assert.equal(routingToken(code), await deriveRoutingToken(code), 'code ' + code);
  }
  assert.equal(routingToken('k7Qm2x').length, 22); // 16 bytes unpadded base64url
});

test('pairing-replaced proof equals the desktop implementation', async () => {
  const code = 'code-1234';
  const nonce = randomNonce16();
  assert.equal(utf8String(utf8Bytes(base64UrlEncode(pairingReplacedProof(code, nonce)))),
    await sharedPairingReplacedProof(code, nonce));
  const proof = base64UrlEncode(pairingReplacedProof(code, nonce));
  assert.equal(isPairingReplaced('pairing-replaced', proof, code, nonce), true);
  assert.equal(isPairingReplaced('pairing-replaced', proof, 'other-code', nonce), false);
  assert.equal(isPairingReplaced('pairing-replaced', proof, code, randomNonce16()), false);
  assert.equal(isPairingReplaced('something-else', proof, code, nonce), false);
  assert.equal(isPairingReplaced('pairing-replaced', 'not base64!', code, nonce), false);
});

test('an ephemeral keypair is a 65-byte uncompressed P-256 point', () => {
  const kp = generateKeyPair();
  assert.equal(kp.publicKeyRaw.length, 65);
  assert.equal(kp.publicKeyRaw[0], 4);
  assert.deepEqual(rawPublicKeyFromDer(kp.pubKey.getEncoded().data), kp.publicKeyRaw);
  assert.equal(rawPublicKeyFromDer(new Uint8Array(64)), null);
  assert.equal(rawPublicKeyFromDer(new Uint8Array(65).fill(1)), null);
  assert.equal(randomNonce16().length, 16);
});

test('both sides derive the same four session secrets', () => {
  const a = generateKeyPair();
  const b = generateKeyPair();
  const code = 'k7Qm2x';
  const nA = randomNonce16();
  const nB = randomNonce16();
  const ka = deriveSessionKeys(a, b.publicKeyRaw, code, a.publicKeyRaw, b.publicKeyRaw, nA, nB);
  const kb = deriveSessionKeys(b, a.publicKeyRaw, code, a.publicKeyRaw, b.publicKeyRaw, nA, nB);
  for (const k of ['c2s', 's2c', 'confirmResponder', 'confirmInitiator'] as const) {
    assert.equal(ka[k].length, 32, k);
    assert.deepEqual(ka[k], kb[k], k);
  }
  assert.notDeepEqual(ka.c2s, ka.s2c);
  assert.notDeepEqual(ka.confirmResponder, ka.confirmInitiator);
  // a different code authenticates differently (the MITM guard)
  const wrong = deriveSessionKeys(a, b.publicKeyRaw, 'other', a.publicKeyRaw, b.publicKeyRaw, nA, nB);
  assert.notDeepEqual(wrong.c2s, ka.c2s);
  assert.notDeepEqual(wrong.confirmResponder, ka.confirmResponder);
});

test('session keys equal what the desktop derives from the same keypair', async () => {
  const a = generateKeyPair();
  const b = generateKeyPair();
  const code = 'k7Qm2x';
  const nA = randomNonce16();
  const nB = randomNonce16();
  const our = deriveSessionKeys(a, b.publicKeyRaw, code, a.publicKeyRaw, b.publicKeyRaw, nA, nB);

  // Re-import our stub's private key into WebCrypto as the Mac sees it.
  const priv = (a.priKey as unknown as { __priv: Uint8Array }).__priv;
  const jwk = {
    kty: 'EC',
    crv: 'P-256',
    x: b64u(a.publicKeyRaw.subarray(1, 33)),
    y: b64u(a.publicKeyRaw.subarray(33, 65)),
    d: b64u(priv),
  };
  const privateKey = await subtle.importKey('jwk', jwk, { name: 'ECDH', namedCurve: 'P-256' }, false, ['deriveBits']);
  const theirs = await sharedDeriveSessionKeys({
    privateKey,
    peerPublicKeyRaw: b.publicKeyRaw,
    code,
    initiatorPublicKeyRaw: a.publicKeyRaw,
    responderPublicKeyRaw: b.publicKeyRaw,
    initiatorNonce: nA,
    responderNonce: nB,
  });
  assert.equal(hex(our.confirmResponder), hex(theirs.confirmResponder), 'confirm-r');
  assert.equal(hex(our.confirmInitiator), hex(theirs.confirmInitiator), 'confirm-i');

  // and the desktop's c2s key opens what our c2s key sealed
  const oursC2s = new AeadStream(our.c2s);
  const theirsC2s = new SharedAeadStream(theirs.c2s);
  const frame = await theirsC2s.seal(utf8Bytes('hello from the mac'));
  const opened = oursC2s.open(frame);
  assert.ok(opened !== null);
  assert.equal(utf8String(opened), 'hello from the mac');
});

test('AeadStream round-trip, nonce layout and replay rejection', () => {
  const key = new Uint8Array(32).fill(7);
  const sender = new AeadStream(key);
  const receiver = new AeadStream(key);

  const frames: Uint8Array[] = [];
  for (let i = 0; i < 4; i++) {
    const f = sender.seal(utf8Bytes('msg ' + i));
    frames.push(f);
    assert.equal(frameCounter(f), i, 'counter in nonce');
    assert.deepEqual(f.subarray(0, 4), new Uint8Array([0, 0, 0, 0]), 'nonce prefix is four zero bytes');
    assert.equal(f.length, 12 + 5 + 16, 'nonce || ciphertext || tag');
    const pt = receiver.open(f);
    assert.ok(pt !== null);
    assert.equal(utf8String(pt), 'msg ' + i);
  }

  // the same frame again is a replay: dropped (null), not a session failure
  assert.equal(receiver.open(frames[1]), null);
  // tampering fails authentication (a fresh counter, so it reaches the decrypt)
  const fresh = sender.seal(utf8Bytes('fresh'));
  const bad = new Uint8Array(fresh);
  bad[12] ^= 0x01;
  assert.throws(() => receiver.open(bad), /authentication/);
  // too short fails loudly
  assert.throws(() => receiver.open(new Uint8Array(20)), /too short/);
});

test('open with a gap passes (reordering inside the window), openInOrder rejects it', () => {
  const key = new Uint8Array(32).fill(3);
  const sender = new AeadStream(key);
  const f0 = sender.seal(utf8Bytes('0'));
  const f1 = sender.seal(utf8Bytes('1'));
  const f2 = sender.seal(utf8Bytes('2'));

  const lax = new AeadStream(key);
  assert.equal(utf8String(lax.open(f0)!), '0');
  assert.equal(utf8String(lax.open(f2)!), '2'); // f1 lost
  assert.equal(utf8String(lax.open(f1)!), '1'); // late but inside the window
  assert.equal(lax.open(f1), null); // replay
  assert.equal(lax.open(f0), null); // stale replay

  const strict = new AeadStream(key);
  assert.equal(utf8String(strict.openInOrder(f0)!), '0');
  assert.throws(() => strict.openInOrder(f2), /out of order/);
  assert.equal(utf8String(strict.openInOrder(f1)!), '1');
  assert.equal(strict.openInOrder(f0), null); // before the expected one: replay
});

test('ReplayWindow: 1024-frame sliding window, gaps pass, old counters are stale', () => {
  const w = new ReplayWindow();
  assert.equal(w.fresh(0), true);
  w.accept(0);
  assert.equal(w.fresh(0), false);
  assert.equal(w.fresh(5), true); // gap passes
  w.accept(5);
  assert.equal(w.next, 6);
  assert.equal(w.fresh(4), true); // inside window, not seen
  w.accept(4);
  assert.equal(w.fresh(4), false);
  assert.equal(w.fresh(1024), true);
  w.accept(1024); // next = 1025
  assert.equal(w.fresh(0), false); // 1025 - 0 = 1025 > 1024: stale
  assert.equal(w.fresh(1), true); // 1024 behind: still inside the window
  w.accept(5000); // jump past the window clears the seen slots
  assert.equal(w.next, 5001);
  assert.equal(w.fresh(3976), false); // 1025 behind → stale
  assert.equal(w.fresh(3977), true); // 1024 behind, slot cleared
});
