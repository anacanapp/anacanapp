// Generated copy tables in the per-language dictionaries (Node 22). Dart side: app/lib/core/i18n/copy_tables.dart.
//
// The feature generators (gen_community_copy.mjs, gen_health_text.mjs, ...) used to compile every language's text into
// Dart maps (*.g.dart). They now write it into app/assets/i18n/<lang>.json, so a language's text is only loaded (or
// downloaded) when that language is used:
//
//   flat table  `@copy.<section>.<key>`  -> string
//   pack        `@copy.<section>.<path>` -> string, one entry per string leaf of a nested JSON value (maps, lists,
//               strings): map keys joined by `.`, list indexes as `[i]` (`weeks[2].tips[0]`).
//
// Each generator owns its sections: [writeCopySections] drops every key of those sections from every dictionary, then
// appends the new entries in source order (pack map order is the order of the entries; export.mjs keeps these keys,
// see GENERATED_COPY_SECTIONS, and does not re-sort them). _manifest.json counts are recomputed like export.mjs.
import { createHash } from 'node:crypto';
import { readFileSync, writeFileSync } from 'node:fs';
import { dirname, join } from 'node:path';
import { fileURLToPath } from 'node:url';

const I18N = join(dirname(fileURLToPath(import.meta.url)), '../../assets/i18n');
export const COPY_LANGS = ['az', 'en', 'tr', 'ru', 'de', 'ar', 'ka', 'kk', 'uz', 'zh', 'id', 'fr', 'es', 'pt', 'vi', 'hi', 'ja', 'ko',
  'pl', 'nl', 'sv', 'ky', 'et', 'tk', 'uk'];

/// Every section written by a feature generator (export.mjs keeps their keys when it rebuilds the dictionaries).
export const GENERATED_COPY_SECTIONS = [
  'community.moderation', 'community.blog', 'community.distance.suffix', 'community.distance.strict',
  'maternity.copy', 'maternity.followup',
  'pregnancyloss', 'illness',
  'partner.postpartum', 'partner.missions', 'partner.feature37', 'partner.screens',
  'settings.feature37', 'settings.privacy', 'settings.feedback', 'settings.widgets', 'settings.healthsync',
  'settings.lockoffer', 'settings.promo', 'settings.seasonal',
  'moderator', 'recovery', 'babychat',
  'chat.feature37', 'chat.followup', 'chat.sticker', 'chat.distance',
  'books', 'ttc', 'flow.feature37', 'supermama', 'corporate', 'community.badges',
  'home.plan',
  'search',
];

for (const a of GENERATED_COPY_SECTIONS) {
  for (const b of GENERATED_COPY_SECTIONS) if (a !== b && b.startsWith(`${a}.`)) throw new Error(`COPY_SECTION_NESTED ${a} ${b}`);
}

/// Whether a dictionary key belongs to one of [sections].
export const inSections = (key, sections) => sections.some(section => key.startsWith(`@copy.${section}.`));

/// Leaf path -> string of a pack. Throws on what the Dart side cannot rebuild (other leaf types, empty containers,
/// map keys with `.`, `[`, `]`).
export function flattenPack(value, path = '', out = {}) {
  if (typeof value === 'string') {
    if (!path) throw new Error('COPY_PACK_ROOT_STRING');
    out[path] = value;
  } else if (Array.isArray(value)) {
    if (!value.length) throw new Error(`COPY_PACK_EMPTY_LIST ${path}`);
    value.forEach((item, index) => flattenPack(item, `${path}[${index}]`, out));
  } else if (value && typeof value === 'object') {
    const keys = Object.keys(value);
    if (!keys.length) throw new Error(`COPY_PACK_EMPTY_MAP ${path}`);
    for (const key of keys) {
      if (!key || /[.[\]]/.test(key)) throw new Error(`COPY_PACK_KEY ${path} "${key}"`);
      flattenPack(value[key], path ? `${path}.${key}` : key, out);
    }
  } else {
    throw new Error(`COPY_PACK_LEAF ${path} ${typeof value}`);
  }
  return out;
}

/// Entries of a flat table row (`{key: text}`) under `@copy.<section>.`.
export const tableEntries = (section, row) => Object.fromEntries(Object.entries(row).map(([key, text]) => {
  if (typeof text !== 'string') throw new Error(`COPY_TABLE_VALUE ${section}.${key}`);
  return [`@copy.${section}.${key}`, text];
}));

/// Entries of a pack (`{...}` of one language) under `@copy.<section>.`.
export const packEntries = (section, pack) =>
  Object.fromEntries(Object.entries(flattenPack(pack)).map(([path, text]) => [`@copy.${section}.${path}`, text]));

