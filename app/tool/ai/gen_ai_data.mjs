#!/usr/bin/env node
// Generates the data of the AI chat and baby chat ports from the React sources:
//   lib/features/baby_chat/data/baby_chat_text.g.dart  ← src/data/baby-chat/<lang>.json (all app languages); the text
//                                                         goes to app/assets/i18n/<lang>.json (pack @copy.babychat.*,
//                                                         app/tool/i18n/copy_tables.mjs), the .g.dart declares it
//   lib/features/ai_chat/copy/ai_copy.g.dart            ← scripts/i18n/feature37-copy.json (keys the AI chat uses)
// Run from anywhere:  node app/tool/ai/gen_ai_data.mjs   (re-running reproduces the files byte for byte)
import { readFileSync, writeFileSync, readdirSync, mkdirSync } from 'node:fs';
import { dirname, join } from 'node:path';
import { fileURLToPath } from 'node:url';
import { emitCopySections, packEntries } from '../i18n/copy_tables.mjs';

const here = dirname(fileURLToPath(import.meta.url));
const root = join(here, '../../..');
const app = join(root, 'app');
const LANGS = ['az', 'en', 'tr', 'ru', 'de', 'ar', 'ka', 'kk', 'uz', 'zh', 'id', 'fr', 'es', 'pt', 'vi', 'hi', 'ja', 'ko', 'pl', 'nl', 'sv', 'ky', 'et', 'tk', 'uk'];
const lit = (v) => JSON.stringify(v).replace(/\$/g, '\\$');

const dir = join(root, 'src/data/baby-chat');
const files = new Set(readdirSync(dir).filter((f) => f.endsWith('.json')).map((f) => f.replace('.json', '')));
const babyLangs = LANGS.filter((lang) => files.has(lang));
const entries = Object.fromEntries(babyLangs.map((lang) => [lang, packEntries('babychat', JSON.parse(readFileSync(join(dir, `${lang}.json`), 'utf8')))]));
let out = '// GENERATED — do not edit; run node app/tool/ai/gen_ai_data.mjs\n';
out += '// Ported from: src/data/baby-chat/*.json\n';
out += '// The text of every language is in assets/i18n/<lang>.json under @copy.babychat.* (core/i18n/copy_tables.dart).\n\n';
out += "import '../../../core/i18n/copy_tables.dart';\n\n";
out += '/// `BabyChatText` per app language (same shape as az.json).\n';
out += "const CopyPack kBabyChatText = CopyPack('babychat');\n\n";
out += '/// The languages with their own `src/data/baby-chat/<lang>.json`.\n';
out += `const List<String> kBabyChatLanguages = [${babyLangs.map((l) => `'${l}'`).join(', ')}];\n`;
mkdirSync(join(app, 'lib/features/baby_chat/data'), { recursive: true });
writeFileSync(join(app, 'lib/features/baby_chat/data/baby_chat_text.g.dart'), out);

const KEYS = ['ai_partner_welcome', 'pm_ata_ai', 'ai_pq_flow_1', 'ai_pq_flow_2', 'ai_pq_support', 'ai_pq_birth', 'ai_pq_bag',
  'ai_pq_crying', 'ai_pq_night', 'ai_pq_postpartum'];
const langs = JSON.parse(readFileSync(join(root, 'scripts/i18n/feature37-copy.json'), 'utf8')).languages;
let copy = '// GENERATED — do not edit; run node app/tool/ai/gen_ai_data.mjs\n';
copy += '// Ported from: scripts/i18n/feature37-copy.json (AI chat keys)\n// ignore_for_file: lines_longer_than_80_chars\n\n';
copy += 'const Map<String, Map<String, String>> kAiFeature37Copy = {\n';
for (const lang of LANGS) {
  const row = langs[lang];
  if (!row) continue;
  copy += `  ${lit(lang)}: {${KEYS.filter((k) => typeof row[k] === 'string' && row[k] !== '').map((k) => `${lit(k)}: ${lit(row[k])}`).join(', ')}},\n`;
}
copy += '};\n';
mkdirSync(join(app, 'lib/features/ai_chat/copy'), { recursive: true });
writeFileSync(join(app, 'lib/features/ai_chat/copy/ai_copy.g.dart'), copy);
console.log('wrote baby_chat_text.g.dart, ai_copy.g.dart');
emitCopySections('gen_ai_data', ['babychat'], entries);
