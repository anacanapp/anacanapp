#!/usr/bin/env node
/**
 * Lint ratchet: the repo still carries older lint errors (mostly `any`), so a plain
 * `eslint .` cannot block CI yet. This blocks NEW errors instead: a file may not have more
 * ESLint errors than recorded in scripts/ci/eslint-baseline.json, and a new file must have none.
 *
 *   node scripts/ci/lint-ratchet.mjs           check (CI)
 *   node scripts/ci/lint-ratchet.mjs --update  rewrite the baseline after fixing errors
 *
 * Lower the baseline whenever you fix errors; never raise it to get a red build green.
 */
import { ESLint } from 'eslint';
import { readFileSync, writeFileSync } from 'node:fs';
import path from 'node:path';

const BASELINE = 'scripts/ci/eslint-baseline.json';
const update = process.argv.includes('--update');

const eslint = new ESLint();
const results = await eslint.lintFiles(['.']);
const counts = {};
for (const r of results) {
  if (r.errorCount > 0) counts[path.relative(process.cwd(), r.filePath).split(path.sep).join('/')] = r.errorCount;
}
const total = Object.values(counts).reduce((a, b) => a + b, 0);

if (update) {
  const sorted = Object.fromEntries(Object.entries(counts).sort(([a], [b]) => a.localeCompare(b)));
  writeFileSync(BASELINE, JSON.stringify(sorted, null, 1) + '\n');
  console.log(`Baseline written: ${total} errors in ${Object.keys(sorted).length} files.`);
  process.exit(0);
}

const baseline = JSON.parse(readFileSync(BASELINE, 'utf8'));
const worse = Object.entries(counts).filter(([file, n]) => n > (baseline[file] ?? 0));
if (worse.length) {
  const formatter = await eslint.loadFormatter('stylish');
  const offending = results.filter(r => worse.some(([file]) => r.filePath.endsWith(file)));
  console.log(await formatter.format(offending));
  for (const [file, n] of worse) console.error(`✖ ${file}: ${n} errors (baseline ${baseline[file] ?? 0})`);
  console.error('\nNew lint errors. Fix them (the baseline may only go down).');
  process.exit(1);
}
const baseTotal = Object.values(baseline).reduce((a, b) => a + b, 0);
console.log(`Lint ratchet OK: ${total} errors (baseline ${baseTotal}).`);
if (total < baseTotal) console.log('Errors went down: run with --update to lower the baseline.');
