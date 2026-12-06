#!/usr/bin/env node
// Remote language files of the Flutter app (Node 22). Runtime: app/lib/core/i18n/i18n_files.dart.
//
//   node app/tool/i18n/remote_packs.mjs           write app/assets/i18n/_remote.json and the deploy dir
//   node app/tool/i18n/remote_packs.mjs --check   exit 1 when _remote.json is stale (writes nothing)
//
// The app bundles only the core languages (CORE) plus the shared files it reads (BUNDLED_SHARED); pubspec.yaml
// lists exactly those files. Every other per-language file of app/assets/i18n/ is downloaded once from
// https://app.anacan.az/app-i18n/<name>.<sha256[0:16]>.json.gz (immutable, content-addressed, gzip -9; the host
// serves static files without compression) and kept decompressed on device. sha256 / bytes are of the
// decompressed JSON, gzBytes of the download.
//
// Outputs (deterministic; the gzip header has no file name and mtime 0, so re-runs are byte-identical):
//   app/assets/i18n/_remote.json   { "<name>": { "file": "<hashed>.json.gz", "sha256": "<hex>", "bytes": n, "gzBytes": n }, … }
//   app/build/app-i18n/            the .json.gz copies to upload (served at /app-i18n/ by the web host;
//                                  build output, not committed; recreated on every run)
// Run it after app/tool/i18n/export.mjs (or any change to a language file).
import { createHash } from 'node:crypto';
import { existsSync, mkdirSync, readdirSync, readFileSync, rmSync, writeFileSync } from 'node:fs';
import { dirname, join, resolve } from 'node:path';
import { constants, gzipSync } from 'node:zlib';
import { fileURLToPath } from 'node:url';

const APP = resolve(dirname(fileURLToPath(import.meta.url)), '../..');
const I18N = join(APP, 'assets/i18n');
const DEPLOY = join(APP, 'build/app-i18n');
const MANIFEST = join(I18N, '_remote.json');
const CHECK = process.argv.includes('--check');

// Keep in sync with kBundledI18nLanguages (lib/core/i18n/i18n_files.dart) and the pubspec.yaml asset list.
const CORE = ['az', 'en', 'ru', 'tr'];
// Shared files the app reads at runtime (bundled).
const BUNDLED_SHARED = ['followup36-content.json', 'parenting-sources.json'];
// Tooling / test files that are never shipped nor uploaded (_remote.json itself is bundled).
const TOOLING = ['_inline_index.json', '_manifest.json', '_remote.json'];

const languageOf = name => /^(?:[a-z0-9-]+\.)?([a-z]{2,3})\.json$/.exec(name)?.[1] ?? null;

/** Splits app/assets/i18n into bundled and remote files; throws on a file nobody classified. */
function classify(names) {
  const bundled = [];
  const remote = [];
  for (const name of [...names].sort()) {
    if (!name.endsWith('.json')) continue;
    if (TOOLING.includes(name)) continue;
    if (BUNDLED_SHARED.includes(name)) { bundled.push(name); continue; }
    const lang = languageOf(name);
    if (!lang) throw new Error(`UNCLASSIFIED_I18N_FILE ${name}: add it to BUNDLED_SHARED or TOOLING in app/tool/i18n/remote_packs.mjs`);
    (CORE.includes(lang) ? bundled : remote).push(name);
  }
  return { bundled, remote };
}

const hashedName = (name, sha) => `${name.replace(/\.json$/, '')}.${sha.slice(0, 16)}.json.gz`;
// zlib's gzip header: mtime 0, no name, fixed OS byte (forced to 255 = unknown so the host OS does not matter).
const gzip = bytes => { const out = gzipSync(bytes, { level: constants.Z_BEST_COMPRESSION, memLevel: 9 }); out[9] = 255; return out; };

const names = readdirSync(I18N);
const { bundled, remote } = classify(names);
const manifest = {};
const copies = [];
for (const name of remote) {
  const bytes = readFileSync(join(I18N, name));
  const sha256 = createHash('sha256').update(bytes).digest('hex');
  const file = hashedName(name, sha256);
  const compressed = gzip(bytes);
  manifest[name] = { file, sha256, bytes: bytes.length, gzBytes: compressed.length };
  copies.push([file, compressed]);
}
const text = `${JSON.stringify(manifest, null, 1)}\n`;
const current = existsSync(MANIFEST) ? readFileSync(MANIFEST, 'utf8') : null;

if (CHECK) {
  if (current !== text) {
    console.error('app/assets/i18n/_remote.json is stale: run `node app/tool/i18n/remote_packs.mjs`');
    process.exit(1);
  }
  console.log(`_remote.json up to date (${remote.length} remote files)`);
  process.exit(0);
}

if (current !== text) writeFileSync(MANIFEST, text);
rmSync(DEPLOY, { recursive: true, force: true });
mkdirSync(DEPLOY, { recursive: true });
let total = 0;
for (const [file, bytes] of copies) {
  writeFileSync(join(DEPLOY, file), bytes);
  total += bytes.length;
}
const bundledBytes = bundled.reduce((sum, name) => sum + readFileSync(join(I18N, name)).length, 0) + Buffer.byteLength(text);
const mb = n => `${(n / 1024 / 1024).toFixed(2)} MB`;
console.log(`_remote.json: ${remote.length} remote files${current === text ? ' (unchanged)' : ' (written)'}`);
console.log(`deploy dir: ${DEPLOY} (${copies.length} files, ${mb(total)}) -> upload to https://app.anacan.az/app-i18n/`);
console.log(`bundled: ${bundled.length + 1} files (${mb(bundledBytes)})`);