const sha256 = text => createHash('sha256').update(text, 'utf8').digest('hex');

/// Replaces the keys of [sections] in every dictionary with [entriesByLang] (`{lang: {fullKey: text}}`, every key
/// inside one of [sections]) and refreshes _manifest.json. With `check`, writes nothing and returns the stale files.
export function writeCopySections(sections, entriesByLang, { check = false } = {}) {
  for (const section of sections) {
    if (!GENERATED_COPY_SECTIONS.includes(section)) throw new Error(`COPY_SECTION_UNREGISTERED ${section}`);
  }
  for (const [lang, entries] of Object.entries(entriesByLang)) {
    if (!COPY_LANGS.includes(lang)) throw new Error(`COPY_LANGUAGE_UNKNOWN ${lang}`);
    for (const key of Object.keys(entries)) if (!inSections(key, sections)) throw new Error(`COPY_KEY_OUTSIDE ${lang}:${key}`);
  }
  const stale = [];
  const texts = {};
  for (const lang of COPY_LANGS) {
    const path = join(I18N, `${lang}.json`);
    const before = readFileSync(path, 'utf8');
    texts[lang] = JSON.stringify(layout(JSON.parse(before), sections, entriesByLang[lang] ?? {}));
    if (texts[lang] !== before) {
      stale.push(`assets/i18n/${lang}.json`);
      if (!check) writeFileSync(path, texts[lang]);
    }
  }
  const manifestPath = join(I18N, '_manifest.json');
  const manifestBefore = readFileSync(manifestPath, 'utf8');
  const manifestText = refreshedManifest(manifestBefore, texts);
  if (manifestText !== manifestBefore) {
    stale.push('assets/i18n/_manifest.json');
    if (!check) writeFileSync(manifestPath, manifestText);
  }
  return stale;
}

/// The dictionary with the keys of [sections] replaced by [entries]: first every key outside the generated sections
/// (export.mjs order), then each generated section in GENERATED_COPY_SECTIONS order, its entries in source order. The
/// layout does not depend on which generator ran last.
function layout(map, sections, entries) {
  const bySection = Object.fromEntries(GENERATED_COPY_SECTIONS.map(section => [section, {}]));
  const out = {};
  const sectionOf = key => GENERATED_COPY_SECTIONS.find(section => key.startsWith(`@copy.${section}.`));
  for (const [key, value] of Object.entries(map)) {
    const section = sectionOf(key);
    if (!section) out[key] = value;
    else if (!sections.includes(section)) bySection[section][key] = value;
  }
  for (const [key, value] of Object.entries(entries)) bySection[sectionOf(key)][key] = value;
  for (const section of GENERATED_COPY_SECTIONS) Object.assign(out, bySection[section]);
  return out;
}

/// _manifest.json with the per-language counts of export.mjs recomputed for [texts] (other fields kept).
function refreshedManifest(manifestText, texts) {
  const manifest = JSON.parse(manifestText);
  const inlineKeys = Object.keys(JSON.parse(readFileSync(join(I18N, '_inline_index.json'), 'utf8')));
  const maps = Object.fromEntries(COPY_LANGS.map(lang => [lang, JSON.parse(texts[lang])]));
  const azKeys = Object.keys(maps.az);
  for (const lang of COPY_LANGS) {
    const keys = new Set(Object.keys(maps[lang]));
    const info = manifest.languages[lang];
    Object.assign(info, {
      keys: keys.size,
      missingVsAz: azKeys.filter(key => !keys.has(key)).length,
      extraVsAz: [...keys].filter(key => !maps.az[key]).length,
      inlineTranslated: inlineKeys.filter(key => keys.has(key)).length,
      bytes: Buffer.byteLength(texts[lang]),
      sha256: sha256(texts[lang]),
    });
  }
  return `${JSON.stringify(manifest, null, 1)}\n`;
}

/// CLI tail shared by the generators: writes (or with --check verifies) the sections and reports.
export function emitCopySections(generator, sections, entriesByLang) {
  const check = process.argv.includes('--check');
  const stale = writeCopySections(sections, entriesByLang, { check });
  const count = Object.values(entriesByLang).reduce((sum, entries) => sum + Object.keys(entries).length, 0);
  if (check && stale.length) {
    console.error(`${generator}: dictionaries stale (${sections.join(', ')}):\n  ${stale.join('\n  ')}`);
    process.exitCode = 1;
  } else {
    console.log(`${generator}: ${sections.join(', ')}: ${count} entries in ${Object.keys(entriesByLang).length} dictionaries` +
      `${check ? ' (up to date)' : `, ${stale.length} files written`}`);
  }
}
