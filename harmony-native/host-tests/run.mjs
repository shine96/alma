// Bundles each *.test.ts (which imports the real .ets sources) with esbuild
// — mapping the @kit.* modules to stubs — and runs them with `node --test`.

import { build } from 'esbuild';
import { spawnSync } from 'node:child_process';
import { readdirSync, rmSync, mkdirSync } from 'node:fs';
import { dirname, join } from 'node:path';
import { fileURLToPath } from 'node:url';

const here = dirname(fileURLToPath(import.meta.url));
const out = join(here, '.out');
const stubs = join(here, 'stubs');

rmSync(out, { recursive: true, force: true });
mkdirSync(out, { recursive: true });

const entries = readdirSync(here).filter((f) => f.endsWith('.test.ts')).map((f) => join(here, f));

await build({
  entryPoints: entries,
  outdir: out,
  bundle: true,
  platform: 'node',
  format: 'esm',
  target: 'node20',
  sourcemap: false,
  loader: { '.ets': 'ts' },
  resolveExtensions: ['.ets', '.ts', '.js'],
  alias: {
    '@kit.ArkTS': join(stubs, 'kit-arkts.ts'),
    '@kit.NetworkKit': join(stubs, 'kit-network.ts'),
    '@kit.BasicServicesKit': join(stubs, 'kit-basic.ts'),
    '@kit.AbilityKit': join(stubs, 'kit-ability.ts'),
    '@kit.ArkData': join(stubs, 'kit-arkdata.ts'),
    '@kit.ArkUI': join(stubs, 'kit-arkui.ts'),
    '@kit.PerformanceAnalysisKit': join(stubs, 'kit-perf.ts'),
    '@kit.CryptoArchitectureKit': join(stubs, 'kit-crypto.ts'),
  },
  logLevel: 'warning',
});

const files = readdirSync(out).filter((f) => f.endsWith('.test.js')).map((f) => join(out, f));
const res = spawnSync(process.execPath, ['--test', ...files], { stdio: 'inherit' });
process.exit(res.status ?? 1);
