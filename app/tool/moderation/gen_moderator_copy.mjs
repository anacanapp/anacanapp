#!/usr/bin/env node
// Generates the moderator copy from scripts/i18n/moderator-copy.json (every key, 25 languages; `moderatorText` falls
// back to en like src/lib/moderator-i18n.ts): the text goes to app/assets/i18n/<lang>.json (@copy.moderator.*,
// app/tool/i18n/copy_tables.mjs), app/lib/features/moderation/copy/moderator_copy.g.dart declares the table.
//   node app/tool/moderation/gen_moderator_copy.mjs [--check]
// Re-running reproduces the files byte for byte; --check fails when a committed file is stale.
import { readFileSync, writeFileSync, mkdirSync } from 'node:fs';
import { dirname, join } from 'node:path';
import { fileURLToPath } from 'node:url';
import { emitCopySections, tableEntries } from '../i18n/copy_tables.mjs';

const here = dirname(fileURLToPath(import.meta.url));
const root = join(here, '../../..');
const target = join(root, 'app/lib/features/moderation/copy/moderator_copy.g.dart');
const LANGS = ['az', 'en', 'tr', 'ru', 'de', 'ar', 'ka', 'kk', 'uz', 'zh', 'id', 'fr', 'es', 'pt', 'vi', 'hi', 'ja', 'ko', 'pl', 'nl', 'sv', 'ky', 'et', 'tk', 'uk'];
const lit = (v) => JSON.stringify(v).replace(/\$/g, '\\$');

const copy = JSON.parse(readFileSync(join(root, 'scripts/i18n/moderator-copy.json'), 'utf8'));
const keys = Object.keys(copy.languages.en);
let out = '// GENERATED — do not edit; run node app/tool/moderation/gen_moderator_copy.mjs\n';
out += '// Ported from: scripts/i18n/moderator-copy.json\n';
out += '// The text of every language is in assets/i18n/<lang>.json under @copy.moderator.* (core/i18n/copy_tables.dart).\n\n';
out += "import '../../../core/i18n/copy_tables.dart';\n\n";
out += `const String kModeratorCopyProtocol = ${lit(copy.protocol)};\n\n`;
out += "const CopyTable kModeratorCopyAll = CopyTable('moderator');\n";
const entries = {};
for (const lang of LANGS) {
  const row = copy.languages[lang];
  if (!row) continue;
  entries[lang] = tableEntries('moderator', Object.fromEntries(keys.filter((k) => typeof row[k] === 'string' && row[k] !== '').map((k) => [k, row[k]])));
}

if (process.argv.includes('--check')) {
  let current = '';
  try { current = readFileSync(target, 'utf8'); } catch {}
  if (current !== out) { console.error('moderator_copy.g.dart is stale'); process.exitCode = 1; }
} else {
  mkdirSync(dirname(target), { recursive: true });
  writeFileSync(target, out);
}
emitCopySections('gen_moderator_copy', ['moderator'], entries);
