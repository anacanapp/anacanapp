#!/usr/bin/env node
// Generates the data of the flow home and the TTC section from the React sources:
//   lib/features/ttc/data/ttc_text.g.dart          ← src/data/ttc/<lang>.json (all 25 app languages)
//   lib/features/home_flow/copy/flow_copy.g.dart   ← scripts/i18n/feature37-copy.json (keys the flow/mommy-period ports use)
// The text goes to app/assets/i18n/<lang>.json (pack @copy.ttc.*, table @copy.flow.feature37.*;
// app/tool/i18n/copy_tables.mjs); the .g.dart files declare them.
// Run from the repo root or anywhere:  node app/tool/ttc/gen_flow_data.mjs
// Re-running reproduces the files byte for byte.
import { readFileSync, writeFileSync, readdirSync } from 'node:fs';
import { dirname, join } from 'node:path';
import { fileURLToPath } from 'node:url';
import { emitCopySections, packEntries, tableEntries } from '../i18n/copy_tables.mjs';

const here = dirname(fileURLToPath(import.meta.url));
const root = join(here, '../../..');
const app = join(root, 'app');
const LANGS = ['az', 'en', 'tr', 'ru', 'de', 'ar', 'ka', 'kk', 'uz', 'zh', 'id', 'fr', 'es', 'pt', 'vi', 'hi', 'ja', 'ko', 'pl', 'nl', 'sv', 'ky', 'et', 'tk', 'uk'];
const entries = {};
const add = (lang, values) => Object.assign(entries[lang] ??= {}, values);
const declared = (doc) => `// The text of every language is in assets/i18n/<lang>.json under @copy.${doc}.* (core/i18n/copy_tables.dart).\n\n` +
  "import '../../../core/i18n/copy_tables.dart';\n\n";

// TTC text packs (createFeatureText: own language, else en, else az).
const ttcDir = join(root, 'src/data/ttc');
const files = new Set(readdirSync(ttcDir).filter((f) => f.endsWith('.json')).map((f) => f.replace('.json', '')));
let ttc = '// GENERATED — do not edit; run node app/tool/ttc/gen_flow_data.mjs\n';
ttc += '// Ported from: src/data/ttc/*.json\n' + declared('ttc');
ttc += "const CopyPack kTtcText = CopyPack('ttc');\n";
for (const lang of LANGS) {
  if (!files.has(lang)) continue;
  add(lang, packEntries('ttc', JSON.parse(readFileSync(join(ttcDir, `${lang}.json`), 'utf8'))));
}
writeFileSync(join(app, 'lib/features/ttc/data/ttc_text.g.dart'), ttc);

// feature37 keys used by src/components/flow/*, src/components/mommy/MommyPeriodTracker.tsx.
const KEYS = ['period_banner_title', 'period_banner_body', 'period_title', 'period_body', 'period_tracking_note', 'period_days',
  'period_last', 'period_empty', 'back_mommy', 'period_card_title', 'period_start', 'period_end', 'period_continue', 'period_day_n',
  'period_ask_today', 'period_last_short', 'period_calendar', 'period_saved', 'period_failed', 'reminder_period_start',
  'reminder_period_end', 'reminder_ovulation', 'reminder_fertile_start', 'reminder_fertile_end', 'reminder_pms', 'reminder_pill',
  'cycle_anomaly_badge', 'cycle_anomaly_note', 'cycle_now', 'next_period', 'cycle_day', 'days_left', 'cycle_days',
  'period_days_short', 'forecast_default', 'forecast_learned', 'recent_cycles', 'cycle_len', 'postpartum_note'];
const langs = JSON.parse(readFileSync(join(root, 'scripts/i18n/feature37-copy.json'), 'utf8')).languages;
let copy = '// GENERATED — do not edit; run node app/tool/ttc/gen_flow_data.mjs\n';
copy += '// Ported from: scripts/i18n/feature37-copy.json (flow + mommy period keys)\n' + declared('flow.feature37');
copy += "const CopyTable kFlowFeature37Copy = CopyTable('flow.feature37');\n";
for (const lang of LANGS) {
  const row = langs[lang];
  if (!row) continue;
  add(lang, tableEntries('flow.feature37', Object.fromEntries(KEYS.filter((k) => typeof row[k] === 'string' && row[k] !== '').map((k) => [k, row[k]]))));
}
writeFileSync(join(app, 'lib/features/home_flow/copy/flow_copy.g.dart'), copy);
console.log('wrote ttc_text.g.dart, flow_copy.g.dart');
emitCopySections('gen_flow_data', ['ttc', 'flow.feature37'], entries);
