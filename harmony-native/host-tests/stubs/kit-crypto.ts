// Host-test stand-in for @kit.CryptoArchitectureKit (cryptoFramework), backed
// by Node's crypto — the same primitives the desktop (WebCrypto) uses. Only the
// synchronous API surface RelayCrypto.ets calls is implemented.

import {
  createCipheriv,
  createDecipheriv,
  createECDH,
  createHash,
  createHmac,
  randomBytes,
} from 'node:crypto';

/** P-256 SubjectPublicKeyInfo header (26 bytes); the last 65 bytes are the point. */
const P256_SPKI_HEADER = Buffer.from([
  0x30, 0x59, 0x30, 0x13, 0x06, 0x07, 0x2a, 0x86, 0x48, 0xce, 0x3d, 0x02, 0x01, 0x06, 0x08,
  0x2a, 0x86, 0x48, 0xce, 0x3d, 0x03, 0x01, 0x07,
]);

function blob(data: Uint8Array) {
  return { data: new Uint8Array(data) };
}

function toBuf(u: Uint8Array): Buffer {
  return Buffer.from(u.buffer, u.byteOffset, u.byteLength);
}

const CryptoMode = {
  ENCRYPT_MODE: 0,
  DECRYPT_MODE: 1,
} as const;

const cryptoFramework = {
  CryptoMode,

  createSymKeyGenerator(algName: string) {
    return {
      convertKeySync(key: { data: Uint8Array }) {
        const k = new Uint8Array(key.data);
        if (algName === 'AES256' && k.length !== 32) {
          throw new Error('AES256 key must be 32 bytes');
        }
        return { __kind: 'sym', algName, data: k };
      },
    };
  },

  createMac(algName: string) {
    let key: Uint8Array = new Uint8Array(0);
    let buf: Buffer = Buffer.alloc(0);
    return {
      initSync(k: { data: Uint8Array }) {
        key = new Uint8Array(k.data);
      },
      updateSync(input: { data: Uint8Array }) {
        buf = Buffer.concat([buf, toBuf(input.data)]);
      },
      doFinalSync() {
        const mac = createHmac('sha256', toBuf(key));
        mac.update(buf);
        return blob(new Uint8Array(mac.digest()));
      },
    };
  },

  createMd(algName: string) {
    let buf: Buffer = Buffer.alloc(0);
    return {
      updateSync(input: { data: Uint8Array }) {
        buf = Buffer.concat([buf, toBuf(input.data)]);
      },
      digestSync() {
        return blob(new Uint8Array(createHash('sha256').update(buf).digest()));
      },
    };
  },

  createRandom() {
    return {
      generateRandomSync(n: number) {
        return blob(new Uint8Array(randomBytes(n)));
      },
    };
  },

  createAsyKeyGenerator(_algName: string) {
    return {
      generateKeyPairSync() {
        const ecdh = createECDH('prime256v1');
        ecdh.generateKeys();
        const pubRaw = new Uint8Array(ecdh.getPublicKey(null, 'uncompressed'));
        const priv = new Uint8Array(ecdh.getPrivateKey());
        return {
          pubKey: { __kind: 'pub', __raw: pubRaw, getEncoded: () => blob(new Uint8Array(Buffer.concat([P256_SPKI_HEADER, toBuf(pubRaw)]))) },
          priKey: { __kind: 'pri', __priv: priv },
        };
      },
      convertKeySync(pub: { data: Uint8Array } | null, _pri: unknown) {
        if (!pub) {
          throw new Error('convertKeySync: pubKey required');
        }
        const der = toBuf(pub.data);
        const raw = der.subarray(der.length - 65);
        if (raw.length !== 65 || raw[0] !== 4) {
          throw new Error('convertKeySync: not a P-256 SPKI');
        }
        const rawCopy = new Uint8Array(raw);
        return {
          pubKey: { __kind: 'pub', __raw: rawCopy, getEncoded: () => blob(new Uint8Array(Buffer.concat([P256_SPKI_HEADER, toBuf(rawCopy)]))) },
          priKey: null,
        };
      },
    };
  },

  createKeyAgreement(_algName: string) {
    return {
      generateSecretSync(priKey: { __priv: Uint8Array }, pubKey: { __raw: Uint8Array }) {
        const ecdh = createECDH('prime256v1');
        ecdh.setPrivateKey(toBuf(priKey.__priv));
        return blob(new Uint8Array(ecdh.computeSecret(toBuf(pubKey.__raw))));
      },
    };
  },

  createCipher(_transformation: string) {
    let mode = 0;
    let key: Buffer = Buffer.alloc(0);
    let iv: Buffer = Buffer.alloc(0);
    let tag: Buffer = Buffer.alloc(0);
    return {
      initSync(opMode: number, symKey: { data: Uint8Array }, spec: { iv: { data: Uint8Array }; authTag: { data: Uint8Array } }) {
        mode = opMode;
        key = toBuf(symKey.data);
        iv = toBuf(spec.iv.data);
        tag = toBuf(spec.authTag.data);
      },
      doFinalSync(input: { data: Uint8Array }) {
        const data = toBuf(input.data);
        if (mode === CryptoMode.ENCRYPT_MODE) {
          const cipher = createCipheriv('aes-256-gcm', key, iv, { authTagLength: 16 });
          const ct = Buffer.concat([cipher.update(data), cipher.final()]);
          // HarmonyOS returns ciphertext || authTag from GCM encryption.
          return blob(new Uint8Array(Buffer.concat([ct, cipher.getAuthTag()])));
        }
        const decipher = createDecipheriv('aes-256-gcm', key, iv, { authTagLength: 16 });
        decipher.setAuthTag(tag);
        const pt = Buffer.concat([decipher.update(data), decipher.final()]);
        return blob(new Uint8Array(pt));
      },
    };
  },
};

export { cryptoFramework };
