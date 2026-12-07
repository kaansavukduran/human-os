#!/usr/bin/env node
// Screen matrix for the Flutter web build (Q001; AIONIA §14.10/§14.11): open
// every main screen for real in Chromium at phone, tablet and desktop sizes,
// in English and Turkish, with the Matrix, Axolotl and Trans palettes and with
// 2× text, and report PASS / FAIL / NOT TESTED per cell. It is a report: the
// exit code is 0 even when cells fail (non-zero only when the tool itself
// cannot run).
//
// Usage: node tools/flutter_screen_matrix.mjs [--build <dir>] [--debug-build <dir>] [--out <dir>]
//   --build        release web build (default human_health_os/build/web)
//   --debug-build  `flutter build web --debug` of the same revision. Flutter
//                  reports layout overflow ("A RenderFlex overflowed") only in
//                  debug builds, so the overflow check runs there; without it
//                  that check is NOT TESTED in every cell.
//   --out          default reports/runtime/screen-matrix/<rev12>
// Shares the server, semantics enable and navigation approach of
// tools/flutter_web_smoke.mjs.
import { createServer } from 'node:http';
import { readFile, stat, mkdir, writeFile } from 'node:fs/promises';
import { extname, join, resolve } from 'node:path';
import { createHash } from 'node:crypto';
import { gzipSync } from 'node:zlib';
import { execFileSync } from 'node:child_process';
import { chromium } from '@playwright/test';

const arg = (name, fallback) => {
  const i = process.argv.indexOf(name);
  return i > 0 && process.argv[i + 1] ? process.argv[i + 1] : fallback;
};
const gitRev = (() => { try { return execFileSync('git', ['rev-parse', 'HEAD'], { encoding: 'utf8' }).trim(); } catch { return 'unknown'; } })();
const gitDirty = (() => { try { return execFileSync('git', ['status', '--porcelain', '--', '.', ':!reports', ':!evidence'], { encoding: 'utf8' }).trim() !== ''; } catch { return null; } })();
const releaseRoot = resolve(arg('--build', 'human_health_os/build/web'));
const debugRoot = arg('--debug-build', null) ? resolve(arg('--debug-build')) : null;
const out = resolve(arg('--out', `reports/runtime/screen-matrix/${gitRev.slice(0, 12)}`));
const cacheDir = arg('--cache', null) ? resolve(arg('--cache')) : null;
const sha256 = async (f) => createHash('sha256').update(await readFile(f)).digest('hex');
await mkdir(out, { recursive: true });
if (cacheDir) await mkdir(cacheDir, { recursive: true });

// ---- static server (same as flutter_web_smoke.mjs) -------------------------
const TYPES = { '.html': 'text/html', '.js': 'text/javascript', '.mjs': 'text/javascript', '.json': 'application/json', '.wasm': 'application/wasm', '.png': 'image/png', '.otf': 'font/otf', '.ttf': 'font/ttf', '.css': 'text/css', '.symbols': 'application/octet-stream', '.frag': 'application/octet-stream' };
const serve = async (root) => {
  const server = createServer(async (req, res) => {
    try {
      let p = join(root, decodeURIComponent(new URL(req.url, 'http://x').pathname));
      if ((await stat(p).catch(() => null))?.isDirectory()) p = join(p, 'index.html');
      const body = await readFile(p);
      res.writeHead(200, { 'content-type': TYPES[extname(p)] ?? 'application/octet-stream' });
      res.end(body);
    } catch {
      res.writeHead(404).end();
    }
  });
  await new Promise((r) => server.listen(0, '127.0.0.1', r));
  return { server, base: `http://127.0.0.1:${server.address().port}/` };
};

// ---- the matrix -------------------------------------------------------------
// Touch sizes present a phone/tablet browser (Android Chrome user agent, touch,
// mobile viewport), so Flutter picks the platform such a device would get.
const ANDROID_UA = 'Mozilla/5.0 (Linux; Android 14; Pixel 8) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/140.0.0.0 Mobile Safari/537.36';
const ANDROID_TABLET_UA = 'Mozilla/5.0 (Linux; Android 14; Pixel Tablet) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/140.0.0.0 Safari/537.36';
const VIEWPORTS = {
  'small-phone': { width: 320, height: 640, touch: true, ua: ANDROID_UA },
  phone: { width: 390, height: 844, touch: true, ua: ANDROID_UA },
  'tablet-portrait': { width: 820, height: 1180, touch: true, ua: ANDROID_TABLET_UA },
  'tablet-landscape': { width: 1180, height: 820, touch: true, ua: ANDROID_TABLET_UA },
  desktop: { width: 1440, height: 900, touch: false, ua: null },
  // Q008: desktop windows narrow enough for the compact (80 dp) rail.
  'compact-840': { width: 840, height: 900, touch: false, ua: null },
  'compact-1000': { width: 1000, height: 900, touch: false, ua: null },
};
const LOCALES = ['en-US', 'tr-TR'];
// [id, navigation item, heading, kind]; kind: tab (primary), area (More), settings.
const SCREENS = {
  'en-US': [
    ['Today', 'Today', 'Today', 'tab'],
    ['Timeline', 'Timeline', 'Timeline', 'tab'],
    ['Labs', 'Labs', 'Labs', 'tab'],
    ['Medications', 'Medications', 'Medicines and supplements', 'tab'],
    ['Nutrition', 'Nutrition', 'Nutrition', 'area'],
    ['Activity', 'Activity', 'Activity', 'area'],
    ['Conditions', 'Conditions', 'Conditions and symptoms', 'area'],
    ['Preventive', 'Preventive', 'Vaccinations, screenings, check-ups', 'area'],
    ['Documents', 'Documents', 'Documents', 'area'],
    ['Learn', 'Learn', 'Learn', 'area'],
    ['Settings', 'Settings', 'Settings', 'settings'],
  ],
  'tr-TR': [
    ['Today', 'Bugün', 'Bugün', 'tab'],
    ['Timeline', 'Zaman çizelgesi', 'Zaman çizelgesi', 'tab'],
    ['Labs', 'Tahliller', 'Tahliller', 'tab'],
    ['Medications', 'İlaçlar', 'İlaçlar ve takviyeler', 'tab'],
    ['Nutrition', 'Beslenme', 'Beslenme', 'area'],
    ['Activity', 'Aktivite', 'Aktivite', 'area'],
    ['Conditions', 'Durumlar', 'Durumlar ve belirtiler', 'area'],
    ['Preventive', 'Koruyucu', 'Aşılar, taramalar, kontroller', 'area'],
    ['Documents', 'Belgeler', 'Belgeler', 'area'],
    ['Learn', 'Öğren', 'Öğren', 'area'],
    ['Settings', 'Ayarlar', 'Ayarlar', 'settings'],
  ],
};
// Settings has one heading level per section (U035): its first is the
// light-or-dark section's title (U038: the most used first).
const SETTINGS_FIRST_HEADING = { 'en-US': 'Light or dark', 'tr-TR': 'Açık veya koyu' };
const MORE = { 'en-US': 'More', 'tr-TR': 'Diğer' };
// The back button is named once (R016: Flutter's Android icon label, which
// repeated the tooltip as "Back Back", is removed by the app theme).
const BACK = { 'en-US': /^Back$/, 'tr-TR': /^Geri$/ };
// The buttons of a sheet's pinned bar (SheetFrame: Save and Cancel; U044).
const SHEET_BAR = { 'en-US': '^(Save|Cancel)$', 'tr-TR': '^(Kaydet|Vazgeç)$' };
const SHEET_SAVE = { 'en-US': '^Save( correction)?$', 'tr-TR': '^(Kaydet|Düzeltmeyi kaydet)$' };
const ALL = SCREENS['en-US'].map(([id]) => id);
// One group = one page load; its cells are visited in order.
const GROUPS = [];
for (const vp of Object.keys(VIEWPORTS).filter((v) => !v.startsWith('compact-'))) for (const locale of LOCALES) GROUPS.push({ variant: 'base', vp, locale, screens: ALL });
for (const palette of ['Matrix', 'Axolotl', 'Trans']) for (const vp of ['phone', 'desktop']) GROUPS.push({ variant: `palette-${palette.toLowerCase()}`, palette, vp, locale: 'en-US', screens: ['Settings', 'Today'] });
// 2× text through the browser's font size (the root font size Flutter web
// reads as its text scale), as a person with a large browser font gets.
for (const locale of LOCALES) GROUPS.push({ variant: 'text-2x', fontSize: '32px', ref: 'base', vp: 'small-phone', locale, screens: ALL });
// Q002/Q003: sheets, sub-pages and deep sections that a screen's first view
// does not show: the Labs add sheet, "More from the report", "Same test over
// time" (F004-S4), Settings palettes, app lock and About Human OS (U032), and
// the restore-from-file entry of Today's "Your data" card; Q004 (after
// U036–U038): the lab sheet with a field's "What to type here" open, the
// dose sheet a Medications card's "I took it" opens, and a Timeline record's
// sheet with its Details open. At 320x640 (1× and
// 2× text) and on the desktop, in both languages.
const EXTRA_IDS = [
  'Labs: add sheet',
  'Labs: field details',
  'Labs: more from the report',
  'Labs: same test over time',
  'Medications: I took it',
  'Timeline: record details',
  'Settings: palettes',
  'Settings: app lock',
  'Settings: about',
  'Today: restore from file',
];
for (const locale of LOCALES) {
  GROUPS.push({ variant: 'sheets', vp: 'small-phone', locale, screens: EXTRA_IDS });
  GROUPS.push({ variant: 'sheets', vp: 'desktop', locale, screens: EXTRA_IDS });
  GROUPS.push({ variant: 'sheets-text-2x', fontSize: '32px', ref: 'sheets', vp: 'small-phone', locale, screens: EXTRA_IDS });
}
// Q005 (after U041): the empty states that now name the first step, the
// empty visit summary, the weight card's empty state, the how-to without
// numbers, the Timeline switch with its help line, and first run, Summary
// and Derived in the reading column (their titles wrap at 2× text). Each
// group starts on a fresh page, so first run is still showing and every
// area is empty. At 320x640 (1× and 2× text) and on the desktop.
const U041_IDS = [
  'First run: welcome',
  'First run: look',
  'Nutrition: empty',
  'Activity: empty',
  'Conditions: empty',
  'Preventive: empty',
  'Documents: empty',
  'Today: weight empty',
  'Summary: empty',
  'Derived',
  'Timeline: show deleted',
  'Learn: how-to',
];
for (const locale of LOCALES) {
  GROUPS.push({ variant: 'u041', vp: 'small-phone', locale, screens: U041_IDS, firstRun: true });
  GROUPS.push({ variant: 'u041', vp: 'desktop', locale, screens: U041_IDS, firstRun: true });
  GROUPS.push({ variant: 'u041-text-2x', fontSize: '32px', ref: 'u041', vp: 'small-phone', locale, screens: U041_IDS, firstRun: true });
}
// Q007 (after U043): the sheets and pages with a WholeChip that the cells
// above do not open (Settings, first run and the Labs add sheet already
// have cells). Each cell opens its sheet or page, selects one chip and
// checks that it is exposed as checked. Genetics (needs a DNA file) and
// the Timeline correction sheet (needs a saved glucose record) are not
// reached. At 320x640 (1× and 2× text, and 2× text in the light theme)
// and on the desktop, in both languages; dark is the default theme.
const U043_IDS = [
  'Today: sleep sheet',
  'Today: feeling sheet',
  'Nutrition: add sheet',
  'Conditions: add sheet',
  'Preventive: add sheet',
  'Documents: add sheet',
  'Medications: add sheet',
  'Trend: weight',
  'Learn: body guide',
  // Last: the measurement sheet is closed with its Cancel, not Escape.
  'Today: glucose sheet',
];
for (const locale of LOCALES) {
  GROUPS.push({ variant: 'u043', vp: 'small-phone', locale, screens: U043_IDS });
  GROUPS.push({ variant: 'u043', vp: 'desktop', locale, screens: U043_IDS });
  GROUPS.push({ variant: 'u043-text-2x', fontSize: '32px', ref: 'u043', vp: 'small-phone', locale, screens: U043_IDS });
  // Compared with the dark 1× group: the theme does not change sizes.
  GROUPS.push({ variant: 'u043-light-2x', theme: 'light', fontSize: '32px', ref: 'u043', vp: 'small-phone', locale, screens: U043_IDS });
}
// Q008 (after U044): the two add or edit sheets no cell opened before
// (Activity's add sheet; the Timeline correction of a saved finger-prick
// glucose, saved first through the measurement sheet), at 320x640 (1× and
// 2× text) and on the desktop; and the compact rail (U044: labels at most
// 1.3× and three lines, the rail 80 dp wide) in 840- and 1000-wide
// windows at 1× and 2× text. The vault gate is not reached: a web build
// keeps no vault (storage_web.dart), whatever its environment.
const Q008_IDS = ['Activity: add sheet', 'Timeline: correction'];
const RAIL_IDS = ['Today', 'Timeline', 'Labs', 'Nutrition', 'Learn'];
for (const locale of LOCALES) {
  GROUPS.push({ variant: 'q008', vp: 'small-phone', locale, screens: Q008_IDS });
  GROUPS.push({ variant: 'q008', vp: 'desktop', locale, screens: Q008_IDS });
  GROUPS.push({ variant: 'q008-text-2x', fontSize: '32px', ref: 'q008', vp: 'small-phone', locale, screens: Q008_IDS });
  for (const vp of ['compact-840', 'compact-1000']) {
    GROUPS.push({ variant: 'q008-rail', vp, locale, screens: RAIL_IDS, rail: true });
    GROUPS.push({ variant: 'q008-rail-text-2x', fontSize: '32px', ref: 'q008-rail', vp, locale, screens: RAIL_IDS, rail: true });
  }
}
// Q009 (after U045): the Labs add sheet's sample-date field with its
// helper (the whole date pattern, TR "YYYY-AA-GG", on one line) and a
// Timeline correction whose typed time is not valid, with its error
// message shown under the field. At 320x640 (1× and 2× text) and on the
// desktop, in both languages.
const Q009_IDS = ['Labs: date helper', 'Timeline: correction error'];
for (const locale of LOCALES) {
  GROUPS.push({ variant: 'q009', vp: 'small-phone', locale, screens: Q009_IDS });
  GROUPS.push({ variant: 'q009', vp: 'desktop', locale, screens: Q009_IDS });
  GROUPS.push({ variant: 'q009-text-2x', fontSize: '32px', ref: 'q009', vp: 'small-phone', locale, screens: Q009_IDS });
}
// U046 (after Q009): the pages U046 changed. Derived with its first
// "Technical details" opened (plain names as titles, the machine IDs only
// there, each on one line); the body guide's heart page (its parts plain
// text, not chips or buttons); Genetics and Plant chemicals (the reading
// column); About (the version this build was not given, in the page's
// language); and, last because it changes the theme, Settings with the
// Matrix palette chosen (the note on what "Light or dark" controls). At
// 320x640 (1× and 2× text) and on the desktop, in both languages.
const U046_IDS = [
  'Derived: technical details',
  'Learn: body guide parts',
  'Genetics',
  'Plant chemicals',
  'About: version',
  'Settings: theme under palette',
];
for (const locale of LOCALES) {
  GROUPS.push({ variant: 'u046', vp: 'small-phone', locale, screens: U046_IDS });
  GROUPS.push({ variant: 'u046', vp: 'desktop', locale, screens: U046_IDS });
  GROUPS.push({ variant: 'u046-text-2x', fontSize: '32px', ref: 'u046', vp: 'small-phone', locale, screens: U046_IDS });
}
// Q010 (after U046): (a) the note under "Light or dark" for every palette
// other than Standard (Matrix, Axolotl, Trans), one cell each, chosen in
// that order in Settings; (b) the expanded state of the disclosure buttons
// (Derived "Technical details", a sheet field's "What to type here") read
// back before and after the tap; (c) the pages that need data, reached
// without real data: Genetics and Plant chemicals with a small SYNTHETIC
// file generated below, and Derived after synthetic weight, height and
// waist values are entered in the app as a person enters them. At 320x640
// (1× and 2× text) and on the desktop, in both languages.
const Q010_PALETTES = ['Matrix', 'Axolotl', 'Trans'];
const Q010_PALETTE_IDS = Q010_PALETTES.map((p) => `Settings: note under ${p}`);
const Q010_DATA_IDS = ['Genetics: synthetic file', 'Plant chemicals: synthetic file', 'Derived: with numbers'];
for (const locale of LOCALES) {
  for (const [variant, screens] of [['q010-palette', Q010_PALETTE_IDS], ['q010-data', Q010_DATA_IDS]]) {
    GROUPS.push({ variant, vp: 'small-phone', locale, screens });
    GROUPS.push({ variant, vp: 'desktop', locale, screens });
    GROUPS.push({ variant: `${variant}-text-2x`, fontSize: '32px', ref: variant, vp: 'small-phone', locale, screens });
  }
}
// The palettes' names as Settings shows them (S.paletteName) and the two
// notes a chosen palette brings (S.themeUnderPalette under "Light or dark",
// S.paletteNote under the swatches).
const PALETTE_NAME = { 'en-US': { Matrix: 'Matrix', Axolotl: 'Axolotl', Trans: 'Trans' }, 'tr-TR': { Matrix: 'Matrix', Axolotl: 'Aksolotl', Trans: 'Trans' } };
const themeNoteRe = (locale, name) => (locale === 'tr-TR'
  ? new RegExp(`^Açık ya da koyu görünümü şu an aşağıdaki ${esc(name)} paleti belirliyor\\.`)
  : new RegExp(`^The ${esc(name)} palette \\(below\\) sets light or dark now\\.`));
const paletteNoteRe = (locale, name) => (locale === 'tr-TR'
  ? new RegExp(`^${esc(name)} paletinin kendi açık ya da koyu görünümü var`)
  : new RegExp(`^${esc(name)} has its own light or dark look`));
// SYNTHETIC files, generated here for the Q010 cells. Not a person's data
// and not taken from any database: the ids, positions, genotypes, plant
// and chemical names and doses are invented, and each file says so.
const SYNTHETIC_GENOME_NAME = 'q010-synthetic-genome.txt';
const SYNTHETIC_GENOME_ROWS = [
  ['rs9100001', '1', '110001', 'AG'], ['rs9100002', '1', '220002', 'CC'], ['rs9100003', '2', '330003', 'TT'],
  ['rs9100004', '3', '440004', 'GA'], ['rs9100005', '5', '550005', '--'], ['rs9100006', '7', '660006', 'CT'],
  ['rs9100007', '11', '770007', 'AA'], ['rs9100008', '17', '880008', 'GG'], ['rs9100009', 'X', '990009', 'C'],
  ['rs9100010', 'MT', '1100010', 'A'],
];
const SYNTHETIC_GENOME = [
  '# SYNTHETIC file generated by tools/flutter_screen_matrix.mjs (Q010) for the screen matrix.',
  "# It is not a person's data: every id, position and genotype is invented.",
  '# We are using reference human assembly build 37.',
  '# rsid\tchromosome\tposition\tgenotype',
  ...SYNTHETIC_GENOME_ROWS.map((r) => r.join('\t')),
  '',
].join('\n');
const SYNTHETIC_GENOME_COUNTS = { total: SYNTHETIC_GENOME_ROWS.length, noCall: SYNTHETIC_GENOME_ROWS.filter((r) => r[3] === '--').length };
const SYNTHETIC_PHYTO_NAME = 'q010-synthetic-plant-chemicals.csv';
// In the layout of a USDA phytochem export (header row, one row per
// result), English like the real export: the page shows every cell as the
// file wrote it.
const SYNTHETIC_PHYTO_ROWS = [
  ['Chemical', 'Plant', 'Part', 'Activity', 'Dosage'],
  ['SYNTHETIC-CHEMICAL-A', 'Synthetic plant one', 'Leaf', 'Synthetic test activity', 'LD50 orl rat 999 mg/kg (synthetic)'],
  ['SYNTHETIC-CHEMICAL-B', 'Synthetic plant two', 'Root', 'Synthetic test activity', 'IC50 9 uM (synthetic)'],
  ['SYNTHETIC-CHEMICAL-C', 'Synthetic plant three', 'Seed', 'Synthetic test activity', ''],
];
const SYNTHETIC_PHYTO = `${SYNTHETIC_PHYTO_ROWS.map((r) => r.join(',')).join('\n')}\n`;
// What the file itself puts on the page (its name, header and cells): shown
// as the file wrote it, so on a TR page these exact strings are removed
// before the English-word check, in the synthetic-file cells only.
const SYNTHETIC_FILE_TEXT = {
  'Genetics: synthetic file': [SYNTHETIC_GENOME_NAME, ...SYNTHETIC_GENOME_ROWS.flat()],
  'Plant chemicals: synthetic file': [SYNTHETIC_PHYTO_NAME, ...SYNTHETIC_PHYTO_ROWS.flat().filter(Boolean)],
};
// Synthetic body values typed into the app (not a person's): 70 kg, 175 cm,
// waist 80 cm. BMI 70 / 1.75² = 22.857 → 22.9 kg/m²; waist-to-height 80 / 175
// = 0.457 → 0.46 (the page's decimals, derived_screen.dart).
const SYNTHETIC_BODY = { weight: '70', height: '175', waist: '80' };
const Q_TEXT = {
  'en-US': {
    geneticsChoose: 'Choose a DNA file', geneticsLoaded: `Read from ${SYNTHETIC_GENOME_NAME}`,
    geneticsTotal: `Variants in the file: ${SYNTHETIC_GENOME_COUNTS.total}`, geneticsNoCall: `No call: ${SYNTHETIC_GENOME_COUNTS.noCall}`,
    phytoLoad: 'Load a CSV file', phytoLoaded: `${SYNTHETIC_PHYTO_NAME}: ${SYNTHETIC_PHYTO_ROWS.length - 1} rows`,
    phytoGloss: ['orl = by mouth', 'rat = in rats', 'LD50 = dose that killed half of the test animals'],
    weightField: /^Weight \(kg\)/, weightSave: 'Save', fewerMeasures: /^Fewer measurements/,
    heightTile: /^Height:/, heightField: /^Height \(cm\)/, waistTile: /^Waist circumference:/, waistField: /^Waist circumference \(cm\)/,
    derivedSpoken: ['Body mass index (BMI): 22.9 kg/m², worked out, not measured', 'Waist-to-height ratio: 0.46 ratio, no unit, worked out, not measured'],
    derivedUsed: [/^Body weight: 70 kg · /, /^Height: 175 cm · /, /^Waist circumference: 80 cm · /],
    judging: /\b(normal|overweight|obese|obesity|underweight|healthy|unhealthy|ideal|at risk|high risk|low risk)\b/i,
  },
  'tr-TR': {
    geneticsChoose: 'DNA dosyası seç', geneticsLoaded: `${SYNTHETIC_GENOME_NAME} dosyasından okundu`,
    geneticsTotal: `Dosyadaki varyantlar: ${SYNTHETIC_GENOME_COUNTS.total}`, geneticsNoCall: `Belirlenemeyen: ${SYNTHETIC_GENOME_COUNTS.noCall}`,
    phytoLoad: 'CSV dosyası yükle', phytoLoaded: `${SYNTHETIC_PHYTO_NAME}: ${SYNTHETIC_PHYTO_ROWS.length - 1} satır`,
    phytoGloss: ['orl = ağızdan', 'rat = sıçanlarda', 'LD50 = deney hayvanlarının yarısını öldüren doz'],
    weightField: /^Ağırlık \(kg\)/, weightSave: 'Kaydet', fewerMeasures: /^Daha az ölçüm/,
    heightTile: /^Boy:/, heightField: /^Boy \(cm\)/, waistTile: /^Bel çevresi:/, waistField: /^Bel çevresi \(cm\)/,
    derivedSpoken: ['Vücut kitle indeksi (VKİ): 22,9 kg/m², hesaplandı, ölçülmedi', 'Bel-boy oranı: 0,46 oran, birimsiz, hesaplandı, ölçülmedi'],
    derivedUsed: [/^Vücut ağırlığı: 70 kg · /, /^Boy: 175 cm · /, /^Bel çevresi: 80 cm · /],
    judging: /(^|[^\p{L}])(normal|fazla kilolu|aşırı kilolu|obez|obezite|zayıf|sağlıklı|sağlıksız|ideal|risk altında|yüksek risk|düşük risk)([^\p{L}]|$)/iu,
  },
};
// The words the U046 cells look for (lib/src/l10n/strings.dart,
// lib/src/domain/guide/body_guide.dart).
const V_TEXT = {
  'en-US': {
    details: 'Technical details',
    plainNames: ['Body mass index (BMI)', 'Waist-to-height ratio'],
    modelId: 'DERIVED-BMI-1',
    paletteNote: /^Matrix has its own light or dark look/,
    heartParts: ['Heart', 'Arteries', 'Veins', 'Capillaries'],
    genetics: 'Genetics', geneticsIntro: 'See which variants your raw DNA file contains. Everything stays on this device.',
    phyto: 'Plant chemicals', phytoIntro: /^On phytochem\.nal\.usda\.gov open a chemical/,
    versionKey: 'Version', notGiven: 'unknown',
    themeNote: /^The Matrix palette \(below\) sets light or dark now\./,
  },
  'tr-TR': {
    details: 'Teknik ayrıntılar',
    plainNames: ['Vücut kitle indeksi (VKİ)', 'Bel-boy oranı'],
    modelId: 'DERIVED-BMI-1',
    paletteNote: /^Matrix paletinin kendi açık ya da koyu görünümü var/,
    heartParts: ['Kalp', 'Atardamarlar', 'Toplardamarlar', 'Kılcal damarlar'],
    genetics: 'Genetik', geneticsIntro: 'Ham DNA dosyanın hangi varyantları içerdiğini gör. Her şey bu cihazda kalır.',
    phyto: 'Bitki kimyasalları', phytoIntro: /^phytochem\.nal\.usda\.gov sitesinde bir madde/,
    versionKey: 'Sürüm', notGiven: 'bilinmiyor',
    themeNote: /^Açık ya da koyu görünümü şu an aşağıdaki Matrix paleti belirliyor\./,
  },
};
// Q011 (after I001): the measurement import page (Your data > Import
// measurements from a file) with a SYNTHETIC measurements file the tool
// writes here at run time (never in the repository): the guide, the
// preview of every line, Cancel, the confirmed import with its summary,
// and the imported record on the Timeline with its "From the file …"
// line. One page per group, in that order: Cancel comes before the
// confirmed import, so it is checked against an empty store. At 320x640
// (1× and 2× text, and with each palette other than Standard), the tablet
// (820x1180) and the desktop, in both languages.
const Q011_IDS = ['Import: guide', 'Import: preview', 'Import: cancel', 'Import: summary', 'Timeline: imported record'];
for (const locale of LOCALES) {
  GROUPS.push({ variant: 'q011', vp: 'small-phone', locale, screens: Q011_IDS });
  GROUPS.push({ variant: 'q011', vp: 'tablet-portrait', locale, screens: Q011_IDS });
  GROUPS.push({ variant: 'q011', vp: 'desktop', locale, screens: Q011_IDS });
  GROUPS.push({ variant: 'q011-text-2x', fontSize: '32px', ref: 'q011', vp: 'small-phone', locale, screens: Q011_IDS });
  for (const palette of Q010_PALETTES) GROUPS.push({ variant: `q011-palette-${palette.toLowerCase()}`, palette, vp: 'small-phone', locale, screens: Q011_IDS });
}
// Q012 (after U048): Genetics with a SYNTHETIC DNA file, then a SYNTHETIC
// ClinVar summary loaded against it, then a second SYNTHETIC DNA file whose
// invented rsIDs are all different. U048 drops the ClinVar results of the
// first file when another file is loaded and shows a note asking to load
// ClinVar again (S.clinvarClearedForNewFile). Two cells on one page:
// "Genetics: ClinVar loaded" (the first file's matches are shown, so the
// second cell's "none shown" is not vacuous) and "Genetics: second file
// after ClinVar" (no ClinVar result of the first file, no silent re-match
// against the second, and the note read whole inside the window). At
// 320x640 (1× and 2× text) and on the desktop, in both languages.
const Q012_IDS = ['Genetics: ClinVar loaded', 'Genetics: second file after ClinVar'];
for (const locale of LOCALES) {
  GROUPS.push({ variant: 'q012', vp: 'small-phone', locale, screens: Q012_IDS });
  GROUPS.push({ variant: 'q012', vp: 'desktop', locale, screens: Q012_IDS });
  GROUPS.push({ variant: 'q012-text-2x', fontSize: '32px', ref: 'q012', vp: 'small-phone', locale, screens: Q012_IDS });
}
// Q013 (after I002 and U049): a targeted run. (1) The import page with a
// SYNTHETIC file of times (seconds, ISO 8601 with Z and with an offset
// other than the browser's zone, a fraction of a second, an impossible
// offset, 24:00, and a garbled line of 120 characters with no break): the
// rows and the zone notes read whole inside the window, the garbled row
// drawn at the person's text size. (2) Genetics with a SYNTHETIC ClinVar
// summary cut short: a cut .txt with no earlier result, then, after a
// complete summary, a cut .gz and a cut .txt; the reason read whole, no
// partial count, and the earlier complete result kept as documented (D-058).
// One page per group, in that order. The browser's zone is fixed to UTC in
// these groups, so the zone notes do not depend on the machine.
const Q013_IMPORT_IDS = ['Import: times and zones', 'Import: garbled line'];
const Q013_GEN_IDS = ['Genetics: cut ClinVar, none before', 'Genetics: cut .gz after ClinVar', 'Genetics: cut .txt after ClinVar'];
const Q013_IDS = [...Q013_IMPORT_IDS, ...Q013_GEN_IDS];
for (const locale of LOCALES) {
  GROUPS.push({ variant: 'q013', vp: 'small-phone', locale, screens: Q013_IDS, timezoneId: 'UTC' });
  GROUPS.push({ variant: 'q013', vp: 'desktop', locale, screens: Q013_IDS, timezoneId: 'UTC' });
  GROUPS.push({ variant: 'q013-text-2x', fontSize: '32px', ref: 'q013', vp: 'small-phone', locale, screens: Q013_IDS, timezoneId: 'UTC' });
}
// Q016 (after I003, S003 and U052): the save states a development web
// build can reach. Its store is the browser's localStorage, written
// synchronously in one call (storage_web.dart, SlotLogSink), so a write
// that is slow or never returns, and with it "Still saving", "Saving
// stopped", "Not confirmed" and STORAGE_STOPPED, cannot happen there; the
// web build keeps no vault, so the "Waiting for the disk" gate, the app
// lock and "Preparing the new passphrase…" are not reached either. A write
// the store refuses can: right before the cell's save the tool fills the
// page's localStorage with SYNTHETIC filler keys until the browser refuses
// even 64 more characters (its own QuotaExceededError, as when another page
// of the same site filled the space; nothing in the app is changed or
// injected), saves as a person does, reads what the page says, and removes
// the filler keys again. The cells: a confirmed import (I003 "Nothing was
// saved"), and the five screens U052 made honest: Activity, Conditions,
// Nutrition, the feeling check-in and the Medications item, plan and dose
// sheets and a plan's pause. One page per group, in that order. At 320x640,
// 1× and 2× text, in both languages.
const Q016_IDS = [
  'Import: nothing saved',
  'Activity: save failed',
  'Conditions: save failed',
  'Nutrition: save failed',
  'Today: feeling save failed',
  'Medications: item save failed',
  'Medications: plan save failed',
  'Medications: pause failed',
  'Medications: dose save failed',
];
for (const locale of LOCALES) {
  GROUPS.push({ variant: 'q016', vp: 'small-phone', locale, screens: Q016_IDS });
  GROUPS.push({ variant: 'q016-text-2x', fontSize: '32px', ref: 'q016', vp: 'small-phone', locale, screens: Q016_IDS });
}
// Q017 (after S004, U053, U054, U055 and U056): the lines and dialogs those
// changed, on one page per group, in this order. The weight card's store
// refusal and its unknown outcome (U054's line of its own under the field,
// U055 wrapped in full); a long error under a field (Activity's time, the
// measurement sheet's value; U055: no line limit); a Timeline correction's
// store refusal and unknown outcome; the "Entered in error" dialog and its
// refused change (the line under the actions); a plan's pause refused (the
// Medications line, U055/U056), the "Stop this plan?" dialog and its
// refused stop; the Your data card's refusal of a damaged backup file
// (U056), twice. A refusal is reached as in Q016 (the store filled with
// SYNTHETIC keys); the unknown outcome by making the browser's next read
// of the app's key fail once, as a storage read that errors (a DOMException
// thrown by Storage.getItem in the page, the app itself unchanged and no
// fault hook in it): the write is then never attempted, and the app can
// only say it may not be saved (SAVE_FAILED). Weight and its unknown
// outcome come before the glucose save the corrections need, so that save
// is a later write on the same log. At 320x640, 1× and 2× text, EN and TR.
// "Start a new vault?" is not reached: a web build keeps no vault.
const Q017_IDS = [
  'Today: weight refused',
  'Today: weight unknown outcome',
  'Activity: time error',
  'Today: measurement error',
  'Timeline: correction refused',
  'Timeline: correction unknown outcome',
  'Timeline: entered in error dialog',
  'Timeline: entered in error refused',
  'Medications: pause refused line',
  'Medications: stop dialog',
  'Medications: stop refused',
  'Today: restore damaged file',
  'Today: restore damaged file again',
];
// The cells that press a save and judge the answer (refused_save_*).
const Q017_SAVE_IDS = Q017_IDS.filter((id) => !/dialog$/.test(id));
const Q017_DIALOG_IDS = Q017_IDS.filter((id) => /dialog$/.test(id));
for (const locale of LOCALES) {
  GROUPS.push({ variant: 'q017', vp: 'small-phone', locale, screens: Q017_IDS });
  GROUPS.push({ variant: 'q017-text-2x', fontSize: '32px', ref: 'q017', vp: 'small-phone', locale, screens: Q017_IDS });
}
// The SYNTHETIC "backup" the Q017 restore cells choose: not a backup at all.
const SYNTHETIC_DAMAGED_NAME = 'q017-synthetic-damaged-backup.json';
const SYNTHETIC_DAMAGED = '{"SYNTHETIC": "Q017 screen matrix: not a Human OS backup", "cut": ';
// The SYNTHETIC file: invented values on invented dates, one line for each
// outcome. Line 1 names the columns; lines 2–5 are added (line 5 quotes a
// kind name that holds the separator); lines 6–14 are skipped, one reason
// each: unknown kind, another unit, a date without a time, a future date,
// an empty value, not a number, outside the entry limits, the same as an
// earlier line, and one very long line (not four parts) whose text the
// preview shortens to 120 characters.
const SYNTHETIC_IMPORT_NAME = 'q011-synthetic-measurements.csv';
const SYNTHETIC_IMPORT_LONG = `SYNTHETIC line (Q011 screen matrix) ${'0123456789'.repeat(40)}`;
const SYNTHETIC_IMPORT_SHOWN_LONG = `${SYNTHETIC_IMPORT_LONG.slice(0, 120)}…`;
// [line text, outcome]: 'add' or the reason's key in I_TEXT.reasons.
const SYNTHETIC_IMPORT_ROWS = [
  ['2026-11-20 07:45,Body weight,72.4,kg', 'add'],
  ['2026-11-20 21:15,Blood pressure,128/82,mmHg', 'add'],
  ['2026-11-21 08:10,glucose.capillary,5.4,mmol/L', 'add'],
  ['2026-11-21 08:30,"Body fat, as the device showed",24.5,%', 'add'],
  ['2026-11-22 07:50,Synthetic kind,10,kg', 'unknownKind'],
  ['2026-11-22 07:55,Body weight,160,lb', 'unit'],
  ['2026-11-23,Body weight,72.1,kg', 'timeMissing'],
  ['2099-01-01 08:00,Body weight,72.0,kg', 'future'],
  ['2026-11-23 08:00,Body weight,,kg', 'emptyValue'],
  ['2026-11-23 08:05,Body weight,abc,kg', 'notANumber'],
  ['2026-11-23 08:10,Body weight,800,kg', 'outsideLimits'],
  ['2026-11-20 07:45,Body weight,72.4,kg', 'sameAsLine2'],
  [SYNTHETIC_IMPORT_LONG, 'columns'],
];
const SYNTHETIC_IMPORT = `${['date,kind,value,unit', ...SYNTHETIC_IMPORT_ROWS.map((r) => r[0])].join('\n')}\n`;
const SYNTHETIC_IMPORT_COUNTS = { add: SYNTHETIC_IMPORT_ROWS.filter((r) => r[1] === 'add').length, skip: SYNTHETIC_IMPORT_ROWS.filter((r) => r[1] !== 'add').length };
// The kinds the guide lists (importableKinds, heartbeat_import.dart): code,
// English and Turkish names. On a TR page the English name is shown as the other name
// a file may use ("Bu ad da olur: Body weight") and the code as the code.
const IMPORT_KINDS = [
  ['body.weight', 'Body weight', 'Vücut ağırlığı'], ['body.height', 'Height', 'Boy'],
  ['body.waist_circumference', 'Waist circumference', 'Bel çevresi'],
  ['body.fat_percentage', 'Body fat, as the device showed', 'Vücut yağı, cihazın gösterdiği'],
  ['vital.blood_pressure', 'Blood pressure', 'Tansiyon'], ['vital.resting_heart_rate', 'Resting heart rate', 'Dinlenme nabzı'],
  ['vital.body_temperature', 'Body temperature', 'Vücut sıcaklığı'],
  ['vital.oxygen_saturation', 'Oxygen saturation (SpO2)', 'Oksijen satürasyonu (SpO2)'],
  ['vital.respiratory_rate', 'Respiratory rate', 'Solunum hızı'],
  ['glucose.capillary', 'Blood glucose (finger-prick meter)', 'Kan şekeri (parmaktan ölçüm)'],
];
// The words the Q011 cells look for (lib/src/l10n/strings.dart). Guide
// pieces are [start, end] of each paragraph, so a paragraph cut short
// fails.
const I_TEXT = {
  'en-US': {
    title: 'Import measurements from a file', choose: 'Choose a file',
    intro: 'Bring in measurements you kept elsewhere',
    guide: [
      ['Bring in measurements you kept elsewhere', 'nothing is saved until you say so.'],
      ['Added measurements are saved in this development build', 'which is not encrypted.'],
      ['What the file looks like', 'What the file looks like'],
      ['Each line is one measurement with four parts', 'date, kind, value, unit.'],
      ['Date and time: ', 'a line with a date but no time is skipped.'],
      ['Kind: one of the kinds listed below', 'Capital letters do not matter.'],
      ['Value: the number as the device showed it.', 'never read as 0.'],
      ['Unit: exactly the unit listed for the kind', 'which unit is expected.'],
      ['Separate the four parts with commas or with semicolons', '(spreadsheet programs do this for you).'],
      ['The first line may name the columns', 'It is not read as a measurement.'],
      ['Save the file as text in UTF-8', 'Empty lines are ignored.'],
      ['Up to ', 'never adds a measurement twice.'],
      ['Example: three lines', 'Example: three lines'],
      ['2026-11-30 07:45,Body weight,72.4,kg', '2026-12-01 08:10,glucose.capillary,5.4,mmol/L'],
      ['The first line is a weight at 07:45', 'a decimal comma also works: 72,4.'],
      ['Kinds and units it accepts', 'Kinds and units it accepts'],
      // A kind's line: its name here, its code and unit(s), its other name.
      ...IMPORT_KINDS.map(([code, en, tr]) => [en, `Also accepted: ${tr}`, `Code: ${code} · Unit: `]),
    ],
    lastKind: 'Code: glucose.capillary',
    fileLine: `File: ${SYNTHETIC_IMPORT_NAME}`,
    counts: `${SYNTHETIC_IMPORT_COUNTS.add} will be added · ${SYNTHETIC_IMPORT_COUNTS.skip} skipped`,
    chips: [`All (${SYNTHETIC_IMPORT_ROWS.length})`, `Will be added (${SYNTHETIC_IMPORT_COUNTS.add})`, `Skipped (${SYNTHETIC_IMPORT_COUNTS.skip})`],
    confirm: `Add ${SYNTHETIC_IMPORT_COUNTS.add} measurements`, cancel: 'Cancel',
    line: 'Line', willAdd: 'Will be added', skipped: 'Skipped: ',
    reasons: {
      unknownKind: '“Synthetic kind” is not a kind Human OS knows. The kinds are listed in the guide.',
      unit: '“lb” is not the unit Human OS keeps for this. Expected: kg. Units are never converted.',
      timeMissing: 'the file gives no time for this measurement. Human OS saves a measurement only with the time it was taken, so add the time (HH:MM) to this line.',
      future: 'the date is in the future.',
      emptyValue: 'the value is empty. An empty value is skipped, never read as 0.',
      notANumber: '“abc” is not a number.',
      outsideLimits: 'the value must be greater than 0 and at most 700 kg.',
      sameAsLine2: 'the same as line 2 of this file.',
      columns: 'the line does not have four parts (date, kind, value, unit).',
    },
    nothingSaved: 'Nothing was saved.',
    summary: `${SYNTHETIC_IMPORT_COUNTS.add} added, ${SYNTHETIC_IMPORT_COUNTS.skip} skipped`,
    summaryWhere: `They are on your Timeline as measurements, marked “Imported” and from the file “${SYNTHETIC_IMPORT_NAME}”.`,
    openTimeline: 'See them on the Timeline',
    weightRow: /^Body weight/, weightDetails: /^(Details|Hide details): Body weight$/,
    imported: 'Imported', fromFile: `From the file “${SYNTHETIC_IMPORT_NAME}”`,
  },
  'tr-TR': {
    title: 'Ölçümleri dosyadan içe aktar', choose: 'Dosya seç',
    intro: 'Başka bir yerde, örneğin bir tabloda tuttuğun ölçümleri içeri al',
    guide: [
      ['Başka bir yerde, örneğin bir tabloda tuttuğun ölçümleri içeri al', 'sen onay vermeden hiçbir şey kaydedilmez.'],
      ['Eklenen ölçümler bu geliştirme sürümünün kaydına yazılır', 'bu kayıt şifreli değildir.'],
      ['Dosya nasıl görünür', 'Dosya nasıl görünür'],
      ['Her satır dört parçalı bir ölçümdür', 'tarih, tür, değer, birim.'],
      ['Tarih ve saat: ', 'saati olmayan bir satır atlanır.'],
      ['Tür: aşağıda listelenen türlerden biri', 'Büyük küçük harf fark etmez.'],
      ['Değer: cihazın gösterdiği sayı.', 'asla 0 sayılmaz.'],
      ['Birim: türün yanında yazan birimin aynısı', 'hangi birimin beklendiğini söyler.'],
      ['Dört parçayı virgülle ya da noktalı virgülle ayır', '(tablo programları bunu kendisi yapar).'],
      ['İlk satır sütunların adlarını verebilir', 'Bu satır ölçüm olarak okunmaz.'],
      ['Dosyayı UTF-8 metin olarak kaydet', 'Boş satırlar yok sayılır.'],
      ['Bir dosyada en çok ', 'hiçbir ölçümü iki kez eklemez.'],
      ['Örnek: üç satır', 'Örnek: üç satır'],
      ['2026-11-30 07:45;Vücut ağırlığı;72,4;kg', '2026-12-01 08:10;glucose.capillary;95;mg/dL'],
      ['İlk satır 07:45\'teki bir kilo', 'Virgülle ayırırsan ondalık için nokta yaz: 72.4.'],
      ['Kabul edilen türler ve birimler', 'Kabul edilen türler ve birimler'],
      ...IMPORT_KINDS.map(([code, en, tr]) => [tr, `Bu ad da olur: ${en}`, `Kod: ${code} · Birim: `]),
    ],
    lastKind: 'Kod: glucose.capillary',
    fileLine: `Dosya: ${SYNTHETIC_IMPORT_NAME}`,
    counts: `${SYNTHETIC_IMPORT_COUNTS.add} eklenecek · ${SYNTHETIC_IMPORT_COUNTS.skip} atlanacak`,
    chips: [`Tümü (${SYNTHETIC_IMPORT_ROWS.length})`, `Eklenecek (${SYNTHETIC_IMPORT_COUNTS.add})`, `Atlanacak (${SYNTHETIC_IMPORT_COUNTS.skip})`],
    confirm: `${SYNTHETIC_IMPORT_COUNTS.add} ölçümü ekle`, cancel: 'Vazgeç',
    line: 'Satır', willAdd: 'Eklenecek', skipped: 'Atlanacak: ',
    reasons: {
      unknownKind: '“Synthetic kind” Human OS\'un bildiği bir tür değil. Türler rehberde listeli.',
      unit: '“lb” Human OS\'un bunun için tuttuğu birim değil. Beklenen: kg. Birimler asla dönüştürülmez.',
      timeMissing: 'dosyada bu ölçümün saati yok. Human OS bir ölçümü yalnız alındığı saatle kaydeder; bu satıra saati (SS:DD) ekle.',
      future: 'tarih ileride.',
      emptyValue: 'değer boş. Boş bir değer atlanır, asla 0 sayılmaz.',
      notANumber: '“abc” bir sayı değil.',
      outsideLimits: 'değer 0\'dan büyük ve en çok 700 kg olmalı.',
      sameAsLine2: 'bu dosyanın 2. satırıyla aynı.',
      columns: 'satırda dört parça yok (tarih, tür, değer, birim).',
    },
    nothingSaved: 'Hiçbir şey kaydedilmedi.',
    summary: `${SYNTHETIC_IMPORT_COUNTS.add} eklendi, ${SYNTHETIC_IMPORT_COUNTS.skip} atlandı`,
    summaryWhere: `Zaman çizelgende ölçüm olarak duruyorlar; “İçe aktarıldı” ve “${SYNTHETIC_IMPORT_NAME}” dosyasından geldikleri yazılı.`,
    openTimeline: 'Zaman çizelgesinde gör',
    weightRow: /^Vücut ağırlığı/, weightDetails: /^(Ayrıntılar|Ayrıntıları gizle): Vücut ağırlığı$/,
    imported: 'İçe aktarıldı', fromFile: `“${SYNTHETIC_IMPORT_NAME}” dosyasından`,
  },
};
// The words the Q016 cells look for and expect (lib/src/l10n/strings.dart:
// S.saveError and S.inputError for the five screens, U052;
// S.fileImportNothingSaved for the import, I003). `failed` are the texts
// that may answer a write the store refused: each says the entry was not
// (or may not be) saved and none says saved; the screens' generic "This
// value could not be saved." is not one of them (U052: every failure of a
// save is said in its own words). Q016: a write the browser's store
// refused is known not to have happened, so the only text is the
// VAULT_WRITE_FAILED one, "Not saved: … Nothing was written"; the
// unknown-outcome SAVE_FAILED text ("may not be saved … if it later shows
// up twice") is not accepted for it. `anyFailure` finds whichever line
// the page shows, so a wrong one is read and reported, not missed.
const Q016_TEXT = {
  'en-US': {
    failed: [
      'Not saved: the storage could not take this entry; it may be full. Nothing was written, and what was saved before is unchanged.',
    ],
    anyFailure: /^(Storage failed:|Not saved:|Not confirmed:|This value could not be saved\.)/,
    nothingSavedStart: 'Nothing was saved (',
    nothingSaved: (code) => `Nothing was saved (${code}). The save could not finish, so none of the ${SYNTHETIC_IMPORT_COUNTS.add} measurements were kept, and your Timeline is unchanged. You can try again.`,
    actWhat: /^What it was \(e\.g\. walk, cycling\)/, condName: /^What it is, in your words/, foodWhat: /^What it was/,
    feelTitle: 'How you feel', planAdd: 'Write the plan', planSchedule: /^How it is meant to be taken/, pause: 'Pause the plan',
    synthetic: { act: 'Synthetic walk', cond: 'Synthetic symptom', food: 'Synthetic soup', medA: 'Synthetic tablet A', medB: 'Synthetic tablet B', plan: 'Synthetic: one every morning' },
  },
  'tr-TR': {
    failed: [
      'Kaydedilmedi: depolama bu kaydı alamadı; dolu olabilir. Hiçbir şey yazılmadı, daha önce kaydedilenler değişmedi.',
    ],
    anyFailure: /^(Depolama hata verdi:|Kaydedilmedi:|Doğrulanamadı:|Bu değer kaydedilemedi\.)/,
    nothingSavedStart: 'Hiçbir şey kaydedilmedi (',
    nothingSaved: (code) => `Hiçbir şey kaydedilmedi (${code}). Kaydetme tamamlanamadı; bu yüzden ${SYNTHETIC_IMPORT_COUNTS.add} ölçümün hiçbiri tutulmadı ve zaman çizelgen değişmedi. Yeniden deneyebilirsin.`,
    actWhat: /^Ne olduğu \(ör\. yürüyüş, bisiklet\)/, condName: /^Ne olduğu, kendi sözlerinle/, foodWhat: /^Ne olduğu/,
    feelTitle: 'Nasıl hissediyorsun', planAdd: 'Planı yaz', planSchedule: /^Nasıl kullanılacağı/, pause: 'Planı duraklat',
    synthetic: { act: 'Sentetik yürüyüş', cond: 'Sentetik belirti', food: 'Sentetik çorba', medA: 'Sentetik tablet A', medB: 'Sentetik tablet B', plan: 'Sentetik: her sabah bir tane' },
  },
};
// The words the Q017 cells look for (lib/src/l10n/strings.dart). `unknown`
// is SAVE_FAILED, the text for a write whose outcome the app cannot know
// (it promises nothing either way); `refused` is Q016's VAULT_WRITE_FAILED.
const Q017_TEXT = {
  'en-US': {
    unknown: 'Storage failed: this entry may not be saved. Try again; if it later shows up twice, mark one copy entered in error.',
    timeFormat: 'Write the time on a 24-hour clock as YYYY-MM-DD HH:MM or HH:MM, e.g. 2026-11-07 07:30 or 07:30.',
    notPositive: 'Enter a number greater than 0. Nothing was saved.',
    eie: 'Entered in error', eieTitle: 'Mark as entered in error?',
    eieBody: 'Use this when this entry should never have been saved (for example, a whole wrong entry). It stops counting and stays in history marked as withdrawn. If it was a correction, the previous version counts again.',
    stop: 'Stop the plan', stopTitle: 'Stop this plan?', cancel: 'Cancel',
    stopBody: 'The plan is kept in history as stopped. “Follow the plan again” brings it back.',
    noWeight: 'No weight recorded yet.', closeSnack: 'Close',
    tryAnother: 'You can choose another file to try again.',
  },
  'tr-TR': {
    unknown: 'Depolama hata verdi: bu kayıt yazılmamış olabilir. Tekrar dene; daha sonra iki kez görünürse birini yanlışlıkla girildi olarak işaretle.',
    timeFormat: 'Zamanı 24 saatlik düzende YYYY-AA-GG SS:DD ya da SS:DD yaz, ör. 2026-11-07 07:30 ya da 07:30.',
    notPositive: 'Sıfırdan büyük bir sayı gir. Hiçbir şey kaydedilmedi.',
    eie: 'Yanlışlıkla girildi', eieTitle: 'Yanlışlıkla girildi olarak işaretlensin mi?',
    eieBody: 'Bu kayıt hiç kaydedilmemeliydiyse kullan (ör. baştan sona yanlış bir kayıt). Artık hesaba katılmaz ve geçmişte geri çekildi olarak kalır. Bir düzeltmeyse önceki sürüm yeniden geçerli olur.',
    stop: 'Planı bırak', stopTitle: 'Bu plan bırakılsın mı?', cancel: 'Vazgeç',
    stopBody: 'Plan geçmişte bırakıldı olarak kalır. “Plana yeniden başla” ile geri gelir.',
    noWeight: 'Henüz ağırlık kaydı yok.', closeSnack: 'Kapat',
    tryAnother: 'Yeniden denemek için başka bir dosya seçebilirsin.',
  },
};
// U044: every 2× group (one with a browser font size) is checked by
// `text_scaled_2x` against the 1× group it names in `ref`, whatever its
// variant is called (Q007: `u043-light-2x` was skipped because only
// variants ending in `text-2x` were checked). A 2× group without a 1×
// group to compare with is a mistake in this file, not a skipped check.
const TWO_X_REF = new Map(GROUPS.filter((g) => g.fontSize).map((g) => [g.variant, g.ref]));
for (const [variant, ref] of TWO_X_REF) {
  if (!ref || !GROUPS.some((g) => g.variant === ref && !g.fontSize)) throw new Error(`2× group ${variant} names no 1× group to compare with (ref: ${ref})`);
}
// The words the U043 cells look for (lib/src/l10n/strings.dart).
const U_TEXT = {
  'en-US': {
    light: 'Light',
    sleepAdd: 'Add a night', sleepChip: 'Rested',
    feelOpen: 'Record how you feel', feelChip: 'Stress: overwhelmed',
    foodAdd: 'Add food or drink', foodChip: 'not stated on the label',
    condAdd: 'Add a condition or symptom', condChip: 'what a clinician told me',
    prevAdd: 'Add an item', prevChip: 'planned',
    docAdd: 'Add a document', docChip: 'letter from a doctor',
    medsChip: 'Medicine',
    seeOverTime: 'See over time', trendChip: '1 year',
    guide: 'Body and specialties', guideSystem: 'Heart and blood vessels', guideParts: 'Main parts',
    moreMeasures: /^More measurements/, glucoseTile: /^Blood glucose \(finger-prick meter\)/,
    glucoseUnit: 'millimoles per litre', glucoseTiming: 'After a meal',
    // Q008.
    actAdd: 'Add an activity', actWhen: /^When/,
    glucoseValue: /^Blood glucose, as the meter showed/, saveMeasurement: 'Save measurement', glucoseRow: /^Blood glucose/,
    correct: 'Correct', correctWhen: /^When it was measured/,
    // Q009: the lab date helper and the error of a time that is no time.
    dateHelper: 'YYYY-MM-DD', badTime: '25:99', saveCorrection: 'Save correction',
    timeError: 'Write the time on a 24-hour clock as YYYY-MM-DD HH:MM or HH:MM, e.g. 2026-11-07 07:30 or 07:30.',
  },
  'tr-TR': {
    light: 'Açık',
    sleepAdd: 'Gece ekle', sleepChip: 'Dinlenmiş',
    feelOpen: 'Nasıl hissettiğini kaydet', feelChip: 'Stres: çok gergin',
    foodAdd: 'Yiyecek ya da içecek ekle', foodChip: 'etikette belirtilmemiş',
    condAdd: 'Durum ya da belirti ekle', condChip: 'bir hekimin bana söylediği',
    prevAdd: 'Kayıt ekle', prevChip: 'planlandı',
    docAdd: 'Belge ekle', docChip: 'doktor yazısı',
    medsChip: 'İlaç',
    seeOverTime: 'Zaman içinde gör', trendChip: '1 yıl',
    guide: 'Vücut ve uzmanlık alanları', guideSystem: 'Kalp ve damarlar', guideParts: 'Ana parçalar',
    moreMeasures: /^Diğer ölçümler/, glucoseTile: /^Kan şekeri \(parmaktan ölçüm\)/,
    glucoseUnit: 'litrede milimol', glucoseTiming: 'Yemekten sonra',
    actAdd: 'Aktivite ekle', actWhen: /^Ne zaman/,
    glucoseValue: /^Kan şekeri, cihazın gösterdiği/, saveMeasurement: 'Ölçümü kaydet', glucoseRow: /^Kan şekeri/,
    correct: 'Düzelt', correctWhen: /^Ölçüm zamanı/,
    dateHelper: 'YYYY-AA-GG', badTime: '25:99', saveCorrection: 'Düzeltmeyi kaydet',
    timeError: 'Zamanı 24 saatlik düzende YYYY-AA-GG SS:DD ya da SS:DD yaz, ör. 2026-11-07 07:30 ya da 07:30.',
  },
};
// The words the extra cells look for (lib/src/l10n/strings.dart).
const X_TEXT = {
  'en-US': {
    labAdd: 'Add a result', labAddTitle: 'Add a result from a report', labMore: 'More from the report',
    labInterval: 'Reference interval as printed (optional)',
    labAnalyte: /^Test name as printed/, labValue: /^Value/, labUnit: /^Unit as printed/, labDate: /^Sample date/, save: 'Save',
    labGroupsTitle: 'Same test over time', labGroupBtn: 'HbA1c · %: 2 results', labGroupTitle: 'HbA1c over time', labGroupEvery: 'Every result, newest first',
    labGroupChartSpoken: /^Chart of 2 number results in percent/,
    palette: 'Palette', lock: 'Lock after inactivity',
    lockReason: 'Not available in this build: it saves without encryption (a development build), so there is no key to drop. The lock works in builds with an encrypted vault.',
    lockControls: /^(Off|\d+ min|Lock when the app is hidden)/,
    about: 'About Human OS', aboutBuild: 'This build', aboutCaps: 'Capabilities on this device',
    restore: 'Restore from a backup file', noFile: 'No file chosen. Nothing was changed.',
    fieldDetailsAnalyte: /^What to type here: Test name as printed/,
    // Q010: the same button open or closed (its name says which).
    fieldDetailsAnalyteAny: /^(What to type here|Hide the details): Test name as printed/,
    labAnalyteDetails: 'Similar names are kept apart: Human OS never guesses that two different names are the same test.',
    medsAdd: 'Add a medicine or supplement', medsName: /^Name \(as on the pack\)/, medsTookIt: 'I took it', medsDose: 'Record a dose',
    versions: 'Versions', detailsToggle: /^Details: HbA1c$/, enteredOn: 'entered',
    firstWelcome: 'What Human OS does', firstLook: 'Choose how it looks', firstNext: 'Next', firstLeave: /^(Skip|Start)$/, firstAgain: 'Show the introduction again',
    empty: {
      Nutrition: 'Nothing recorded yet. To start, add a meal or a drink in your words.',
      Activity: 'Nothing recorded yet. To start, add a walk or a workout.',
      Conditions: 'Nothing recorded yet. To start, add a condition or a symptom in your words.',
      Preventive: 'Nothing recorded yet. To start, add a vaccination, a screening or a check-up.',
      Documents: 'Nothing recorded yet. To start, add a document you keep and where you keep it.',
    },
    noWeight: 'No weight recorded yet. Type it in the field and press Save.',
    summaryTitle: 'Summary for a visit', summaryEmpty: 'Nothing recorded yet. Weights, measurements and lab results you save appear here.',
    derivedTitle: 'Worked out from your records',
    showHidden: 'Show deleted and withdrawn',
    showHiddenHelp: 'Records you deleted or marked as entered in error stay in history; switch this on to see them.',
    howTo: 'How to use Human OS', howToFirst: 'Add a number',
  },
  'tr-TR': {
    labAdd: 'Sonuç ekle', labAddTitle: 'Rapordan sonuç ekle', labMore: 'Rapordaki diğer bilgiler',
    labInterval: 'Raporda yazan referans aralığı (isteğe bağlı)',
    labAnalyte: /^Raporda yazan test adı/, labValue: /^Değer/, labUnit: /^Raporda yazan birim/, labDate: /^Numune tarihi/, save: 'Kaydet',
    labGroupsTitle: 'Aynı test, zaman içinde', labGroupBtn: 'HbA1c · %: 2 sonuç', labGroupTitle: 'HbA1c, zaman içinde', labGroupEvery: 'Tüm sonuçlar, yeniden eskiye',
    labGroupChartSpoken: /^yüzde cinsinden 2 sayısal sonucun grafiği/,
    palette: 'Renk paleti', lock: 'Kullanılmayınca kilitle',
    lockReason: 'Bu sürümde yok: kayıtlar şifresiz tutuluyor (geliştirme sürümü), bu yüzden bellekten silinecek bir anahtar yok. Kilit, şifreli kasası olan sürümlerde çalışır.',
    lockControls: /^(Kapalı|\d+ dk|Uygulama gizlenince kilitle)/,
    about: 'Human OS hakkında', aboutBuild: 'Bu sürüm', aboutCaps: 'Bu cihazda neler çalışıyor',
    restore: 'Bir yedek dosyasından geri yükle', noFile: 'Dosya seçilmedi. Hiçbir şey değişmedi.',
    fieldDetailsAnalyte: /^Ne yazılır\?: Raporda yazan test adı/,
    fieldDetailsAnalyteAny: /^(Ne yazılır\?|Ayrıntıyı gizle): Raporda yazan test adı/,
    labAnalyteDetails: 'Benzer adlar ayrı tutulur: Human OS farklı iki adın aynı test olduğunu tahmin etmez.',
    medsAdd: 'İlaç ya da takviye ekle', medsName: /^Adı \(kutudaki gibi\)/, medsTookIt: 'Aldım', medsDose: 'Doz kaydet',
    versions: 'Sürümler', detailsToggle: /^Ayrıntılar: HbA1c$/, enteredOn: 'kayıt zamanı:',
    firstWelcome: 'Human OS ne yapar', firstLook: 'Görünüşünü seç', firstNext: 'İleri', firstLeave: /^(Atla|Başla)$/, firstAgain: 'Tanıtımı yeniden göster',
    empty: {
      Nutrition: 'Henüz kayıt yok. Başlamak için bir öğünü ya da içeceği kendi sözlerinle ekle.',
      Activity: 'Henüz kayıt yok. Başlamak için bir yürüyüş ya da antrenman ekle.',
      Conditions: 'Henüz kayıt yok. Başlamak için bir durumu ya da belirtiyi kendi sözlerinle ekle.',
      Preventive: 'Henüz kayıt yok. Başlamak için bir aşı, tarama ya da kontrol ekle.',
      Documents: 'Henüz kayıt yok. Başlamak için sakladığın bir belgeyi ve nerede durduğunu ekle.',
    },
    noWeight: 'Henüz ağırlık kaydı yok. Değeri alana yaz ve Kaydet\'e bas.',
    summaryTitle: 'Muayene için özet', summaryEmpty: 'Henüz kayıt yok. Kaydettiğin ağırlık, ölçüm ve tahlil sonuçları burada görünür.',
    derivedTitle: 'Kayıtlarından hesaplananlar',
    showHidden: 'Silinenleri ve geri çekilenleri göster',
    showHiddenHelp: 'Sildiğin ya da yanlışlıkla girildi diye işaretlediğin kayıtlar geçmişte kalır; görmek için bunu aç.',
    howTo: 'Human OS nasıl kullanılır', howToFirst: 'Bir sayı ekle',
  },
};
// Q012: the SYNTHETIC files, written by the tool at run time and never to
// the repository. Every rsID, position, genotype, gene symbol, ID and
// condition is invented, and each file says so. The first DNA file is
// Q010's (rs9100001–rs9100010). The second has its own invented rsIDs
// (rs9200001–rs9200006), none shared with the first. The ClinVar summary
// is in the layout of ClinVar's variant_summary.txt (its header line and
// the columns the app reads); three rows match the first file, one row
// matches only the second (so a silent re-match against the second file
// would show it), and one matches neither.
const SYNTHETIC_GENOME2_NAME = 'q012-synthetic-genome-2.txt';
const SYNTHETIC_GENOME2_ROWS = [
  ['rs9200001', '2', '120001', 'AC'], ['rs9200002', '4', '240002', 'TT'], ['rs9200003', '6', '360003', 'CG'],
  ['rs9200004', '9', '480004', 'AA'], ['rs9200005', '12', '600005', 'GT'], ['rs9200006', '20', '720006', 'CC'],
];
const SYNTHETIC_GENOME2 = [
  '# SYNTHETIC file generated by tools/flutter_screen_matrix.mjs (Q012) for the screen matrix.',
  "# It is not a person's data: every id, position and genotype is invented.",
  '# We are using reference human assembly build 37.',
  '# rsid\tchromosome\tposition\tgenotype',
  ...SYNTHETIC_GENOME2_ROWS.map((r) => r.join('\t')),
  '',
].join('\n');
const SYNTHETIC_CLINVAR_NAME = 'q012-synthetic-variant_summary.txt';
const CLINVAR_COLUMNS = ['#AlleleID', 'Type', 'Name', 'GeneID', 'GeneSymbol', 'HGNC_ID', 'ClinicalSignificance', 'ClinSigSimple',
  'LastEvaluated', 'RS# (dbSNP)', 'nsv/esv (dbVar)', 'RCVaccession', 'PhenotypeIDS', 'PhenotypeList', 'Origin', 'OriginSimple',
  'Assembly', 'ChromosomeAccession', 'Chromosome', 'Start', 'Stop', 'ReferenceAllele', 'AlternateAllele', 'Cytogenetic',
  'ReviewStatus', 'NumberSubmitters', 'Guidelines', 'TestedInGTR', 'OtherIDs', 'SubmitterCategories', 'VariationID',
  'PositionVCF', 'ReferenceAlleleVCF', 'AlternateAlleleVCF'];
// [rsID, gene symbol, significance, condition, chromosome, position, ref, alt, which DNA file it matches]
const SYNTHETIC_CLINVAR_ROWS = [
  ['rs9100001', 'SYNCLVA', 'Pathogenic', 'SYNTHETIC condition A', '1', '110001', 'A', 'G', 1],
  ['rs9100004', 'SYNCLVB', 'Uncertain significance', 'SYNTHETIC condition B', '3', '440004', 'G', 'A', 1],
  ['rs9100008', 'SYNCLVC', 'Benign', 'SYNTHETIC condition C', '17', '880008', 'A', 'G', 1],
  ['rs9200003', 'SYNCLVD', 'Pathogenic', 'SYNTHETIC condition D', '6', '360003', 'C', 'G', 2],
  ['rs9999999', 'SYNCLVE', 'Pathogenic', 'SYNTHETIC condition E', '8', '999999', 'T', 'C', 0],
];
const SYNTHETIC_CLINVAR = [
  '# SYNTHETIC file generated by tools/flutter_screen_matrix.mjs (Q012): not ClinVar data; every entry is invented.',
  CLINVAR_COLUMNS.join('\t'),
  ...SYNTHETIC_CLINVAR_ROWS.map(([rs, gene, sig, cond, chr, pos, ref, alt], i) => {
    const v = {
      '#AlleleID': `${9900001 + i}`, Type: 'single nucleotide variant', Name: `SYNTHETIC variant ${gene}`, GeneID: `${9700001 + i}`,
      GeneSymbol: gene, HGNC_ID: '-', ClinicalSignificance: sig, ClinSigSimple: '-1', LastEvaluated: '-', 'RS# (dbSNP)': rs.slice(2),
      'nsv/esv (dbVar)': '-', RCVaccession: '-', PhenotypeIDS: '-', PhenotypeList: cond, Origin: 'germline', OriginSimple: 'germline',
      Assembly: 'GRCh37', ChromosomeAccession: '-', Chromosome: chr, Start: pos, Stop: pos, ReferenceAllele: 'na', AlternateAllele: 'na',
      Cytogenetic: '-', ReviewStatus: 'criteria provided, single submitter', NumberSubmitters: '1', Guidelines: '-', TestedInGTR: 'N',
      OtherIDs: '-', SubmitterCategories: '1', VariationID: `${9800001 + i}`, PositionVCF: pos, ReferenceAlleleVCF: ref, AlternateAlleleVCF: alt,
    };
    return CLINVAR_COLUMNS.map((c) => v[c]).join('\t');
  }),
  '',
].join('\n');
// Lines the app reads (LineSplitter: the comment, the header and each row).
const SYNTHETIC_CLINVAR_LINES = SYNTHETIC_CLINVAR_ROWS.length + 2;
const SYNTHETIC_CLINVAR_FIRST = SYNTHETIC_CLINVAR_ROWS.filter((r) => r[8] === 1);
// What the files put on the page (names, rows, ClinVar's own words shown
// verbatim): not the app's words, so on a TR page these exact strings are
// removed before the English-word check, as whole tokens (the Q010
// pattern), in the Q012 cells only.
const Q012_FILE_TEXT = [SYNTHETIC_GENOME_NAME, ...SYNTHETIC_GENOME_ROWS.flat(), SYNTHETIC_GENOME2_NAME, ...SYNTHETIC_GENOME2_ROWS.flat(),
  SYNTHETIC_CLINVAR_NAME, ...[...new Set(SYNTHETIC_CLINVAR_ROWS.flatMap((r) => [r[1], r[2], r[3]]))], 'criteria provided, single submitter'];
for (const id of Q012_IDS) SYNTHETIC_FILE_TEXT[id] = Q012_FILE_TEXT;
const C_TEXT = {
  'en-US': {
    clinvarLoad: 'Load the ClinVar summary file',
    counts: (lines, found) => `${lines} lines read; ${found} ClinVar entries match variants in your DNA file.`,
    countsRe: /ClinVar entries match variants in your DNA file/,
    sig: 'ClinVar label: ',
    loaded2: `Read from ${SYNTHETIC_GENOME2_NAME}`,
    cleared: 'The ClinVar results were for the previous DNA file and have been cleared. Load the ClinVar summary file again to compare it with this file.',
  },
  'tr-TR': {
    clinvarLoad: 'ClinVar özet dosyasını yükle',
    counts: (lines, found) => `${lines} satır okundu; ${found} ClinVar kaydı DNA dosyandaki varyantlarla eşleşiyor.`,
    countsRe: /ClinVar kaydı DNA dosyandaki varyantlarla eşleşiyor/,
    sig: 'ClinVar etiketi: ',
    loaded2: `${SYNTHETIC_GENOME2_NAME} dosyasından okundu`,
    cleared: 'ClinVar sonuçları önceki DNA dosyası içindi ve temizlendi. Bu dosyayla karşılaştırmak için ClinVar özet dosyasını yeniden yükle.',
  },
};
// Q013: the SYNTHETIC times file, written at run time and never
// committed. Invented values on invented dates; the browser's zone is UTC.
// [line, outcome, what the row shows (word joiners and no-break spaces
// read as plain), the zone note: null, 'same' or 'differs']. The garbled
// line is 120 characters with no space or separator: letters and digits,
// with a "k" and a "p" in every 8 (so every drawn line has a letter above
// and one below the line, for the text-size check).
const SYNTHETIC_TIMES_NAME = 'q013-synthetic-times.csv';
const GARBLED = Array.from({ length: 15 }, (_, i) => `k${'ABCDEFGHJKLMNRS'[i]}${i % 10}pz${'qrstuvwxyzabcde'[i]}w${(i * 7) % 10}`).join('');
if (GARBLED.length !== 120 || /[\s,;"]/.test(GARBLED)) throw new Error('Q013 garbled line is not 120 characters without a break');
const TIMES_ROWS = [
  ['2026-11-20 07:45:30,Body weight,72.4,kg', 'add', null],
  ['2026-11-20T08:15:00Z,Body weight,72.3,kg', 'add', 'same'],
  ['2026-11-21T07:45:30+03:00,Body weight,72.2,kg', 'add', 'differs'],
  ['2026-11-21T08:00:00.5Z,Body weight,72.1,kg', 'fraction', null],
  ['2026-11-21T09:00:00+15:00,Body weight,72.0,kg', 'offset', null],
  ['2026-11-22 24:00,Body weight,71.9,kg', 'endOfDay', null],
  [GARBLED, 'columns', null],
];
const SYNTHETIC_TIMES = `${['date,kind,value,unit', ...TIMES_ROWS.map((r) => r[0])].join('\n')}\n`;
const TIMES_COUNTS = { add: TIMES_ROWS.filter((r) => r[1] === 'add').length, skip: TIMES_ROWS.filter((r) => r[1] !== 'add').length };
const TIMES_GARBLED_LINE = TIMES_ROWS.findIndex((r) => r[0] === GARBLED) + 2;
const TIMES_DIFFERS_LINE = TIMES_ROWS.findIndex((r) => r[2] === 'differs') + 2;
// The words of the Q013 import cells (lib/src/l10n/strings.dart).
const T13_TEXT = {
  'en-US': {
    weight: 'Body weight',
    counts: `${TIMES_COUNTS.add} will be added · ${TIMES_COUNTS.skip} skipped`,
    same: 'On this device\'s clock: 2026-11-20 08:15:00 (the file\'s time zone, UTC, is the same as this device\'s).',
    differs: 'The file gives this time in UTC+03:00; at that moment this device\'s time zone is UTC. On this device\'s clock it is 2026-11-21 04:45:30. It is the same moment and is saved as that moment.',
    reasons: {
      fraction: 'the time has a fraction of a second. Human OS keeps times to the whole second and never rounds or cuts them, so this line is skipped. To add it, write the time to the second, for example 07:45:30.',
      offset: '“+15:00” is not a real time zone. Time zones run from UTC−12:00 to UTC+14:00, in steps of 15 minutes.',
      endOfDay: '24:00 is the end of the day. Human OS reads that moment only as 00:00 of the next day, so this line is skipped. To add it, write 2026-11-23 00:00.',
      columns: 'the line does not have four parts (date, kind, value, unit).',
    },
  },
  'tr-TR': {
    weight: 'Vücut ağırlığı',
    counts: `${TIMES_COUNTS.add} eklenecek · ${TIMES_COUNTS.skip} atlanacak`,
    same: 'Bu cihazın saatiyle: 2026-11-20 08:15:00 (dosyadaki saat dilimi, UTC, bu cihazınkiyle aynı).',
    differs: 'Dosya bu saati UTC+03:00 saat dilimine göre veriyor; o anda bu cihazın saat dilimi UTC. Bu cihazın saatiyle 2026-11-21 04:45:30. Aynı an; o an olarak kaydedilir.',
    reasons: {
      fraction: 'saatte saniyenin bir kesri var. Human OS saatleri tam saniyeyle tutar, asla yuvarlamaz ya da kesmez; bu yüzden bu satır atlanır. Eklemek için saati saniyesine kadar yaz, örneğin 07:45:30.',
      offset: '“+15:00” gerçek bir saat dilimi değil. Saat dilimleri UTC−12:00 ile UTC+14:00 arasındadır ve 15 dakikalık adımlarla değişir.',
      endOfDay: '24:00 günün sonudur. Human OS bu anı yalnız ertesi günün 00:00\'ı olarak okur; bu yüzden bu satır atlanır. Eklemek için 2026-11-23 00:00 yaz.',
      columns: 'satırda dört parça yok (tarih, tür, değer, birim).',
    },
  },
};
// What each row shows as the file wrote it (date, then the kind in the
// page's language and the value with its unit; the garbled line quoted).
const timesWhat = (row, locale) => {
  if (row[0] === GARBLED) return `"${GARBLED}"`;
  const [date, , value, unit] = row[0].split(',');
  return `${date} · ${T13_TEXT[locale].weight} · ${value} ${unit}`;
};
// Q013: ClinVar summaries cut short, from the Q012 summary (7 lines read,
// 3 entries matching the first DNA file). The .txt keeps the comment, the
// header and two whole rows, then stops in the middle of the third row
// (read so far, it would give 4 or 5 lines and 2 matches: a partial count
// differs from the complete one). The .gz is the whole summary gzipped,
// cut to its first half.
const SYNTHETIC_CLINVAR_CUT_TXT_NAME = 'q013-synthetic-variant_summary-cut.txt';
const SYNTHETIC_CLINVAR_CUT_TXT = (() => {
  const lines = SYNTHETIC_CLINVAR.split('\n');
  const third = lines[4];
  return `${lines.slice(0, 4).join('\n')}\n${third.slice(0, Math.floor(third.length / 2))}`;
})();
const SYNTHETIC_CLINVAR_CUT_GZ_NAME = 'q013-synthetic-variant_summary.txt.gz';
const SYNTHETIC_CLINVAR_GZ = gzipSync(Buffer.from(SYNTHETIC_CLINVAR, 'utf8'));
const SYNTHETIC_CLINVAR_CUT_GZ = SYNTHETIC_CLINVAR_GZ.subarray(0, Math.floor(SYNTHETIC_CLINVAR_GZ.length / 2));
const G13_TEXT = {
  'en-US': {
    incomplete: 'This file looks incomplete; the download may have been interrupted. Nothing from it was used. Download it again and load the new copy.',
    gzHere: 'This build cannot unpack .gz files. Unpack it first (to "variant_summary.txt") and load that.',
    // Q013 fix: under the reason when an earlier result is still shown.
    earlierKept: 'The results below are from the ClinVar file you loaded before.',
    reading: /^Reading… /,
  },
  'tr-TR': {
    incomplete: 'Bu dosya eksik görünüyor; indirme yarıda kesilmiş olabilir. Dosyadan hiçbir şey kullanılmadı. Dosyayı yeniden indir ve yeni kopyayı yükle.',
    gzHere: 'Bu sürüm .gz dosyalarını açamıyor. Önce dosyayı aç ("variant_summary.txt" olarak) ve onu yükle.',
    earlierKept: 'Aşağıdaki sonuçlar daha önce yüklediğin ClinVar dosyasından.',
    reading: /^Okunuyor… /,
  },
};
// On a TR page, the Q013 Genetics cells show the same files as the Q012
// cells (names, rows, ClinVar's own words), as whole tokens.
for (const id of Q013_GEN_IDS) SYNTHETIC_FILE_TEXT[id] = Q012_FILE_TEXT;
// English words that must not appear on a Turkish screen (Q005). Tokens are
// whole words; names that are the same in both languages are allowed
// (the product name, test names typed by the matrix, the language chip
// "English", palette names).
const EN_WORDS = new Set(('the and of to your you add save saved record records recorded nothing yet with from this that is are show more back next skip '
  + 'start open close cancel delete edit settings today labs timeline about help how what when where which for none no yes done step steps '
  + 'value values measurement measurements weight summary visit worked out press type tap click choose select field here there its be '
  + 'will new old time date note notes chart result results entered details version versions build device data file files backup restore '
  + 'light dark system palette standard lock learn guide body medicines supplements nutrition activity conditions symptoms documents '
  + 'preventive vaccinations screenings check ups more menu search clear dismiss scrim').split(/\s+/));
const EN_ALLOWED = new Set(['human', 'os', 'hba1c', 'english', 'matrix', 'axolotl', 'trans', 'vitamin', 'd']);
// U046 follow-up: the named exceptions, exact. The TR plant-chemicals
// intro quotes the USDA site's English button (the person has to find it on
// an English-only site) and glosses it in Turkish. Only this quoted
// substring, on this screen and in this locale, is removed before the check,
// so any other English in the same label still fails. Quoted text in
// general is never allowed.
const EN_ON_TR_EXCEPTIONS = [
  { screen: 'Plant chemicals', locale: 'tr-TR', text: '"Download these results as: CSV"', reason: 'foreign site UI label, glossed' },
  // Q010: the same page with a synthetic file loaded (the intro unchanged).
  { screen: 'Plant chemicals: synthetic file', locale: 'tr-TR', text: '"Download these results as: CSV"', reason: 'foreign site UI label, glossed' },
  // Q010 review: the same pattern on TR Genetics with a file loaded. The
  // dbSNP, UniProt and ClinVar steps quote those English-only sites' own
  // menu path, filter, button, format and column labels and ClinVar's file
  // name verbatim (constants beside usdaCsvButton in lib/src/l10n/
  // strings.dart), each glossed in Turkish; the app's own words around
  // them are Turkish. Exact quoted strings, only those the page shows with
  // a file loaded in a web build (ClinVar's web note names the unpacked
  // .txt), on this screen and locale; the refusal texts are not reached by
  // any cell and are not excepted.
  ...[
    ['"Send to > File > Format: Summary > Create File"', 'foreign site UI label, glossed'], // dbSNP menu path
    ['"variant_summary.txt.gz"', 'foreign site file name, glossed'], // ClinVar
    ['"variant_summary.txt"', 'foreign site file name, glossed'], // ClinVar, the web note
    ['"Reviewed"', 'foreign site UI label, glossed'], // UniProt filter
    ['"Download"', 'foreign site UI label, glossed'], // UniProt button
    ['"Format: TSV"', 'foreign site UI label, glossed'], // UniProt format
    ['"Gene Names"', 'foreign site UI label, glossed'], // UniProt columns
    ['"Protein names"', 'foreign site UI label, glossed'],
    ['"Function [CC]"', 'foreign site UI label, glossed'],
    // Q012: the same Genetics page with a file loaded, so the same quoted
    // labels, and no others. Q013: the same page in the three new cut-file
    // cells (the .gz cell's web reason quotes "variant_summary.txt", the
    // entry already listed), and no others.
  ].flatMap(([text, reason]) => ['Genetics: synthetic file', ...Q012_IDS, ...Q013_GEN_IDS].map((screen) => ({ screen, locale: 'tr-TR', text, reason }))),
  // Q011: the TR import guide lists, for each kind, the names a file may
  // use (D-057: the code, the Turkish and the English name). The code and
  // the English name are the file's own words, not the app's: exact
  // strings, on this screen and locale only (the code after "Kod: ", the
  // English name after "Bu ad da olur: ").
  ...IMPORT_KINDS.flatMap(([code, en]) => [
    { text: `Kod: ${code}`, reason: 'kind code a file may use' },
    { text: `Bu ad da olur: ${en}`, reason: 'English kind name a file may use' },
  ]).flatMap((e) => ['Import: guide', 'Import: cancel'].map((screen) => ({ screen, locale: 'tr-TR', ...e }))),
  // The example's glucose line writes the kind by its code. Cancel goes
  // back to the same guide, so its cell has the same entries.
  ...['Import: guide', 'Import: cancel'].map((screen) => ({ screen, locale: 'tr-TR', text: 'glucose.capillary;', reason: 'kind code a file may use (the example line)' })),
  // Q011: the synthetic file's own name, shown as chosen (the Q010
  // pattern; an exact substring, not a whole token, because a parent
  // node's text runs straight on into the next line: "…csv4 eklenecek").
  // Q011 review: a line skipped for its date now names its kind in
  // Turkish, so the preview's quoted "Body weight" is no longer excepted.
  ...['Import: preview', 'Import: summary', 'Timeline: imported record'].map((screen) => ({ screen, locale: 'tr-TR', text: SYNTHETIC_IMPORT_NAME, reason: 'the synthetic file\'s own name, as chosen' })),
  // Q016: the same preview after the refused save (the same file name).
  { screen: 'Import: nothing saved', locale: 'tr-TR', text: SYNTHETIC_IMPORT_NAME, reason: 'the synthetic file\'s own name, as chosen' },
];
// U047 (Q011 FU-2): the app keeps a file name whole on its line with a
// word joiner (U+2060) after each hyphen and a no-break space for each
// space (unbrokenFileName, strings.dart); dates and ids use U+2060 too. A
// non-breaking hyphen (U+2011) is accepted for a hyphen as well. This
// matches [t] as shown, with or without those marks; [flags] as RegExp's.
function joinTolerant(t, flags = '') {
  const one = (c) => (c === ' ' ? '[ \\u00A0]' : c === '-' ? '[-\\u2011]' : esc(c));
  return new RegExp([...t].map(one).join('[\\u2060\\u200B]*'), flags);
}
const englishIn = (label, screen = null, locale = null) => {
  // An exact exception, also where the app joined it (U047).
  for (const e of EN_ON_TR_EXCEPTIONS) if (e.screen === screen && e.locale === locale) label = label.replace(joinTolerant(e.text, 'g'), ' ');
  // Q010: in a synthetic-file cell, the file's own name, header and cells
  // (shown as the file wrote them) are not the app's words; the app's own
  // text around them (labels, glosses, notes) is still checked.
  // Whole tokens only, so a genotype "A" never removes part of a word.
  if (locale === 'tr-TR') for (const t of [...(SYNTHETIC_FILE_TEXT[screen] ?? [])].sort((a, b) => b.length - a.length)) label = label.replace(new RegExp(`(?<![\\p{L}\\p{N}])${esc(t)}(?![\\p{L}\\p{N}])`, 'gu'), ' ');
  const words = label.toLowerCase().split(/[^\p{L}\p{N}']+/u).map((w) => w.replace(/'.*$/, '')).filter(Boolean);
  return words.filter((w) => EN_WORDS.has(w) && !EN_ALLOWED.has(w));
};

// MATRIX_ONLY=<regex> limits the run to groups whose "variant vp locale"
// matches (for debugging the tool); MATRIX_VERBOSE=1 logs each step.
if (process.env.MATRIX_ONLY) {
  const re = new RegExp(process.env.MATRIX_ONLY);
  GROUPS.splice(0, GROUPS.length, ...GROUPS.filter((g) => re.test(`${g.variant} ${g.vp} ${g.locale}`)));
}
// MATRIX_CELLS=<regex> keeps only the screens whose id matches.
if (process.env.MATRIX_CELLS) {
  const re = new RegExp(process.env.MATRIX_CELLS);
  for (const g of GROUPS) g.screens = g.screens.filter((id) => re.test(id));
}
const sweepShots = process.env.MATRIX_SWEEP_SHOTS ? new RegExp(process.env.MATRIX_SWEEP_SHOTS) : null;
const log = (...a) => { if (process.env.MATRIX_VERBOSE) console.log(new Date().toISOString().slice(11, 19), ...a); };

// 48 dp: Material's minimum touch target (Q005; Q001–Q004 measured 44).
const MIN_TARGET = 48;
const TARGET_ROLES = ['button', 'link', 'tab', 'checkbox', 'switch', 'radio', 'menuitem', 'slider', 'option'];
const NAMED_ROLES = ['button', 'link', 'tab'];
// Flutter's MaterialLocalizations.scrimLabel (en, tr): the modal barrier.
const SCRIM = /^(Scrim|opaklık katmanı)$/i;

// ---- one pass over every group -----------------------------------------------
const browser = await chromium.launch(process.env.CHROME_EXECUTABLE ? { executablePath: process.env.CHROME_EXECUTABLE } : {});
const browserVersion = browser.version();

const cellId = (g, screen) => `${g.variant}|${g.vp}|${g.locale}|${screen}`;

// U045: theme_applied measures the rendered page. The Standard palette's
// surface, card and raised-container colours of each theme
// (standardTokens, lib/src/presentation/theme/human_os_theme.dart); dark
// is the default. A cell's screenshot is read back in a blank page and its
// pixels counted: the theme is applied when the page's most common colour
// is one of the expected theme's three (or one of them seen through the
// black 54 % modal barrier of a sheet or dialog) and those cover at least
// a quarter of the window (every 4th pixel, each channel within 3).
// Q016: `containerHighest` is the theme's surfaceContainerHighest
// (human_os_theme.dart), the import page's notice box; at 2x text on 320 dp
// the "Nothing was saved" notice fills about half the window, so it is the
// most common colour there. It is a surface of the same theme, as the
// others are; the dark/light share rule is unchanged.
const THEME_SURFACES = {
  dark: { surface: '101819', card: '172224', container: '1d2b2d', containerHighest: '223234' },
  light: { surface: 'f6f8f8', card: 'ffffff', container: 'eef2f2', containerHighest: 'e8eded' },
};
let colourPage = null;
async function surfaceColours(file) {
  colourPage ??= await browser.newPage();
  const b64 = (await readFile(file)).toString('base64');
  return colourPage.evaluate(async ({ b64, themes }) => {
    const img = new Image();
    img.src = `data:image/png;base64,${b64}`;
    await img.decode();
    const c = document.createElement('canvas');
    c.width = img.width;
    c.height = img.height;
    const ctx = c.getContext('2d', { willReadFrequently: true });
    ctx.drawImage(img, 0, 0);
    const d = ctx.getImageData(0, 0, c.width, c.height).data;
    const rgb = (h) => [0, 2, 4].map((i) => parseInt(h.slice(i, i + 2), 16));
    // A sheet's or dialog's modal barrier is Material's black at 54 %
    // (Colors.black54): the surfaces seen through it count as well.
    const tokens = Object.entries(themes).flatMap(([t, set]) => Object.entries(set).flatMap(([k, h]) => {
      const v = rgb(h);
      return [{ t, k, v }, { t, k: `${k} under the scrim`, v: v.map((c) => Math.round(c * (1 - 138 / 255))) }];
    }));
    const hits = Object.fromEntries(tokens.map((x) => [`${x.t}.${x.k}`, 0]));
    // A pixel counts once for its theme's share, however many of its
    // tokens it is near (Q016: containerHighest under the scrim is within
    // 3 of the surface itself).
    const themeHits = Object.fromEntries(Object.keys(themes).map((t) => [t, 0]));
    const counts = new Map();
    let n = 0;
    for (let i = 0; i < d.length; i += 16) {
      n++;
      const key = ((d[i] << 16) | (d[i + 1] << 8) | d[i + 2]).toString(16).padStart(6, '0');
      counts.set(key, (counts.get(key) ?? 0) + 1);
      const seen = new Set();
      for (const x of tokens) {
        if (Math.abs(d[i] - x.v[0]) <= 3 && Math.abs(d[i + 1] - x.v[1]) <= 3 && Math.abs(d[i + 2] - x.v[2]) <= 3) { hits[`${x.t}.${x.k}`]++; seen.add(x.t); }
      }
      for (const t of seen) themeHits[t]++;
    }
    const [top, topN] = [...counts.entries()].sort((a, b) => b[1] - a[1])[0];
    const share = (t) => themeHits[t] / n;
    const near = (h, v) => { const w = rgb(h); return w.every((c, i) => Math.abs(c - v[i]) <= 3); };
    const topTheme = tokens.find((x) => near(top, x.v));
    return { top, topShare: topN / n, topIs: topTheme ? `${topTheme.t}.${topTheme.k}` : null, share: Object.fromEntries(Object.keys(themes).map((t) => [t, share(t)])) };
  }, { b64, themes: THEME_SURFACES });
}

// U046 follow-up: 2× text measured on a paragraph is normalised by its
// line count, so a paragraph that only wraps onto more lines (text scaled
// 1.3× gives about 1.3² the height) cannot pass. The paragraph's box is
// cut from a screenshot and its rows of ink counted: a line is a run of
// rows with ink (a pixel at least 60 away, in some channel, from the
// crop's most common colour), separated by at least one row without; runs
// lower than 40 % of the tallest (the dot of an i, an accent) are not
// lines. Returns null when the box is not wholly inside the window.
// With `pitch` (Q016, a snack bar: its 14 px padding above and below would
// weigh on a three-line box as much as a line), the line height is the
// distance from the first line's top to the last line's top over the
// lines between them; with one line it is not measured.
async function perLine(page, loc, vp, { pitch = false } = {}) {
  const b = await loc.boundingBox({ timeout: 2_000 }).catch(() => null);
  if (!b || b.height < 4 || b.x < 0 || b.y < 0 || b.x + b.width > vp.width + 0.5 || b.y + b.height > vp.height + 0.5) return null;
  const clip = { x: Math.floor(b.x), y: Math.floor(b.y), width: Math.max(1, Math.min(vp.width - Math.floor(b.x), Math.ceil(b.width))), height: Math.max(1, Math.min(vp.height - Math.floor(b.y), Math.ceil(b.height))) };
  const png = await page.screenshot({ clip }).catch(() => null);
  if (!png) return null;
  colourPage ??= await browser.newPage();
  const bands = await colourPage.evaluate(async (b64) => {
    const img = new Image();
    img.src = `data:image/png;base64,${b64}`;
    await img.decode();
    const c = document.createElement('canvas');
    c.width = img.width;
    c.height = img.height;
    const ctx = c.getContext('2d', { willReadFrequently: true });
    ctx.drawImage(img, 0, 0);
    const d = ctx.getImageData(0, 0, c.width, c.height).data;
    const counts = new Map();
    for (let i = 0; i < d.length; i += 4) { const k = (d[i] << 16) | (d[i + 1] << 8) | d[i + 2]; counts.set(k, (counts.get(k) ?? 0) + 1); }
    const bg = [...counts.entries()].sort((a, b) => b[1] - a[1])[0][0];
    const bgc = [(bg >> 16) & 255, (bg >> 8) & 255, bg & 255];
    const runs = [];
    let start = -1;
    for (let y = 0; y <= c.height; y++) {
      let ink = false;
      if (y < c.height) for (let x = 0; x < c.width && !ink; x++) { const i = (y * c.width + x) * 4; ink = Math.abs(d[i] - bgc[0]) >= 60 || Math.abs(d[i + 1] - bgc[1]) >= 60 || Math.abs(d[i + 2] - bgc[2]) >= 60; }
      if (ink && start < 0) start = y;
      if (!ink && start >= 0) { runs.push([start, y - start]); start = -1; }
    }
    return runs;
  }, png.toString('base64'));
  const tall = Math.max(0, ...bands.map(([, h]) => h));
  const real = bands.filter(([, h]) => h >= 0.4 * tall);
  const lines = real.length;
  if (!lines) return null;
  if (pitch) {
    if (lines < 2) return null;
    // A line's top: the lowest run top of a line with a capital or an
    // ascender; runs of one line start within a few px, so the steps
    // between consecutive tops are the pitch.
    const step = (real[lines - 1][0] - real[0][0]) / (lines - 1);
    return { height: b.height, lines, lineHeight: Math.round(step * 10) / 10, pitch: true };
  }
  return { height: b.height, lines, lineHeight: Math.round((b.height / lines) * 10) / 10 };
}

// Q011: the colours of an import preview row, cut from a screenshot. Its
// most common colour is the background; ink is every pixel at least 60
// away from it in some channel. The row's outcome line starts with its
// icon at the row's left edge (20 dp at 1×; U050: it grows with the
// text, 40 dp at 2×), its words 28 dp further right (48 at 2×), and
// the lines above it (the line number and the file's text) start at the
// left edge too: so the lowest run of ink in the left 22 px is the icon,
// and the ink right of it from the icon's top down is the outcome's
// words. Each colour is the ink colour farthest from the background (a
// text's or icon's own colour; anti-aliasing only blends it towards the
// background) among the pixels that hold it at least 5 times. Also the
// share of vivid ink in the whole row (a channel spread of 90 or more: red,
// amber, green and the like, as a status colour would be; grey text and
// its anti-aliasing stay well under it).
// U051 (Q014 R-3): the furthest right, in px from the row's left, an
// outcome icon's right edge is taken to be: the largest icon (40 dp at
// 2× text, U050) and a little slack. Ink that runs on past it is an icon
// touching its words (iconTouchesText), not a wider icon.
const ICON_END_MAX = 44;

async function inkStats(page, b, vp) {
  const x = Math.max(0, Math.floor(b.x));
  const y = Math.max(0, Math.floor(b.y));
  const clip = { x, y, width: Math.max(1, Math.min(vp.width, Math.ceil(b.x + b.width)) - x), height: Math.max(1, Math.min(vp.height, Math.ceil(b.y + b.height)) - y) };
  const png = await page.screenshot({ clip }).catch(() => null);
  if (!png) return null;
  colourPage ??= await browser.newPage();
  return colourPage.evaluate(async ([b64, maxEnd]) => {
    const img = new Image();
    img.src = `data:image/png;base64,${b64}`;
    await img.decode();
    const c = document.createElement('canvas');
    c.width = img.width;
    c.height = img.height;
    const ctx = c.getContext('2d', { willReadFrequently: true });
    ctx.drawImage(img, 0, 0);
    const d = ctx.getImageData(0, 0, c.width, c.height).data;
    const W = c.width;
    const H = c.height;
    const counts = new Map();
    for (let i = 0; i < d.length; i += 4) { const k = (d[i] << 16) | (d[i + 1] << 8) | d[i + 2]; counts.set(k, (counts.get(k) ?? 0) + 1); }
    const bg = [...counts.entries()].sort((p, q) => q[1] - p[1])[0][0];
    const bgc = [(bg >> 16) & 255, (bg >> 8) & 255, bg & 255];
    const at = (px, py) => (py * W + px) * 4;
    const isInk = (i) => Math.abs(d[i] - bgc[0]) >= 60 || Math.abs(d[i + 1] - bgc[1]) >= 60 || Math.abs(d[i + 2] - bgc[2]) >= 60;
    const hex = (k) => k.toString(16).padStart(6, '0');
    // The colour farthest from the background among those seen 5 times.
    const own = (x0, x1, y0, y1) => {
      const m = new Map();
      for (let py = y0; py < y1; py++) for (let px = x0; px < x1; px++) {
        const i = at(px, py);
        if (!isInk(i)) continue;
        const k = (d[i] << 16) | (d[i + 1] << 8) | d[i + 2];
        m.set(k, (m.get(k) ?? 0) + 1);
      }
      const dist = (k) => Math.abs(((k >> 16) & 255) - bgc[0]) + Math.abs(((k >> 8) & 255) - bgc[1]) + Math.abs((k & 255) - bgc[2]);
      const best = [...m.entries()].filter(([, n]) => n >= 5).sort((p, q) => dist(q[0]) - dist(p[0]))[0];
      return best ? hex(best[0]) : null;
    };
    let n = 0;
    let vivid = 0;
    for (let i = 0; i < d.length; i += 4) {
      if (!isInk(i)) continue;
      n++;
      if (Math.max(d[i], d[i + 1], d[i + 2]) - Math.min(d[i], d[i + 1], d[i + 2]) >= 90) vivid++;
    }
    // The icon: the lowest run of rows with ink in the left 22 px.
    const band = Math.min(22, W);
    const rowInk = (py) => { for (let px = 0; px < band; px++) if (isInk(at(px, py))) return true; return false; };
    let bottom = -1;
    for (let py = H - 1; py >= 0 && bottom < 0; py--) if (rowInk(py)) bottom = py;
    let top = bottom;
    while (top > 0 && rowInk(top - 1)) top--;
    const icon = bottom < 0 ? null : own(0, band, top, bottom + 1);
    // Q014 (U050): the icon grows with the text (40 dp at 2×), so its
    // words start further right; they are read from the icon's right
    // edge (4 empty columns in its rows) when that is past 28. U051 (Q014
    // R-3): the edge is capped at the largest icon (ICON_END_MAX); ink
    // that runs on past it is an icon touching its words, reported as
    // iconTouchesText rather than taken for a wider icon.
    const colInk = (px) => { for (let py = top; py <= bottom; py++) if (isInk(at(px, py))) return true; return false; };
    let iconEnd = 0;
    let iconTouchesText = false;
    if (bottom >= 0) {
      let px = 0;
      while (px < W && !colInk(px)) px++;
      let gap = 0;
      for (; px < W && gap < 4; px++) gap = colInk(px) ? 0 : gap + 1;
      iconTouchesText = px - gap > maxEnd;
      iconEnd = Math.min(px - gap, maxEnd);
    }
    const from = Math.max(28, iconEnd);
    const words = bottom < 0 || W <= from ? null : own(from, W, top, H);
    return { bg: hex(bg), inkPixels: n, icon, iconBox: bottom < 0 ? null : [top, bottom + 1], iconEnd: bottom < 0 ? null : iconEnd, iconTouchesText, words, vivid: n ? Math.round((vivid / n) * 1000) / 1000 : 0 };
  }, [png.toString('base64'), ICON_END_MAX]);
}

// Q013: the rows of ink of an import preview row, right of its outcome
// icon (x from 28, so the icon is left out; Q014: from the icon's right
// edge when it is wider, as at 2× text since U050). The icon is the lowest run of
// ink in the left 22 px (as in inkStats); the outcome's first line is the
// run of ink that overlaps it, and the file's text is every run between
// the line number (the first run) and the icon's top. Heights in px.
async function rowBands(page, b, vp) {
  const x = Math.max(0, Math.floor(b.x));
  const y = Math.max(0, Math.floor(b.y));
  const clip = { x, y, width: Math.max(1, Math.min(vp.width, Math.ceil(b.x + b.width)) - x), height: Math.max(1, Math.min(vp.height, Math.ceil(b.y + b.height)) - y) };
  const png = await page.screenshot({ clip }).catch(() => null);
  if (!png) return null;
  colourPage ??= await browser.newPage();
  return colourPage.evaluate(async ([b64, maxEnd]) => {
    const img = new Image();
    img.src = `data:image/png;base64,${b64}`;
    await img.decode();
    const c = document.createElement('canvas');
    c.width = img.width;
    c.height = img.height;
    const ctx = c.getContext('2d', { willReadFrequently: true });
    ctx.drawImage(img, 0, 0);
    const d = ctx.getImageData(0, 0, c.width, c.height).data;
    const W = c.width;
    const H = c.height;
    const counts = new Map();
    for (let i = 0; i < d.length; i += 4) { const k = (d[i] << 16) | (d[i + 1] << 8) | d[i + 2]; counts.set(k, (counts.get(k) ?? 0) + 1); }
    const bg = [...counts.entries()].sort((p, q) => q[1] - p[1])[0][0];
    const bgc = [(bg >> 16) & 255, (bg >> 8) & 255, bg & 255];
    const isInk = (px, py) => { const i = (py * W + px) * 4; return Math.abs(d[i] - bgc[0]) >= 60 || Math.abs(d[i + 1] - bgc[1]) >= 60 || Math.abs(d[i + 2] - bgc[2]) >= 60; };
    const rowHas = (py, x0, x1) => { for (let px = x0; px < x1; px++) if (isInk(px, py)) return true; return false; };
    const band = Math.min(22, W);
    let bottom = -1;
    for (let py = H - 1; py >= 0 && bottom < 0; py--) if (rowHas(py, 0, band)) bottom = py;
    let top = bottom;
    while (top > 0 && rowHas(top - 1, 0, band)) top--;
    // Q014 (U050): the icon grows with the text (40 dp at 2×); the runs
    // start right of its right edge (4 empty columns in its rows) when
    // that is past 28, so the outcome's first line is its words alone.
    // U051 (Q014 R-3): capped at ICON_END_MAX, as in inkStats.
    const colInk = (px) => { for (let py = top; py <= bottom; py++) if (isInk(px, py)) return true; return false; };
    let iconEnd = 0;
    let iconTouchesText = false;
    if (bottom >= 0) {
      let px = 0;
      while (px < W && !colInk(px)) px++;
      let gap = 0;
      for (; px < W && gap < 4; px++) gap = colInk(px) ? 0 : gap + 1;
      iconTouchesText = px - gap > maxEnd;
      iconEnd = Math.min(px - gap, maxEnd);
    }
    const from = Math.max(28, iconEnd);
    const runs = [];
    let start = -1;
    for (let py = 0; py <= H; py++) {
      const ink = py < H && W > from && rowHas(py, from, W);
      if (ink && start < 0) start = py;
      if (!ink && start >= 0) { runs.push([start, py]); start = -1; }
    }
    if (bottom < 0 || runs.length < 2) return { runs, icon: bottom < 0 ? null : [top, bottom + 1], from, iconTouchesText, what: [], whatMedian: null, status: null };
    const statusRun = runs.find(([a, z]) => a <= bottom && z > top);
    const what = runs.slice(1).filter(([, z]) => z <= top).map(([a, z]) => z - a);
    const sorted = [...what].sort((p, q) => p - q);
    return { runs, icon: [top, bottom + 1], from, iconTouchesText, what, whatMedian: sorted.length ? sorted[Math.floor(sorted.length / 2)] : null, status: statusRun ? statusRun[1] - statusRun[0] : null };
  }, [png.toString('base64'), ICON_END_MAX]);
}

async function runPass(root, mode) {
  const { server, base } = await serve(root);
  const buildHash = await sha256(join(root, 'main.dart.js')).catch(() => 'missing');
  const cells = {};
  for (const g of GROUPS) {
    const cacheFile = cacheDir ? join(cacheDir, `${mode}_${g.variant}_${g.vp}_${g.locale}_${buildHash.slice(0, 12)}.json`) : null;
    if (cacheFile) {
      const raw = await readFile(cacheFile, 'utf8').catch(() => null);
      if (raw) {
        try {
          const cached = JSON.parse(raw);
          const shotsOk = mode !== 'release' || (await Promise.all(
            Object.values(cached.cells ?? {}).map((c) => !c.screenshot || stat(join(out, c.screenshot)).then(() => true, () => false)),
          )).every(Boolean);
          if (cached.gitRev === gitRev && cached.buildHash === buildHash && cached.browser === browserVersion && shotsOk) {
            Object.assign(cells, cached.cells);
            process.stdout.write(`${mode} ${g.variant} ${g.vp} ${g.locale} cached\n`);
            continue;
          }
        } catch {}
      }
    }
    const groupKeys = [];
    const vp = VIEWPORTS[g.vp];
    const ctx = await browser.newContext({
      viewport: { width: vp.width, height: vp.height },
      locale: g.locale,
      // Q013: the browser's zone, where a group fixes it.
      ...(g.timezoneId ? { timezoneId: g.timezoneId } : {}),
      deviceScaleFactor: 1,
      ...(vp.touch ? { hasTouch: true, isMobile: true, userAgent: vp.ua } : {}),
    });
    const page = await ctx.newPage();
    if (g.fontSize) {
      await page.addInitScript((f) => {
        document.addEventListener('DOMContentLoaded', () => { document.documentElement.style.fontSize = f; });
      }, g.fontSize);
    }
    // Everything the page reports goes to the cell open at the time; what
    // happens while loading goes to the group's first cell.
    let sink = { pageErrors: [], consoleErrors: [], failedRequests: [], overflow: [], flutterErrors: [] };
    page.on('pageerror', (e) => sink.pageErrors.push(e.message.slice(0, 300)));
    page.on('console', (m) => {
      const t = m.text();
      if (m.type() === 'error') sink.consoleErrors.push(t.slice(0, 300));
      if (/overflowed by [\d.]+ pixels/.test(t)) sink.overflow.push((t.match(/A [A-Za-z]+ overflowed by [\d.]+ pixels on the \w+/) ?? [t.slice(0, 160)])[0]);
      else if (/EXCEPTION CAUGHT BY|Another exception was thrown/.test(t)) sink.flutterErrors.push(t.replace(/═+/g, '').trim().slice(0, 200));
    });
    page.on('requestfailed', (r) => sink.failedRequests.push(`${r.url()} (${r.failure()?.errorText ?? 'failed'})`));
    page.on('response', (r) => { if (r.status() >= 400) sink.failedRequests.push(`${r.url()} (HTTP ${r.status()})`); });

    log('load', g.variant, g.vp, g.locale);
    await page.goto(base, { waitUntil: 'load' });
    await page.waitForSelector('flutter-view', { state: 'attached', timeout: 120_000 });
    for (let i = 0; i < 60 && (await page.locator('flt-semantics').count()) === 0; i++) {
      // A mobile browser enables semantics only for a click at the centre of
      // the full-page placeholder (Flutter's MobileSemanticsEnabler).
      const ph = page.locator('flt-semantics-placeholder');
      if (vp.touch) await ph.click({ force: true, timeout: 2_000 }).catch(() => {});
      else await ph.dispatchEvent('click').catch(() => {});
      await page.waitForTimeout(500);
    }
    const H = (name) => page.getByRole('heading', { name, exact: true }).first();
    const names = Object.fromEntries(SCREENS[g.locale].map(([id, nav, heading, kind]) => [id, { nav, heading, kind }]));
    await H(names.Today.heading).waitFor({ timeout: 60_000 }).catch(() => {});
    const skip = page.getByRole('button', { name: /^(Skip|Atla)$/ }).first();
    if ((await skip.count()) > 0) await skip.click().catch(() => {});
    // A development web build keeps nothing between visits, so it never
    // offers first run at start (main.dart: offerFirstRun only with a
    // persistent store); U041 groups open it from Settings, "Show the
    // introduction again", the same screen pushed above Settings.
    let onFirstRun = false;

    const navItem = (name) => page.getByRole('tab', { name, exact: true }).or(page.getByRole('button', { name: new RegExp(`^${esc(name)}( |$)`) })).first();
    // After a palette change (and on desktop Settings since U038) Chromium
    // reports an empty full-window semantics node (pointer-events: auto)
    // above the page, so Playwright's actionability check refuses the
    // click. Retrying makes Playwright scroll the element into view through
    // the DOM, which moves Flutter's scrollables (a page jump and a shifted
    // palette row were seen, Q004) so a later click lands on another
    // control. Flutter hit-tests by position, so a control already on
    // screen is clicked at its centre, as a person's tap or click is.
    const tap = async (locator, timeout = 10_000) => {
      const b = await locator.boundingBox({ timeout: 3_000 }).catch(() => null);
      if (b && b.y >= 0 && b.y + b.height <= vp.height && b.x >= 0 && b.x + b.width <= vp.width) {
        await page.mouse.click(b.x + b.width / 2, b.y + b.height / 2);
        return;
      }
      try {
        await locator.click({ timeout: 3_000 });
      } catch {
        await locator.click({ timeout, force: true });
      }
    };
    const back = async () => {
      const b = page.getByRole('button', { name: BACK[g.locale] }).last();
      if ((await b.count()) === 0) return false;
      await tap(b, 5_000).catch((e) => log('back', e.message.split('\n')[0]));
      // Move pointer off the top-left Back button so its tooltip does not
      // linger over the underlying route's Back button or screenshots.
      await page.mouse.move(vp.width - 4, vp.height - 4).catch(() => {});
      await page.waitForTimeout(800);
      return true;
    };
    let inSettings = false;
    // Pushed routes above the shell (Settings = 1, Settings -> About = 2,
    // Labs -> LabGroup = 1).
    let pushed = 0;
    // A modal sheet (the Labs add sheet) closes with Escape, as a keyboard
    // or the system back gesture closes it.
    let sheetOpen = false;
    const closeSheet = async () => {
      if (!sheetOpen) return;
      await page.keyboard.press('Escape');
      await page.waitForTimeout(700);
      sheetOpen = false;
    };
    const pop = async () => {
      if (pushed <= 0) return;
      await back();
      pushed--;
      if (pushed === 0) inSettings = false;
    };
    const popAll = async () => {
      for (let i = 0; i < 6; i++) {
        if ((await page.getByRole('button', { name: BACK[g.locale] }).count()) === 0) break;
        await back();
      }
      pushed = 0;
      inSettings = false;
    };
    const open = async (id) => {
      const { nav, kind } = names[id];
      await closeSheet();
      if (kind === 'settings' && inSettings) {
        while (pushed > 1) await pop();
        await page.waitForTimeout(400);
        return;
      }
      await popAll();
      if (kind === 'tab') {
        await tap(navItem(nav));
      } else if (kind === 'area') {
        const onRail = page.getByRole('button', { name: nav, exact: true }).first();
        if ((await onRail.count()) === 0) {
          await tap(page.getByRole('tab', { name: MORE[g.locale], exact: true }).first());
          await page.waitForTimeout(700);
        }
        await tap(page.getByRole('button', { name: nav, exact: true }).or(page.getByText(nav, { exact: true })).last());
      } else {
        // The top-bar button (a rail also has a Settings item; either opens it).
        await tap(page.getByRole('button', { name: nav, exact: true }).first());
        inSettings = true;
        pushed = 1;
      }
      // Move pointer off nav tabs / top-bar icons so tooltips never linger
      // over screen buttons or screenshots.
      await page.mouse.move(vp.width - 4, vp.height / 2).catch(() => {});
      await page.waitForTimeout(700);
    };
    // Since U039 every screen scrolls wherever the pointer is: its scroll
    // view spans the whole body and only the content is the centred reading
    // column (U036, at most 840 dp). Wheel halfway between the body's left
    // edge (the rail's right edge on a shell screen, the window edge on a
    // pushed page or without a rail) and the content: over the side margin
    // on a wide window, over the 16 dp page padding on a narrow one.
    const bodyLeft = () => (pushed > 0 || onFirstRun || vp.width < 840 ? 0 : vp.width >= 1200 ? 257 : 81);
    const marginX = (left) => { const b = bodyLeft(); return Math.max(b + 2, Math.round((b + left) / 2)); };
    const pageX = async () => {
      const b = bodyLeft();
      const xs = await page.evaluate((b) => [...document.querySelectorAll('flt-semantics-host [role="heading"], flt-semantics-host h1, flt-semantics-host h2, flt-semantics-host h3, flt-semantics-host h4, flt-semantics-host h5, flt-semantics-host h6')]
        .map((e) => e.getBoundingClientRect()).filter((r) => r.width > 0 && r.top >= 64 && r.top < window.innerHeight && r.left >= b).map((r) => r.left), b).catch(() => []);
      return xs.length ? marginX(Math.min(...xs)) : b + 6;
    };
    // Left of the screen's heading, in the margin (or the page padding).
    const wheelX = async (id) => {
      if (names[id].kind === 'settings') return pageX();
      const b = await H(names[id].heading).boundingBox().catch(() => null);
      return b ? marginX(b.x) : bodyLeft() + 6;
    };
    const toTop = async (x) => {
      for (let i = 0; i < 8; i++) { await page.mouse.move(x, vp.height / 2); await page.mouse.wheel(0, -3000); await page.waitForTimeout(80); }
      await page.waitForTimeout(400);
    };

    // Targets reveal found at the end of their list with their bottom
    // still under the bottom bar (U042): a reader cannot scroll them clear
    // of the bar, so the cell fails on `not_cut_at_list_end`. Reset for
    // each cell.
    let cutAtListEnd = [];
    // The chips the cell picked (pickChip); reset for each cell.
    let chipPicks = new Map();
    // Q010: the disclosure button the cell opened, with aria-expanded read
    // before and after each tap (disclose); reset for each cell.
    let disclosure = null;
    // Wheel at x until [locator] sits inside the viewport (below a top bar,
    // above a bottom bar on touch layouts).
    const reveal = async (locator, x, inSheet = false) => {
      for (let i = 0; i < 60 && (await locator.count()) === 0; i++) {
        await page.mouse.move(x, vp.height / 2);
        await page.mouse.wheel(0, 300);
        await page.waitForTimeout(150);
      }
      const top = inSheet ? 0 : 64;
      // Above the bottom navigation bar on touch layouts (its tabs' top),
      // which is 80 px at 320x640; 85 when it is not found on a shell
      // screen. A pushed page (Settings, About, a tool, first run) has no
      // bar (Q006: the 85 px assumed there made the last row of Settings and
      // first run's buttons, clear of the window bottom, fail as cut): its
      // limit is the window's bottom, as on the desktop.
      const noBar = pushed > 0 || onFirstRun;
      const barTop = vp.touch && !inSheet ? await page.evaluate(([vh, noBar]) => {
        const tops = [...document.querySelectorAll('flt-semantics-host [role="tab"]')].map((e) => e.getBoundingClientRect().top).filter((t) => t > vh / 2);
        return tops.length ? Math.min(...tops) : noBar ? null : vh - 85;
      }, [vp.height, noBar]).catch(() => (noBar ? null : vp.height - 85)) : null;
      // In a sheet, its pinned Save and Cancel bar (SheetFrame, G-74) is
      // the limit, as the navigation bar is on a screen (U044; Q007: a
      // target under it counted as in view, "Labs: more from the report").
      // The bar is the row of Save / Cancel buttons at the window's bottom;
      // its top less the 8 dp above the buttons and the divider is the
      // limit. A sheet whose Save scrolls with its fields has no such bar.
      // Q008: the band must hold the bar's Save itself; a sheet whose own
      // Save scrolls with its fields ("Save measurement") and whose Cancel
      // passes near the window bottom has no bar.
      const sheetBar = inSheet ? await page.evaluate(([vh, words, saveWord]) => {
        const re = new RegExp(words);
        const nm = (e) => (e.getAttribute('aria-label') ?? e.textContent ?? '').trim();
        const bs = [...document.querySelectorAll('flt-semantics-host [role="button"]')]
          .filter((e) => re.test(nm(e)))
          .map((e) => ({ n: nm(e), r: e.getBoundingClientRect() }))
          .filter(({ r }) => r.width > 0 && r.top > vh / 2 && r.bottom >= vh - 80);
        if (!bs.some(({ n }) => new RegExp(saveWord).test(n))) return null;
        return Math.min(...bs.map(({ r }) => r.top)) - 9;
      }, [vp.height, SHEET_BAR[g.locale], SHEET_SAVE[g.locale]]).catch(() => null) : null;
      const bottom = sheetBar ?? barTop ?? vp.height - 10;
      if (inSheet) log('reveal', 'limit', sheetBar != null ? `sheet Save bar at ${Math.round(sheetBar)}` : `no sheet bar, window bottom ${bottom}`);
      // The bar's own Save or Cancel button is always in view; any other
      // target lying inside the bar's band is hidden by it (U044 review).
      const isBarButton = sheetBar != null && await locator.evaluate(
        (e, words) => new RegExp(words).test((e.getAttribute('aria-label') ?? e.textContent ?? '').trim()),
        SHEET_BAR[g.locale],
      ).catch(() => false);
      const inBar = (b) => isBarButton && b.y >= sheetBar && b.y + b.height <= vp.height;
      let prev = null;
      for (let i = 0; i < 30; i++) {
        const b = await locator.boundingBox({ timeout: 1_000 }).catch(() => null);
        // Flutter clips a semantics box at the list's edge, so a box that
        // ends exactly at the bar may be cut: it must end 2 px above it.
        if (b && b.y >= top && b.y + b.height <= bottom - 2) return true;
        if (b && inBar(b)) { log('reveal', 'in view: the sheet bar\'s own button', `${Math.round(b.y)} ${Math.round(b.height)}, bar top ${Math.round(sheetBar)}`); return true; }
        // Taller than the space between the bars (Q005: the Timeline switch
        // with its help line at 2× text): its top is in the upper third.
        if (b && b.height > bottom - top && b.y >= top && b.y <= top + (bottom - top) / 3) return true;
        // The list cannot move further (its end). Its bottom is not clear
        // of the bar (that returned above), so part of it stays hidden
        // under the bar: recorded as its own finding, which fails the cell
        // (U042; before, this counted as in view).
        if (b && prev && b.y >= top && Math.abs(b.y - prev.y) < 1 && Math.abs(b.height - prev.height) < 1) {
          // A box clipped at both ends of the list's viewport (a target
          // taller than the space; the viewport can start below 64, under
          // the development banner) does not move either, although the
          // list does (Q006: the Timeline switch with its help line, TR at
          // 2× text, 100..560 with the bar at 560). Wheel back up: if the
          // box still does not move but the page's pixels do, the list is
          // not at its end and the target fills the space; it counts as
          // the taller-than-the-space rule above counts it (top in the
          // upper third). A box at a real list end moves down, and a page
          // that does not move at all keeps its pixels: both stay cut.
          const clip = { x: 0, y: top, width: vp.width, height: Math.max(1, bottom - top) };
          const before = await page.screenshot({ clip }).catch(() => null);
          await page.mouse.move(x, vp.height / 2);
          await page.mouse.wheel(0, -40);
          await page.waitForTimeout(300);
          const u = await locator.boundingBox({ timeout: 1_000 }).catch(() => null);
          const after = await page.screenshot({ clip }).catch(() => null);
          await page.mouse.wheel(0, 40);
          await page.waitForTimeout(300);
          const fills = u && Math.abs(u.y - b.y) < 1 && Math.abs(u.height - b.height) < 1 && before && after && !before.equals(after);
          if (fills && b.y <= top + (bottom - top) / 3) {
            log('reveal', 'fills the list viewport (clipped at both ends)', `${Math.round(b.y)} ${Math.round(b.height)}`);
            return true;
          }
          cutAtListEnd.push(`box ${Math.round(b.x)},${Math.round(b.y)} ${Math.round(b.width)}x${Math.round(b.height)} ends at ${Math.round(b.y + b.height)}, ${sheetBar != null ? 'sheet Save bar' : 'bar'} top ${Math.round(bottom)}`);
          log('reveal', 'cut at list end', cutAtListEnd[cutAtListEnd.length - 1]);
          return false;
        }
        prev = b;
        log('reveal', i, b ? `${Math.round(b.x)},${Math.round(b.y)} ${Math.round(b.width)}x${Math.round(b.height)}` : 'no box');
        await page.mouse.move(x, vp.height / 2);
        // Bring the target to a third of the window (clear of a sheet's own
        // bottom bar); one already there but cut at the bottom moved by 0
        // before, so it moves by what is missing (Q005).
        // A target cut by the bar (partly in view) only moves up, by what is
        // missing, until its top reaches the top bar; one still wholly
        // below or above goes to a third.
        const third = b ? b.y - vp.height / 3 : 300;
        const cut = b && b.y >= top && b.y < bottom && b.y + b.height >= bottom - 2;
        const d = !b ? 300 : cut ? Math.min(b.y - top, Math.max(40, b.y + b.height - bottom + 8)) : b.y < top && b.y + b.height > top ? b.y - top - 8 : third;
        await page.mouse.wheel(0, Math.max(-400, Math.min(400, d)));
        await page.waitForTimeout(200);
      }
      return false;
    };
    // The extra cells (Q002/Q003): how each is reached, what it must show
    // (target), what is measured for 2x text (probe) and where to wheel.
    const T = X_TEXT[g.locale];
    let sheetX = 6;
    let labGroupsHeadingSeen = false;
    const xh = (name) => page.getByRole('heading', { name, exact: true }).first();
    // Q010: opens a disclosure button and reads its aria-expanded before
    // and after each tap. One already open is closed first, so the cell
    // itself makes the change from closed to open. [loc] must match the
    // button in both states (a field's details button changes its name).
    const disclose = async (loc) => {
      const read = () => loc.getAttribute('aria-expanded', { timeout: 2_000 }).catch(() => null);
      const name = (await loc.getAttribute('aria-label', { timeout: 2_000 }).catch(() => null)) || (await loc.textContent({ timeout: 2_000 }).catch(() => null)) || '';
      const states = [await read()];
      let taps = 0;
      if (states[0] === 'true') { await tap(loc); taps++; await page.waitForTimeout(600); states.push(await read()); }
      if (states[states.length - 1] !== 'true') { await tap(loc); taps++; await page.waitForTimeout(700); states.push(await read()); }
      disclosure = { name: name.trim().slice(0, 80), states, taps };
      log('disclose', JSON.stringify(disclosure));
    };
    const fillInSheet = async (pattern, text, replace = false) => {
      const box = page.getByRole('textbox', { name: pattern }).first();
      await reveal(box, sheetX, true);
      // Inside the field's box, near its node's top (Q017): the node also
      // holds the helper or error text under the box, several lines at 2x
      // text, and a tap at its middle landed there, which does not focus
      // the field (the correction's value stayed "6", the measurement's
      // "0").
      const fb = await box.boundingBox({ timeout: 2_000 }).catch(() => null);
      if (fb && fb.y >= 0 && fb.y + 28 <= vp.height && fb.x >= 0 && fb.x + fb.width <= vp.width) await page.mouse.click(fb.x + fb.width / 2, fb.y + Math.min(28, fb.height / 2));
      else await tap(box);
      await page.waitForTimeout(350);
      if (replace) {
        await page.keyboard.press('ControlOrMeta+A');
        await page.keyboard.press('Backspace');
        await page.waitForTimeout(150);
      }
      await page.keyboard.type(text, { delay: 40 });
      await page.waitForTimeout(150);
    };
    const addLab = async (analyte, value, unit, date) => {
      const add = page.getByRole('button', { name: T.labAdd, exact: true }).first();
      await reveal(add, await wheelX('Labs'));
      await tap(add);
      sheetOpen = true;
      await xh(T.labAddTitle).waitFor({ timeout: 15_000 });
      await page.waitForTimeout(500);
      const b = await xh(T.labAddTitle).boundingBox({ timeout: 2_000 }).catch(() => null);
      sheetX = b ? Math.max(2, b.x - 8) : 6;
      await fillInSheet(T.labAnalyte, analyte);
      await fillInSheet(T.labValue, value);
      await fillInSheet(T.labUnit, unit);
      if (date) await fillInSheet(T.labDate, date, true);
      await tap(page.getByRole('button', { name: T.save, exact: true }).first());
      await xh(T.labAddTitle).waitFor({ state: 'hidden', timeout: 15_000 }).catch(() => {});
      sheetOpen = false;
      await page.waitForTimeout(600);
    };
    const EXTRA = {
      'Labs: add sheet': {
        label: T.labAddTitle,
        target: () => xh(T.labAddTitle),
        sheet: true,
        x: () => sheetX,
        go: async () => {
          await open('Labs');
          await H(names.Labs.heading).waitFor({ timeout: 15_000 });
          // With 2x text on a small phone the button sits below the fold.
          const add = page.getByRole('button', { name: T.labAdd, exact: true }).first();
          await reveal(add, await wheelX('Labs'));
          await tap(add);
          sheetOpen = true;
          await xh(T.labAddTitle).waitFor({ timeout: 15_000 });
          await page.waitForTimeout(600);
          const b = await xh(T.labAddTitle).boundingBox({ timeout: 2_000 }).catch(() => null);
          sheetX = b ? Math.max(2, b.x - 8) : 6;
        },
      },
      'Labs: more from the report': {
        label: T.labInterval,
        target: () => xh(T.labInterval),
        sheet: true,
        x: () => sheetX,
        go: async () => {
          if (!sheetOpen) await EXTRA['Labs: add sheet'].go();
          const more = page.getByRole('button', { name: new RegExp(`^${esc(T.labMore)}`) }).first();
          await reveal(more, sheetX, true);
          if ((await more.getAttribute('aria-expanded').catch(() => null)) !== 'true') await tap(more);
          await page.waitForTimeout(700);
        },
      },
      'Labs: same test over time': {
        label: T.labGroupEvery,
        target: () => xh(T.labGroupEvery),
        x: () => null,
        col: true,
        go: async () => {
          await open('Labs');
          // Previous Labs cells may have scrolled the lazy list past its heading.
          await toTop(vp.touch ? 6 : Math.round(vp.width / 2));
          await H(names.Labs.heading).waitFor({ timeout: 15_000 });
          const lx = await wheelX('Labs');
          const btn = page.getByRole('button', { name: T.labGroupBtn, exact: true }).first();
          if ((await btn.count()) === 0) {
            await addLab('HbA1c', '5,4', '%', '2025-01-10');
            await toTop(lx);
            await addLab('HbA1c', '5,6', '%', '2026-10-03');
          }
          await toTop(lx);
          await reveal(btn, lx);
          labGroupsHeadingSeen = (await xh(T.labGroupsTitle).count()) > 0;
          await tap(btn);
          pushed = 1;
          await xh(T.labGroupTitle).waitFor({ timeout: 15_000 });
          await page.waitForTimeout(600);
        },
      },
      'Labs: field details': {
        label: T.labAnalyteDetails,
        disclosure: true,
        target: () => page.getByText(T.labAnalyteDetails, { exact: true }).or(page.getByLabel(T.labAnalyteDetails, { exact: true })).first(),
        sheet: true,
        x: () => sheetX,
        go: async () => {
          if (!sheetOpen) await EXTRA['Labs: add sheet'].go();
          const t = page.getByRole('button', { name: T.fieldDetailsAnalyteAny }).first();
          await reveal(t, sheetX, true);
          await disclose(t);
          await page.waitForTimeout(700);
        },
      },
      'Medications: I took it': {
        label: T.medsDose,
        target: () => xh(T.medsDose),
        sheet: true,
        x: () => sheetX,
        go: async () => {
          await open('Medications');
          await H(names.Medications.heading).waitFor({ timeout: 15_000 });
          const mx = await wheelX('Medications');
          const took = page.getByRole('button', { name: T.medsTookIt, exact: true }).first();
          if ((await took.count()) === 0) {
            const add = page.getByRole('button', { name: T.medsAdd, exact: true }).first();
            await reveal(add, mx);
            await tap(add);
            sheetOpen = true;
            await xh(T.medsAdd).waitFor({ timeout: 15_000 });
            await page.waitForTimeout(500);
            const b = await xh(T.medsAdd).boundingBox({ timeout: 2_000 }).catch(() => null);
            sheetX = b ? Math.max(2, b.x - 8) : 6;
            await fillInSheet(T.medsName, 'Vitamin D');
            const save = page.getByRole('button', { name: T.save, exact: true }).first();
            await reveal(save, sheetX, true);
            await tap(save);
            await xh(T.medsAdd).waitFor({ state: 'hidden', timeout: 15_000 }).catch(() => {});
            sheetOpen = false;
            await page.waitForTimeout(600);
          }
          await reveal(took, mx);
          await tap(took);
          sheetOpen = true;
          await xh(T.medsDose).waitFor({ timeout: 15_000 });
          await page.waitForTimeout(600);
          const b = await xh(T.medsDose).boundingBox({ timeout: 2_000 }).catch(() => null);
          sheetX = b ? Math.max(2, b.x - 8) : 6;
        },
      },
      'Timeline: record details': {
        label: `${T.enteredOn} …`,
        target: () => page.getByText(new RegExp(`^${esc(T.enteredOn)} `)).first(),
        sheet: true,
        x: () => sheetX,
        go: async () => {
          await open('Timeline');
          await H(names.Timeline.heading).waitFor({ timeout: 15_000 });
          let tx = await wheelX('Timeline');
          // The row is one button whose name starts with the test and value.
          const row = page.getByRole('button', { name: /^HbA1c\s+\d/ }).first();
          if (!(await reveal(row, tx))) {
            // No lab result yet in this page: add one (as a person would).
            await open('Labs');
            await H(names.Labs.heading).waitFor({ timeout: 15_000 });
            await addLab('HbA1c', '5,4', '%', '2025-01-10');
            await open('Timeline');
            await H(names.Timeline.heading).waitFor({ timeout: 15_000 });
            tx = await wheelX('Timeline');
            await reveal(row, tx);
          }
          await tap(row);
          sheetOpen = true;
          await xh(T.versions).waitFor({ timeout: 15_000 });
          await page.waitForTimeout(500);
          const b = await xh(T.versions).boundingBox({ timeout: 2_000 }).catch(() => null);
          sheetX = b ? Math.max(2, b.x - 8) : 6;
          const t = page.getByRole('button', { name: T.detailsToggle }).first();
          await reveal(t, sheetX, true);
          if ((await t.getAttribute('aria-expanded').catch(() => null)) !== 'true') await tap(t);
          await page.waitForTimeout(700);
        },
      },
      'Settings: palettes': {
        label: T.palette,
        target: () => xh(T.palette),
        x: () => null,
        col: true,
        go: async () => { await open('Settings'); await H(names.Settings.heading).waitFor({ timeout: 15_000 }); },
      },
      'Settings: app lock': {
        label: T.lock,
        target: () => xh(T.lock),
        x: () => null,
        col: true,
        go: async () => { await open('Settings'); await H(names.Settings.heading).waitFor({ timeout: 15_000 }); },
      },
      'Settings: about': {
        label: T.aboutBuild,
        target: () => xh(T.aboutBuild),
        x: () => null,
        col: true,
        go: async () => {
          await open('Settings');
          await H(names.Settings.heading).waitFor({ timeout: 15_000 });
          const row = page.getByRole('button', { name: new RegExp(`^${esc(T.about)}`) }).or(page.getByText(T.about, { exact: true })).first();
          await reveal(row, await pageX());
          await tap(row);
          pushed = 2;
          await xh(T.about).waitFor({ timeout: 15_000 });
          await page.waitForTimeout(600);
        },
      },
      'Today: restore from file': {
        label: T.restore,
        target: () => page.getByRole('button', { name: T.restore, exact: true }).first(),
        probe: () => H(names.Today.heading),
        x: () => null,
        go: async () => { await open('Today'); await H(names.Today.heading).waitFor({ timeout: 15_000 }); },
      },
    };

    // Q005 (U041) cells.
    // A sentence may be its own text node, or part of a control's name (the
    // Timeline switch reads its title and its help line as one).
    const textLoc = (t) => page.getByText(t, { exact: true }).or(page.getByLabel(t, { exact: true })).or(page.getByText(new RegExp(`^${esc(t)}`))).or(page.getByLabel(new RegExp(esc(t)))).first();
    // First run announces the step and its title as one live-region heading
    // ("Step 1 of 2 What Human OS does"), so its title ends that name.
    const fh = (t) => page.getByRole('heading', { name: new RegExp(`${esc(t)}$`) }).first();
    const headX = async (name) => { const b = await fh(name).boundingBox({ timeout: 2_000 }).catch(() => null); return b ? marginX(b.x) : bodyLeft() + 6; };
    const leaveFirstRun = async () => {
      if (!onFirstRun) return;
      const b = page.getByRole('button', { name: T.firstLeave }).first();
      await reveal(b, await headX(T.firstWelcome).catch(() => 6));
      await tap(b);
      onFirstRun = false;
      await page.waitForTimeout(800);
    };
    const pushTool = async (area, name, title) => {
      await open(area);
      // Back from a pushed page, the tab keeps its offset (Today stays at its
      // tools), so its heading may have no semantics yet: go to the top first.
      await toTop(bodyLeft() + 6);
      await H(names[area].heading).waitFor({ timeout: 15_000 });
      const ax = await wheelX(area);
      await toTop(ax);
      const row = page.getByRole('button', { name: new RegExp(`^${esc(name)}`) }).first();
      await reveal(row, ax);
      await page.waitForTimeout(400);
      log('tool row', JSON.stringify(await row.boundingBox().catch(() => null)), await row.getAttribute('aria-label').catch(() => null));
      await tap(row);
      pushed = 1;
      await xh(title).waitFor({ timeout: 15_000 });
      await page.waitForTimeout(600);
    };
    for (const area of ['Nutrition', 'Activity', 'Conditions', 'Preventive', 'Documents']) {
      EXTRA[`${area}: empty`] = {
        label: T.empty[area],
        target: () => textLoc(T.empty[area]),
        probe: () => H(names[area].heading),
        x: () => null,
        area,
        go: async () => { await open(area); await H(names[area].heading).waitFor({ timeout: 15_000 }); },
      };
    }
    Object.assign(EXTRA, {
      'First run: welcome': {
        label: T.firstWelcome,
        target: () => fh(T.firstWelcome),
        x: () => null,
        firstRun: true,
        title: () => fh(T.firstWelcome),
        go: async () => {
          await open('Settings');
          await H(names.Settings.heading).waitFor({ timeout: 15_000 });
          const again = page.getByRole('button', { name: T.firstAgain, exact: true }).first();
          await reveal(again, await pageX());
          await tap(again);
          onFirstRun = true;
          await fh(T.firstWelcome).waitFor({ timeout: 15_000 });
          await page.waitForTimeout(600);
        },
      },
      'First run: look': {
        label: T.firstLook,
        target: () => fh(T.firstLook),
        x: () => null,
        firstRun: true,
        title: () => fh(T.firstLook),
        go: async () => {
          const next = page.getByRole('button', { name: T.firstNext, exact: true }).first();
          await reveal(next, await headX(T.firstWelcome));
          await tap(next);
          // The list keeps its offset, so step 2's title can start above
          // the window, where Flutter keeps no semantics for it.
          await page.waitForTimeout(500);
          await toTop(await headX(T.firstWelcome));
          await fh(T.firstLook).waitFor({ timeout: 15_000 });
          await page.waitForTimeout(600);
        },
      },
      'Today: weight empty': {
        label: T.noWeight,
        target: () => textLoc(T.noWeight),
        probe: () => H(names.Today.heading),
        x: () => null,
        area: 'Today',
        go: async () => { await open('Today'); await H(names.Today.heading).waitFor({ timeout: 15_000 }); },
      },
      'Summary: empty': {
        label: T.summaryEmpty,
        target: () => textLoc(T.summaryEmpty),
        probe: () => xh(T.summaryTitle),
        title: () => xh(T.summaryTitle),
        x: () => null,
        col: true,
        go: async () => pushTool('Today', T.summaryTitle, T.summaryTitle),
      },
      Derived: {
        label: T.derivedTitle,
        target: () => xh(T.derivedTitle),
        title: () => xh(T.derivedTitle),
        x: () => null,
        col: true,
        go: async () => pushTool('Today', T.derivedTitle, T.derivedTitle),
      },
      'Timeline: show deleted': {
        label: T.showHiddenHelp,
        target: () => textLoc(T.showHiddenHelp),
        probe: () => H(names.Timeline.heading),
        x: () => null,
        area: 'Timeline',
        go: async () => { await open('Timeline'); await H(names.Timeline.heading).waitFor({ timeout: 15_000 }); },
      },
      'Learn: how-to': {
        label: T.howTo,
        target: () => xh(T.howTo),
        title: () => xh(T.howTo),
        // AppBar caps this title near 1.34× (kept, drawn smaller if long);
        // the first task's heading shows whether 2× text reached the page.
        probe: () => xh(T.howToFirst),
        x: () => null,
        col: true,
        go: async () => pushTool('Learn', T.howTo, T.howTo),
      },
    });

    // Q007 (U043) cells: a sheet or page with chips; one chip is selected.
    const U = U_TEXT[g.locale];
    const chipLoc = (name) => page.getByRole('checkbox', { name, exact: true }).first();
    // 2× text is judged on the area's heading, measured at the top before
    // the sheet opens (a chip's height includes its fixed 8 dp margins).
    let areaHeadingHeight = null;
    const atArea = async (area) => {
      await open(area);
      await toTop(bodyLeft() + 6);
      await H(names[area].heading).waitFor({ timeout: 15_000 });
      areaHeadingHeight = (await H(names[area].heading).boundingBox().catch(() => null))?.height ?? null;
    };
    // Wheel in the sheet left of its chips (inside the sheet on the desktop).
    const leftOfChips = async () => {
      const xs = await page.evaluate(() => [...document.querySelectorAll('flt-semantics-host [role="checkbox"]')]
        .map((e) => e.getBoundingClientRect()).filter((r) => r.width > 0).map((r) => r.left)).catch(() => []);
      return xs.length ? Math.max(2, Math.min(...xs) - 8) : 6;
    };
    // What each pickChip of the cell found and did, by chip name (U044):
    // `chip_checked` passes only for a chip the cell itself selected, one
    // that was not checked before and is checked after its tap. A chip
    // already checked is recorded, not tapped, and fails that check.
    const pick = async (name, x) => {
      const chip = chipLoc(name);
      await chip.waitFor({ state: 'attached', timeout: 15_000 });
      await reveal(chip, x, true);
      const before = await chip.getAttribute('aria-checked').catch(() => null);
      if (before !== 'true') await tap(chip);
      await page.waitForTimeout(500);
      const after = await chip.getAttribute('aria-checked').catch(() => null);
      chipPicks.set(name, { before, tapped: before !== 'true', after });
      log('pickChip', name, `aria-checked ${before} → ${after}`);
    };
    const pickChip = pick;
    const chipSheet = (area, addName, chipName) => ({
      label: chipName,
      target: () => chipLoc(chipName),
      sheet: true,
      chip: true,
      x: () => sheetX,
      probeHeight: () => areaHeadingHeight,
      go: async () => {
        await atArea(area);
        const add = page.getByRole('button', { name: addName, exact: true }).first();
        await reveal(add, await wheelX(area));
        await tap(add);
        sheetOpen = true;
        await chipLoc(chipName).waitFor({ state: 'attached', timeout: 15_000 });
        await page.waitForTimeout(600);
        sheetX = await leftOfChips();
        await pickChip(chipName, sheetX);
      },
    });
    Object.assign(EXTRA, {
      'Today: sleep sheet': chipSheet('Today', U.sleepAdd, U.sleepChip),
      'Today: feeling sheet': chipSheet('Today', U.feelOpen, U.feelChip),
      'Nutrition: add sheet': chipSheet('Nutrition', U.foodAdd, U.foodChip),
      'Conditions: add sheet': chipSheet('Conditions', U.condAdd, U.condChip),
      'Preventive: add sheet': chipSheet('Preventive', U.prevAdd, U.prevChip),
      'Documents: add sheet': chipSheet('Documents', U.docAdd, U.docChip),
      'Medications: add sheet': chipSheet('Medications', T.medsAdd, U.medsChip),
      'Trend: weight': {
        label: U.trendChip,
        target: () => chipLoc(U.trendChip),
        chip: true,
        x: () => null,
        col: true,
        probeHeight: () => areaHeadingHeight,
        go: async () => {
          await atArea('Today');
          const b = page.getByRole('button', { name: U.seeOverTime, exact: true }).first();
          await reveal(b, await wheelX('Today'));
          await tap(b);
          pushed = 1;
          await pickChip(U.trendChip, 6);
        },
      },
      'Learn: body guide': {
        label: U.guideParts,
        target: () => xh(U.guideParts),
        x: () => null,
        col: true,
        probeHeight: () => areaHeadingHeight,
        go: async () => {
          await atArea('Learn');
          await pushTool('Learn', U.guide, U.guide);
          const row = page.getByRole('button', { name: new RegExp(`^${esc(U.guideSystem)}`) }).first();
          await reveal(row, await pageX());
          await tap(row);
          pushed = 2;
          await xh(U.guideParts).waitFor({ state: 'attached', timeout: 15_000 });
          await page.waitForTimeout(600);
        },
      },
      'Today: glucose sheet': {
        label: U.glucoseTiming,
        target: () => chipLoc(U.glucoseTiming),
        sheet: true,
        chip: true,
        x: () => sheetX,
        probeHeight: () => areaHeadingHeight,
        go: async () => {
          await atArea('Today');
          const tx = await wheelX('Today');
          // The card shows four measurements until "More measurements".
          const more = page.getByRole('button', { name: U.moreMeasures }).first();
          if (await reveal(more, tx)) {
            await tap(more);
            await page.waitForTimeout(600);
          }
          const tile = page.getByRole('button', { name: U.glucoseTile }).first();
          await reveal(tile, tx);
          await tap(tile);
          sheetOpen = true;
          await chipLoc(U.glucoseTiming).waitFor({ state: 'attached', timeout: 15_000 });
          await page.waitForTimeout(600);
          sheetX = await leftOfChips();
          await pickChip(U.glucoseUnit, sheetX);
          await pickChip(U.glucoseTiming, sheetX);
        },
      },
    });

    // Q008 cells: the Activity add sheet and the Timeline correction. The
    // target is the sheet's last field, so the reveal must stop at the
    // sheet's Save bar (U044) where it has one.
    const textbox = (name) => page.getByRole('textbox', { name }).first();
    const openGlucoseSheet = async () => {
      await atArea('Today');
      const tx = await wheelX('Today');
      const more = page.getByRole('button', { name: U.moreMeasures }).first();
      if (await reveal(more, tx)) {
        await tap(more);
        await page.waitForTimeout(600);
      }
      const tile = page.getByRole('button', { name: U.glucoseTile }).first();
      await reveal(tile, tx);
      await tap(tile);
      sheetOpen = true;
      await chipLoc(U.glucoseTiming).waitFor({ state: 'attached', timeout: 15_000 });
      await page.waitForTimeout(600);
      sheetX = await leftOfChips();
    };
    Object.assign(EXTRA, {
      'Activity: add sheet': {
        label: U.actAdd,
        target: () => textbox(U.actWhen),
        sheet: true,
        x: () => sheetX,
        probeHeight: () => areaHeadingHeight,
        go: async () => {
          await atArea('Activity');
          const add = page.getByRole('button', { name: U.actAdd, exact: true }).first();
          await reveal(add, await wheelX('Activity'));
          await tap(add);
          sheetOpen = true;
          await xh(U.actAdd).waitFor({ timeout: 15_000 });
          await page.waitForTimeout(600);
          const b = await xh(U.actAdd).boundingBox({ timeout: 2_000 }).catch(() => null);
          sheetX = b ? Math.max(2, b.x - 8) : 6;
        },
      },
      'Timeline: correction': {
        label: 'correction: when it was measured',
        target: () => textbox(U.correctWhen),
        sheet: true,
        x: () => sheetX,
        probeHeight: () => areaHeadingHeight,
        go: async () => {
          // A finger-prick glucose saved as a person saves it (once a page).
          await open('Timeline');
          await H(names.Timeline.heading).waitFor({ timeout: 15_000 });
          let tx = await wheelX('Timeline');
          const row = page.getByRole('button', { name: U.glucoseRow }).first();
          if (!(await reveal(row, tx))) {
            await openGlucoseSheet();
            await pickChip(U.glucoseUnit, sheetX);
            await fillInSheet(U.glucoseValue, '6');
            // The measurement sheet's Save scrolls with its fields.
            const save = page.getByRole('button', { name: U.saveMeasurement, exact: true }).first();
            await reveal(save, sheetX, true);
            await tap(save);
            await chipLoc(U.glucoseTiming).waitFor({ state: 'detached', timeout: 15_000 }).catch(() => {});
            sheetOpen = false;
            await page.waitForTimeout(600);
            chipPicks = new Map();
            await open('Timeline');
            await H(names.Timeline.heading).waitFor({ timeout: 15_000 });
            tx = await wheelX('Timeline');
            await reveal(row, tx);
          }
          // 2× text is judged on the Timeline heading.
          await toTop(tx);
          areaHeadingHeight = (await H(names.Timeline.heading).boundingBox().catch(() => null))?.height ?? null;
          await reveal(row, tx);
          await tap(row);
          sheetOpen = true;
          await xh(T.versions).waitFor({ timeout: 15_000 });
          await page.waitForTimeout(500);
          const b = await xh(T.versions).boundingBox({ timeout: 2_000 }).catch(() => null);
          sheetX = b ? Math.max(2, b.x - 8) : 6;
          const c = page.getByRole('button', { name: U.correct, exact: true }).first();
          await reveal(c, sheetX, true);
          await tap(c);
          await page.waitForTimeout(800);
        },
      },
    });

    // Q009 cells. A date pattern carries a word joiner (U+2060) after each
    // hyphen (U045): the text is matched with or without it.
    const joinerRe = (t) => new RegExp(esc(t).replace(/-/g, '-⁠?'));
    const dumpNodes = async (re) => {
      if (!process.env.MATRIX_VERBOSE) return;
      const d = await page.evaluate((src) => {
        const r = new RegExp(src);
        return [...document.querySelectorAll('flt-semantics-host *')].filter((e) => r.test(e.getAttribute('aria-label') ?? '') || [...e.childNodes].some((n) => n.nodeType === 3 && r.test(n.textContent)))
          .map((e) => { const b = e.getBoundingClientRect(); return `${e.tagName} role=${e.getAttribute('role')} label=${JSON.stringify((e.getAttribute('aria-label') ?? '').slice(0, 120))} text=${JSON.stringify([...e.childNodes].filter((n) => n.nodeType === 3).map((n) => n.textContent).join('').slice(0, 120))} ${Math.round(b.left)},${Math.round(b.top)} ${Math.round(b.width)}x${Math.round(b.height)}`; });
      }, re.source).catch((e) => [e.message]);
      for (const l of d) log('node', l);
    };
    Object.assign(EXTRA, {
      'Labs: date helper': {
        label: `${T.labDate.source.slice(1)}: ${U.dateHelper}`,
        target: () => page.getByText(joinerRe(U.dateHelper)).or(page.getByLabel(joinerRe(U.dateHelper))).first(),
        sheet: true,
        x: () => sheetX,
        dateHelper: true,
        go: async () => {
          if (!sheetOpen) await EXTRA['Labs: add sheet'].go();
          await reveal(page.getByRole('textbox', { name: T.labDate }).first(), sheetX, true);
          await page.waitForTimeout(400);
          await dumpNodes(/YYYY/);
        },
      },
      'Timeline: correction error': {
        label: U.timeError,
        target: () => page.getByText(joinerRe(U.timeError)).or(page.getByLabel(joinerRe(U.timeError))).first(),
        sheet: true,
        x: () => sheetX,
        probeHeight: () => areaHeadingHeight,
        go: async () => {
          await EXTRA['Timeline: correction'].go();
          await fillInSheet(U.correctWhen, U.badTime, true);
          const save = page.getByRole('button', { name: U.saveCorrection, exact: true }).first();
          await reveal(save, sheetX, true);
          await tap(save);
          await page.waitForTimeout(900);
          await dumpNodes(/24|SS:DD|HH:MM/);
        },
      },
    });

    // U046 cells.
    const V = V_TEXT[g.locale];
    // The intro's box, for the reading column (U036: at most 840 dp,
    // centred; the page padding is 16).
    let introBox = null;
    let paletteChosen = null;
    const readIntro = async (loc) => {
      await toTop(await pageX());
      introBox = await loc.boundingBox({ timeout: 3_000 }).catch(() => null);
    };
    Object.assign(EXTRA, {
      'Derived: technical details': {
        label: V.modelId,
        disclosure: true,
        // The ID is its own node, read without its word joiners.
        target: () => page.getByLabel(V.modelId, { exact: true }).or(page.getByText(new RegExp(`^${joinerRe(V.modelId).source}$`))).first(),
        x: () => null,
        col: true,
        go: async () => {
          await pushTool('Today', T.derivedTitle, T.derivedTitle);
          const b = page.getByRole('button', { name: new RegExp(`^${esc(V.details)}`) }).first();
          await reveal(b, await pageX());
          await disclose(b);
          await page.waitForTimeout(700);
        },
      },
      'Learn: body guide parts': {
        label: V.heartParts[0],
        target: () => page.getByText(V.heartParts[0], { exact: true }).or(page.getByLabel(V.heartParts[0], { exact: true })).first(),
        x: () => null,
        col: true,
        go: async () => EXTRA['Learn: body guide'].go(),
      },
      Genetics: {
        label: V.genetics,
        target: () => xh(V.genetics),
        title: () => xh(V.genetics),
        // The top bar caps its title near 1.34× (Material), so 2× text
        // is measured on the intro, the page's first text.
        probe: () => textLoc(V.geneticsIntro),
        perLine: true,
        x: () => null,
        col: true,
        go: async () => {
          await pushTool('Today', V.genetics, V.genetics);
          await readIntro(textLoc(V.geneticsIntro));
        },
      },
      'Plant chemicals': {
        label: V.phyto,
        target: () => xh(V.phyto),
        title: () => xh(V.phyto),
        // The top bar caps its title near 1.34× (Material), so 2× text
        // is measured on the intro, the page's first text.
        probe: () => page.getByText(V.phytoIntro).or(page.getByLabel(V.phytoIntro)).first(),
        perLine: true,
        x: () => null,
        col: true,
        go: async () => {
          await pushTool('Today', V.phyto, V.phyto);
          await readIntro(page.getByText(V.phytoIntro).or(page.getByLabel(V.phytoIntro)).first());
        },
      },
      'About: version': {
        label: `${V.versionKey}: ${V.notGiven}`,
        target: () => page.getByText(V.notGiven, { exact: true }).or(page.getByLabel(V.notGiven, { exact: true })).first(),
        x: () => null,
        col: true,
        go: async () => EXTRA['Settings: about'].go(),
      },
      'Settings: theme under palette': {
        label: SETTINGS_FIRST_HEADING[g.locale],
        target: () => page.getByText(V.themeNote).or(page.getByLabel(V.themeNote)).first(),
        // The note is a paragraph: 2× text is measured per line.
        perLine: true,
        x: () => null,
        col: true,
        setsPalette: true,
        go: async () => {
          await open('Settings');
          await H(names.Settings.heading).waitFor({ timeout: 15_000 });
          const swatch = page.getByRole('button', { name: 'Matrix', exact: true }).first();
          await reveal(swatch, await pageX());
          await tap(swatch);
          await page.waitForTimeout(800);
          const ac = await swatch.getAttribute('aria-checked').catch(() => null);
          const as = await swatch.getAttribute('aria-selected').catch(() => null);
          // The swatch exposes no checked or selected state on the web;
          // the note under the swatches appears only once a palette other
          // than Standard is chosen (as palette_applied reads it).
          const note = page.getByText(V.paletteNote).or(page.getByLabel(V.paletteNote)).first();
          await note.waitFor({ state: 'attached', timeout: 5_000 }).catch(() => {});
          paletteChosen = ac === 'true' || as === 'true' || (await note.count()) > 0 ? 'true' : `no palette note; aria-checked ${ac}, aria-selected ${as}`;
          await toTop(await pageX());
        },
      },
    });

    // Q010 cells.
    const Q = Q_TEXT[g.locale];
    // (a) The note under "Light or dark" for each palette other than
    // Standard, chosen in Settings as a person chooses it.
    for (const p of Q010_PALETTES) {
      const name = PALETTE_NAME[g.locale][p];
      EXTRA[`Settings: note under ${p}`] = {
        label: `${SETTINGS_FIRST_HEADING[g.locale]}: ${name}`,
        target: () => page.getByText(themeNoteRe(g.locale, name)).or(page.getByLabel(themeNoteRe(g.locale, name))).first(),
        themeNote: themeNoteRe(g.locale, name),
        palette: name,
        perLine: true,
        x: () => null,
        col: true,
        setsPalette: true,
        go: async () => {
          await open('Settings');
          await H(names.Settings.heading).waitFor({ timeout: 15_000 });
          const swatch = page.getByRole('button', { name, exact: true }).first();
          await reveal(swatch, await pageX());
          await tap(swatch);
          await page.waitForTimeout(800);
          // The swatch exposes no checked state on the web; the palette's
          // own note under the swatches appears once it is chosen.
          const note = page.getByText(paletteNoteRe(g.locale, name)).or(page.getByLabel(paletteNoteRe(g.locale, name))).first();
          await note.waitFor({ state: 'attached', timeout: 5_000 }).catch(() => {});
          paletteChosen = (await note.count()) > 0 ? 'true' : `no "${name}" palette note after the tap`;
          await toTop(await pageX());
        },
      };
    }
    // (c) A synthetic file given to the page's file chooser, as a person
    // picks a file (the browser's own chooser; no test hook in the app).
    // Where the line naming the file was 1.5 s after the file was given
    // (the person's view right after choosing it), before any scrolling.
    let loadedView = null;
    const loadSynthetic = async (cellName, button, name, mimeType, body, loaded) => {
      const b = page.getByRole('button', { name: button, exact: true }).first();
      await reveal(b, await pageX());
      const [chooser] = await Promise.all([page.waitForEvent('filechooser', { timeout: 15_000 }), tap(b)]);
      await chooser.setFiles({ name, mimeType, buffer: Buffer.from(body, 'utf8') });
      await page.waitForTimeout(1_500);
      const lb = await loaded.boundingBox({ timeout: 1_000 }).catch(() => null);
      // The web semantics box of a text runs below its drawn glyphs (Q010:
      // a line drawn whole, its glyphs ending at about 632, had a box ending
      // a fraction past 642 in a 640 window): 4 px past the bottom still
      // count.
      loadedView = { box: lb, inView: !!lb && lb.y >= 56 && lb.y + lb.height <= vp.height + 4 };
      if (!loadedView.inView && mode === 'release') {
        loadedView.shot = `${g.variant}_${g.vp}_${g.locale}_${cellName.replace(/[^A-Za-z]+/g, '-')}_after-load.png`;
        await page.screenshot({ path: join(out, loadedView.shot) }).catch(() => {});
      }
      // The page may keep its scroll offset: the line is looked for from
      // the top.
      await toTop(await pageX());
    };
    // A synthetic value saved through a measurement tile's sheet on Today.
    const saveMeasurement = async (tile, field, value) => {
      await atArea('Today');
      const tx = await wheelX('Today');
      const t = page.getByRole('button', { name: tile }).first();
      // The expander says "More measurements (n)" when closed and "Fewer
      // measurements" when open (it stays open after the first value).
      const more = page.getByRole('button', { name: U.moreMeasures }).or(page.getByRole('button', { name: Q.fewerMeasures })).first();
      if (await reveal(more, tx)) {
        const n = (await more.getAttribute('aria-label').catch(() => null)) || (await more.textContent().catch(() => '')) || '';
        if (U.moreMeasures.test(n.trim())) { await tap(more); await page.waitForTimeout(600); }
      }
      await reveal(t, tx);
      await tap(t);
      sheetOpen = true;
      const box = page.getByRole('textbox', { name: field }).first();
      await box.waitFor({ state: 'attached', timeout: 15_000 });
      await page.waitForTimeout(500);
      const bb = await box.boundingBox().catch(() => null);
      sheetX = bb ? Math.max(2, Math.round(bb.x) - 8) : 6;
      // At 2× text the field's semantics box also holds its help line
      // below (the box is the field and its helper): tap the field itself,
      // near the box's top, not the box's centre.
      await reveal(box, sheetX, true);
      const fb = await box.boundingBox().catch(() => null);
      if (fb) await page.mouse.click(fb.x + fb.width / 2, fb.y + Math.min(28, fb.height / 2));
      await page.waitForTimeout(350);
      await page.keyboard.type(value, { delay: 40 });
      await page.waitForTimeout(150);
      const save = page.getByRole('button', { name: U.saveMeasurement, exact: true }).first();
      await reveal(save, sheetX, true);
      await tap(save);
      await box.waitFor({ state: 'detached', timeout: 15_000 }).catch(() => {});
      sheetOpen = false;
      await page.waitForTimeout(600);
    };
    let bodyEntered = false;
    const C = C_TEXT[g.locale];
    // Q012: the page holds the first file with ClinVar shown.
    let q012Ready = false;
    Object.assign(EXTRA, {
      'Genetics: synthetic file': {
        label: Q.geneticsLoaded,
        target: () => textLoc(Q.geneticsLoaded),
        // 2× text is measured per line on the line naming the file.
        perLine: true,
        x: () => null,
        col: true,
        synthetic: true,
        go: async () => {
          await pushTool('Today', V.genetics, V.genetics);
          await loadSynthetic('Genetics: synthetic file', Q.geneticsChoose, SYNTHETIC_GENOME_NAME, 'text/plain', SYNTHETIC_GENOME, textLoc(Q.geneticsLoaded));
          await textLoc(Q.geneticsLoaded).waitFor({ state: 'attached', timeout: 15_000 }).catch(() => {});
        },
      },
      'Plant chemicals: synthetic file': {
        label: Q.phytoLoaded,
        target: () => textLoc(Q.phytoLoaded),
        perLine: true,
        x: () => null,
        col: true,
        synthetic: true,
        go: async () => {
          await pushTool('Today', V.phyto, V.phyto);
          await loadSynthetic('Plant chemicals: synthetic file', Q.phytoLoad, SYNTHETIC_PHYTO_NAME, 'text/csv', SYNTHETIC_PHYTO, textLoc(Q.phytoLoaded));
          await textLoc(Q.phytoLoaded).waitFor({ state: 'attached', timeout: 15_000 }).catch(() => {});
        },
      },
      // Q012: the first file and the ClinVar summary, then the second file,
      // on the same page. The second cell does the first cell's steps
      // itself when they did not run (or did not end with ClinVar shown).
      'Genetics: ClinVar loaded': {
        label: C.counts(SYNTHETIC_CLINVAR_LINES, SYNTHETIC_CLINVAR_FIRST.length),
        target: () => textLoc(C.counts(SYNTHETIC_CLINVAR_LINES, SYNTHETIC_CLINVAR_FIRST.length)),
        perLine: true,
        x: () => null,
        col: true,
        go: async () => {
          q012Ready = false;
          await pushTool('Today', V.genetics, V.genetics);
          await loadSynthetic('Genetics: ClinVar loaded', Q.geneticsChoose, SYNTHETIC_GENOME_NAME, 'text/plain', SYNTHETIC_GENOME, textLoc(Q.geneticsLoaded));
          await textLoc(Q.geneticsLoaded).waitFor({ state: 'attached', timeout: 15_000 }).catch(() => {});
          const b = page.getByRole('button', { name: C.clinvarLoad, exact: true }).first();
          await reveal(b, await pageX());
          const [chooser] = await Promise.all([page.waitForEvent('filechooser', { timeout: 15_000 }), tap(b)]);
          await chooser.setFiles({ name: SYNTHETIC_CLINVAR_NAME, mimeType: 'text/plain', buffer: Buffer.from(SYNTHETIC_CLINVAR, 'utf8') });
          const counts = textLoc(C.counts(SYNTHETIC_CLINVAR_LINES, SYNTHETIC_CLINVAR_FIRST.length));
          await counts.waitFor({ state: 'attached', timeout: 15_000 }).catch(() => {});
          q012Ready = (await counts.count()) > 0;
          await toTop(await pageX());
        },
      },
      'Genetics: second file after ClinVar': {
        label: C.cleared,
        target: () => textLoc(C.cleared),
        // 2× text is measured per line on the note itself.
        perLine: true,
        x: () => null,
        col: true,
        go: async () => {
          if (!q012Ready) await EXTRA['Genetics: ClinVar loaded'].go();
          await toTop(await pageX());
          await loadSynthetic('Genetics: second file after ClinVar', Q.geneticsChoose, SYNTHETIC_GENOME2_NAME, 'text/plain', SYNTHETIC_GENOME2, textLoc(C.loaded2));
          await textLoc(C.loaded2).waitFor({ state: 'attached', timeout: 15_000 }).catch(() => {});
          q012Ready = false;
        },
      },
      'Derived: with numbers': {
        label: Q.derivedSpoken[0],
        target: () => page.getByLabel(Q.derivedSpoken[0], { exact: true }).or(page.getByText(Q.derivedSpoken[0], { exact: true })).first(),
        perLine: true,
        x: () => null,
        col: true,
        disclosure: true,
        go: async () => {
          if (!bodyEntered) {
            // Weight on its own card; height and waist through their tiles.
            await atArea('Today');
            const tx = await wheelX('Today');
            const w = page.getByRole('textbox', { name: Q.weightField }).first();
            await reveal(w, tx);
            await tap(w);
            await page.waitForTimeout(300);
            await page.keyboard.type(SYNTHETIC_BODY.weight, { delay: 40 });
            const ws = page.getByRole('button', { name: Q.weightSave, exact: true }).first();
            await reveal(ws, tx);
            await tap(ws);
            await page.waitForTimeout(800);
            await saveMeasurement(Q.heightTile, Q.heightField, SYNTHETIC_BODY.height);
            await saveMeasurement(Q.waistTile, Q.waistField, SYNTHETIC_BODY.waist);
            bodyEntered = true;
          }
          await pushTool('Today', T.derivedTitle, T.derivedTitle);
          const b = page.getByRole('button', { name: new RegExp(`^${esc(V.details)}`) }).first();
          await reveal(b, await pageX());
          await disclose(b);
          await toTop(await pageX());
        },
      },
    });

    // Q011 cells: the import page, one step after another on one page.
    const I = I_TEXT[g.locale];
    // Word joiners and zero-width spaces removed, a no-break space read
    // as a space (the app keeps dates, codes and units whole with them).
    const noJoin = (t) => (t ?? '').replace(/[\u2060\u200B]/g, '').replace(/\u00A0/g, ' ').replace(/\u2011/g, '-');
    // A node by its accessible name or text (a merged row is one node).
    const nameLoc = (re) => page.getByLabel(re).or(page.getByText(re)).first();
    // A paragraph by its first words (anchored, so a parent node whose
    // text holds it is not matched).
    const startLoc = (t) => page.getByText(new RegExp(`^${esc(t)}`)).or(page.getByLabel(new RegExp(`^${esc(t)}`))).first();
    const nameIn = (loc) => loc.evaluate((e) => (e.getAttribute('aria-label') || e.textContent || '').trim()).catch(() => null);
    // The development web log (storage_web.dart: localStorage
    // "hhos.vault.v1"): read as is, to see what a step wrote.
    const store = () => page.evaluate(() => localStorage.getItem('hhos.vault.v1') ?? '').catch(() => null);
    // 2× text on the guide is measured per line on its short "columns"
    // paragraph (the intro is taller than the window at 2×), brought into
    // view first; then back to the top.
    const measureColumns = async () => {
      const loc = startLoc(I.guide[3][0]);
      await reveal(loc, await pageX());
      imp.columnsLines = await perLine(page, loc, vp);
      await toTop(await pageX());
    };
    const imp = { stage: 'none', storeBeforeChoose: null, storeAfterCancel: null, storeBeforeSave: null, storeAfterSave: null, noticeView: null, chooseCount: 0 };
    const onImportPage = async () => (await xh(I.title).count()) > 0;
    const openImport = async () => {
      if (imp.stage !== 'none' && imp.stage !== 'timeline' && (await onImportPage())) return;
      await pushTool('Today', I.title, I.title);
      imp.stage = 'guide';
    };
    // Gives the synthetic file to the page's chooser, as a person picks it.
    const choose = async () => {
      await openImport();
      if (imp.stage === 'preview') return;
      await toTop(await pageX());
      const b = page.getByRole('button', { name: I.choose, exact: true }).first();
      await reveal(b, await pageX());
      imp.storeBeforeChoose = await store();
      const [chooser] = await Promise.all([page.waitForEvent('filechooser', { timeout: 15_000 }), tap(b)]);
      await chooser.setFiles({ name: SYNTHETIC_IMPORT_NAME, mimeType: 'text/csv', buffer: Buffer.from(SYNTHETIC_IMPORT, 'utf8') });
      imp.chooseCount++;
      await textLoc(I.counts).waitFor({ state: 'attached', timeout: 15_000 }).catch(() => {});
      await page.waitForTimeout(800);
      imp.stage = 'preview';
    };
    Object.assign(EXTRA, {
      'Import: guide': {
        label: I.lastKind,
        // The last kind's line (its name, then its code and units).
        target: () => nameLoc(new RegExp(`^${esc(I.guide[I.guide.length - 1][0])}\\s+${esc(I.lastKind)}`)),
        title: () => xh(I.title),
        // The title bar caps its text near 1.34×: 2× text is measured per
        // line on the "columns" paragraph.
        probeLines: () => imp.columnsLines,
        perLine: true,
        x: () => null,
        col: true,
        go: async () => { await openImport(); await toTop(await pageX()); await measureColumns(); },
      },
      'Import: preview': {
        label: I.counts,
        target: () => textLoc(I.counts),
        perLine: true,
        x: () => null,
        col: true,
        go: async () => { await choose(); await toTop(await pageX()); },
      },
      'Import: cancel': {
        label: I.nothingSaved,
        target: () => textLoc(I.nothingSaved),
        // The notice's node holds its 16 dp padding, which does not scale
        // with the text: 2× text is measured per line on the guide's
        // "columns" paragraph, on the page Cancel goes back to.
        probeLines: () => imp.columnsLines,
        perLine: true,
        x: () => null,
        col: true,
        go: async () => {
          // Q011 review: measured afresh in this cell; a step that fails
          // before the measure leaves no number (NOT_TESTED), never the
          // guide cell's.
          imp.columnsLines = null;
          await choose();
          await toTop(await pageX());
          const c = page.getByRole('button', { name: I.cancel, exact: true }).first();
          await reveal(c, await pageX());
          await tap(c);
          await textLoc(I.nothingSaved).waitFor({ state: 'attached', timeout: 10_000 }).catch(() => {});
          await page.waitForTimeout(800);
          const nb = await textLoc(I.nothingSaved).boundingBox({ timeout: 1_000 }).catch(() => null);
          imp.noticeView = { box: nb, inView: !!nb && nb.y >= 56 && nb.y + nb.height <= vp.height };
          imp.chooseBack = (await page.getByRole('button', { name: I.choose, exact: true }).count()) > 0;
          imp.storeAfterCancel = await store();
          imp.stage = 'cancelled';
          await measureColumns();
        },
      },
      'Import: summary': {
        label: I.summary,
        target: () => textLoc(I.summary),
        perLine: true,
        x: () => null,
        col: true,
        go: async () => {
          await choose();
          await toTop(await pageX());
          const add = page.getByRole('button', { name: I.confirm, exact: true }).first();
          await reveal(add, await pageX());
          imp.storeBeforeSave = await store();
          await tap(add);
          await textLoc(I.summary).waitFor({ state: 'attached', timeout: 15_000 }).catch(() => {});
          await page.waitForTimeout(800);
          imp.storeAfterSave = await store();
          imp.stage = 'done';
        },
      },
      'Timeline: imported record': {
        label: I.fromFile,
        // U047: the file name is shown joined (word joiner after each
        // hyphen, no-break spaces), so the line is found join-tolerant.
        target: () => page.getByText(joinTolerant(I.fromFile)).or(page.getByLabel(joinTolerant(I.fromFile))).first(),
        perLine: true,
        sheet: true,
        x: () => sheetX,
        go: async () => {
          if (imp.stage === 'done' && (await onImportPage())) {
            const o = page.getByRole('button', { name: I.openTimeline, exact: true }).first();
            await reveal(o, await pageX());
            await tap(o);
            pushed = 0;
            await page.waitForTimeout(1_000);
          } else {
            await open('Timeline');
          }
          imp.stage = 'timeline';
          await H(names.Timeline.heading).waitFor({ timeout: 15_000 });
          const tx = await wheelX('Timeline');
          await toTop(tx);
          const row = page.getByRole('button', { name: I.weightRow }).first();
          await reveal(row, tx);
          await tap(row);
          sheetOpen = true;
          await xh(T.versions).waitFor({ timeout: 15_000 });
          await page.waitForTimeout(500);
          const b = await xh(T.versions).boundingBox({ timeout: 2_000 }).catch(() => null);
          sheetX = b ? Math.max(2, b.x - 8) : 6;
          const t = page.getByRole('button', { name: I.weightDetails }).first();
          await reveal(t, sheetX, true);
          await disclose(t);
          await page.waitForTimeout(700);
        },
        disclosure: true,
      },
    });

    // Q013 cells: the times file on the import page, then Genetics with
    // ClinVar summaries cut short, on one page per group.
    const T13 = T13_TEXT[g.locale];
    const G13 = G13_TEXT[g.locale];
    const q13 = { importReady: false, gen: 'none', picked: {} };
    const rowLoc = (n) => nameLoc(new RegExp(`^${esc(I.line)} ${n}(?!\\d)`));
    // The bottom of the page's top bar (its title wraps onto three lines at
    // 2× text on 320 dp, about 185 px): under it a row is hidden.
    const barBottom = async () => {
      const t = await xh(I.title).boundingBox({ timeout: 1_000 }).catch(() => null);
      return Math.max(56, t ? Math.round(t.y + t.height) : 56);
    };
    // Brings a row into view and then, by wheel steps, its top a little
    // below the top bar (as a person scrolls to read it). The web semantics
    // box of a row is clipped to the list's viewport, so a box starting
    // within 12 px of the bar may be a row cut off above: the page is
    // scrolled up until it is not. Returns its box, the bar's bottom and
    // whether the row is wholly in view (top and bottom not at an edge).
    const showRow = async (loc, x) => {
      await reveal(loc, x);
      const top = await barBottom();
      let b = null;
      for (let i = 0; i < 12; i++) {
        b = await loc.boundingBox({ timeout: 1_000 }).catch(() => null);
        if (!b) break;
        let dy = 0;
        if (b.y <= top + 12) dy = -150;
        else if (b.y + b.height >= vp.height - 3 && b.y > top + 24) dy = b.y - top - 16;
        if (!dy) break;
        await page.mouse.move(x, vp.height - 40);
        await page.mouse.wheel(0, dy);
        await page.waitForTimeout(300);
      }
      const whole = !!b && b.y > top + 12 && b.y + b.height < vp.height - 3;
      // Taller than the space below the bar: its top is in view and it runs
      // to the window's bottom.
      const taller = !!b && !whole && b.y > top + 12 && b.y <= top + 24 && b.y + b.height >= vp.height - 3;
      return { box: b, top, whole, taller };
    };
    const chooseTimes = async () => {
      if (q13.importReady && (await textLoc(T13.counts).count()) > 0) return;
      await pushTool('Today', I.title, I.title);
      await toTop(await pageX());
      const b = page.getByRole('button', { name: I.choose, exact: true }).first();
      await reveal(b, await pageX());
      const [chooser] = await Promise.all([page.waitForEvent('filechooser', { timeout: 15_000 }), tap(b)]);
      await chooser.setFiles({ name: SYNTHETIC_TIMES_NAME, mimeType: 'text/csv', buffer: Buffer.from(SYNTHETIC_TIMES, 'utf8') });
      await textLoc(T13.counts).waitFor({ state: 'attached', timeout: 15_000 }).catch(() => {});
      await page.waitForTimeout(800);
      q13.importReady = (await textLoc(T13.counts).count()) > 0;
      await toTop(await pageX());
    };
    // Gives a ClinVar summary to the page's chooser and waits for [until].
    const pickClinVar = async (name, mimeType, buffer, until) => {
      await toTop(await pageX());
      const b = page.getByRole('button', { name: C.clinvarLoad, exact: true }).first();
      await reveal(b, await pageX());
      const [chooser] = await Promise.all([page.waitForEvent('filechooser', { timeout: 15_000 }), tap(b)]);
      await chooser.setFiles({ name, mimeType, buffer });
      await until.waitFor({ state: 'attached', timeout: 15_000 }).catch(() => {});
      await page.waitForTimeout(1_000);
      q13.picked[name] = (await until.count()) > 0;
      await toTop(await pageX());
    };
    const completeCounts = C.counts(SYNTHETIC_CLINVAR_LINES, SYNTHETIC_CLINVAR_FIRST.length);
    // The first DNA file, then (unless [cutFirst]) the complete summary.
    const genWithClinVar = async () => {
      if (q13.gen === 'loaded') return;
      if (q13.gen !== 'dna') {
        await pushTool('Today', V.genetics, V.genetics);
        await loadSynthetic('Genetics: cut ClinVar', Q.geneticsChoose, SYNTHETIC_GENOME_NAME, 'text/plain', SYNTHETIC_GENOME, textLoc(Q.geneticsLoaded));
        await textLoc(Q.geneticsLoaded).waitFor({ state: 'attached', timeout: 15_000 }).catch(() => {});
      }
      await pickClinVar(SYNTHETIC_CLINVAR_NAME, 'text/plain', Buffer.from(SYNTHETIC_CLINVAR, 'utf8'), textLoc(completeCounts));
      q13.gen = q13.picked[SYNTHETIC_CLINVAR_NAME] ? 'loaded' : 'dna';
    };
    Object.assign(EXTRA, {
      'Import: times and zones': {
        label: T13.differs,
        // The row whose zone differs from the browser's (its note last).
        target: () => rowLoc(TIMES_DIFFERS_LINE),
        // 2× text is measured per line on the preview counts.
        probe: () => textLoc(T13.counts),
        perLine: true,
        x: () => null,
        col: true,
        go: async () => { await chooseTimes(); },
      },
      'Import: garbled line': {
        label: `${I.line} ${TIMES_GARBLED_LINE}`,
        target: () => rowLoc(TIMES_GARBLED_LINE),
        probe: () => textLoc(T13.counts),
        perLine: true,
        x: () => null,
        col: true,
        go: async () => { await chooseTimes(); },
      },
      'Genetics: cut ClinVar, none before': {
        label: G13.incomplete,
        target: () => textLoc(G13.incomplete),
        perLine: true,
        x: () => null,
        col: true,
        go: async () => {
          await pushTool('Today', V.genetics, V.genetics);
          await loadSynthetic('Genetics: cut ClinVar, none before', Q.geneticsChoose, SYNTHETIC_GENOME_NAME, 'text/plain', SYNTHETIC_GENOME, textLoc(Q.geneticsLoaded));
          await textLoc(Q.geneticsLoaded).waitFor({ state: 'attached', timeout: 15_000 }).catch(() => {});
          q13.gen = 'dna';
          await pickClinVar(SYNTHETIC_CLINVAR_CUT_TXT_NAME, 'text/plain', Buffer.from(SYNTHETIC_CLINVAR_CUT_TXT, 'utf8'), textLoc(G13.incomplete));
        },
      },
      // The web build refuses every .gz before reading it (GZ_HERE, U049:
      // "the web build refuses .gz as before"): its reason is the one shown.
      'Genetics: cut .gz after ClinVar': {
        label: G13.gzHere,
        target: () => textLoc(G13.gzHere),
        perLine: true,
        x: () => null,
        col: true,
        go: async () => {
          await genWithClinVar();
          await pickClinVar(SYNTHETIC_CLINVAR_CUT_GZ_NAME, 'application/gzip', Buffer.from(SYNTHETIC_CLINVAR_CUT_GZ), textLoc(G13.gzHere));
        },
      },
      'Genetics: cut .txt after ClinVar': {
        label: G13.incomplete,
        target: () => textLoc(G13.incomplete),
        perLine: true,
        x: () => null,
        col: true,
        go: async () => {
          await genWithClinVar();
          await pickClinVar(SYNTHETIC_CLINVAR_CUT_TXT_NAME, 'text/plain', Buffer.from(SYNTHETIC_CLINVAR_CUT_TXT, 'utf8'), textLoc(G13.incomplete));
        },
      },
    });

    // Q016 cells: a save the browser's store refuses. The filler keys are
    // SYNTHETIC ("q016-fill-<n>", runs of "x") and only ever beside the
    // app's own key; they are removed right after the page answered.
    const S16 = Q016_TEXT[g.locale];
    const fillStore = () => page.evaluate(() => {
      let n = 0;
      for (let size = 1 << 20; size >= 1;) {
        try { localStorage.setItem(`q016-fill-${n}`, 'x'.repeat(size)); n++; } catch { size = Math.floor(size / 2); }
      }
      // Full: 64 more characters (less than any record line) are refused.
      let full = false;
      try { localStorage.setItem('q016-fill-probe', 'x'.repeat(64)); localStorage.removeItem('q016-fill-probe'); } catch { full = true; }
      return { keys: n, full };
    }).catch((e) => ({ keys: 0, full: false, error: e.message.split('\n')[0] }));
    // Q017: the browser's next read of the app's key ('hhos.vault.v1')
    // throws once, a SYNTHETIC DOMException from Storage.getItem, as a
    // storage read that errors; every other read, and every read after
    // that one, goes to the real store. The app is not changed: this is
    // the page's own Storage object, as a browser whose storage failed
    // would answer. readFaultDone says whether it fired, and takes the
    // patch away.
    const failNextRead = () => page.evaluate(() => {
      const real = Storage.prototype.getItem;
      window.q017ReadFault = { armed: true, fired: 0, real };
      Storage.prototype.getItem = function getItem(k) {
        const f = window.q017ReadFault;
        if (f?.armed && k === 'hhos.vault.v1') {
          f.armed = false;
          f.fired++;
          Storage.prototype.getItem = f.real;
          throw new DOMException('SYNTHETIC read failure (Q017 screen matrix)', 'UnknownError');
        }
        return real.call(this, k);
      };
      return { armed: true };
    }).catch((e) => ({ armed: false, error: e.message.split('\n')[0] }));
    const readFaultDone = () => page.evaluate(() => {
      const f = window.q017ReadFault;
      if (!f) return { fired: 0 };
      if (Storage.prototype.getItem !== f.real) Storage.prototype.getItem = f.real;
      const out = { fired: f.fired, leftArmed: f.armed };
      window.q017ReadFault = null;
      return out;
    }).catch(() => ({ fired: null }));
    const freeStore = () => page.evaluate(() => {
      let n = 0;
      for (const k of Object.keys(localStorage)) if (k.startsWith('q016-fill-')) { localStorage.removeItem(k); n++; }
      return n;
    }).catch(() => null);
    // The top of a sheet's pinned Save bar (as in reveal), else null.
    const sheetBarTop = () => page.evaluate(([vh, words, saveWord]) => {
      const re = new RegExp(words);
      const nm = (e) => (e.getAttribute('aria-label') ?? e.textContent ?? '').trim();
      const bs = [...document.querySelectorAll('flt-semantics-host [role="button"]')]
        .filter((e) => re.test(nm(e)))
        .map((e) => ({ n: nm(e), r: e.getBoundingClientRect() }))
        .filter(({ r }) => r.width > 0 && r.top > vh / 2 && r.bottom >= vh - 80);
      if (!bs.some(({ n }) => new RegExp(saveWord).test(n))) return null;
      return Math.min(...bs.map(({ r }) => r.top)) - 9;
    }, [vp.height, SHEET_BAR[g.locale], SHEET_SAVE[g.locale]]).catch(() => null);
    // What each Q016 cell saw, by cell id.
    const q16 = {};
    // The semantics node that holds a line, not the text span inside it:
    // Flutter's web engine draws a leaf's label as a span scaled by CSS to
    // roughly fit the node (label_and_value.dart, SizedSpanRepresentation;
    // it measures the unwrapped text, rounded), so the span's box can run
    // several px past the node. The dev runs showed it: a refused-save line
    // whose glyphs ended 3 px above the sheet's divider (screenshot pixels)
    // had a span box 4 px (1×) to 7 px (2×) below it, and the import
    // notice at 2× a span 436 px tall before the reveal and 45 px after.
    // The node's box is the laid-out rect of the line.
    const nodeOf = (loc) => loc.locator('xpath=ancestor-or-self::flt-semantics[1]');
    // Within the semantics tree (Q017): Flutter's web engine also copies
    // a live region's words into its announcement host (aria-live, no
    // box, outside any semantics node), which a page-wide search can find
    // first; the line was then "not found" or "not brought into view".
    const sem = () => page.locator('flt-semantics-host');
    const failureLoc = () => nodeOf(sem().getByText(S16.anyFailure).or(sem().getByLabel(S16.anyFailure)).first());
    const sheetSave = () => page.getByRole('button', { name: T.save, exact: true }).first();
    // Fills the store, presses [save] as a person does, and reads the line
    // [msg] the page then shows: where it is 1 s later, before the tool
    // scrolls (in view: below the top of the window or the top bar, above
    // the sheet's Save bar, or the bottom bar on a screen), its whole
    // text, and the log before and after. [still] tells whether the page
    // still offers to save (nothing was shown as saved).
    // Q017: [fault] 'full' fills the store as above; 'read' makes the
    // browser's next read of the app's key throw once (failNextRead); 'none'
    // presses save on a store with room (an error about what was typed).
    // [x0]: where to wheel on a page (default pageX).
    const refusedSave = async (id, save, msg, { inSheet = true, top: top0, still, snackBar = false, fault = 'full', x0 = null, field = null, inDialog = false } = {}) => {
      let top = top0 ?? (inSheet ? 0 : 56);
      const r = { storeBefore: await store(), fault };
      // A dialog's button (Q017) is already in the window (the cell scrolled
      // the dialog to it); the page's bottom bar lies under the dialog, so
      // it is not the button's limit.
      if (!inDialog) await reveal(save, inSheet ? sheetX : (x0 ?? await pageX()), inSheet);
      if (fault === 'full') r.fill = await fillStore();
      else if (fault === 'read') r.readFault = await failNextRead();
      await tap(save);
      await msg.waitFor({ state: 'attached', timeout: 10_000 }).catch(() => {});
      await page.waitForTimeout(1_000);
      const b = await msg.boundingBox({ timeout: 1_000 }).catch(() => null);
      // Q017: the field a line under a field is about, at the same moment.
      if (field) {
        // Q018 (review R-3): a field asked for and not found is a FAIL,
        // not a pass; the record says it was asked for.
        r.fieldAsked = true;
        const f = await field.boundingBox({ timeout: 1_000 }).catch(() => null);
        r.fieldBox = f && { x: Math.round(f.x), y: Math.round(f.y), w: Math.round(f.width), h: Math.round(f.height) };
      }
      const bar = inSheet ? await sheetBarTop() : null;
      // On a page, the top bar's bottom: its title wraps at 2× text (the
      // import page's bar is about 196 px tall at 2× TR), so a fixed 56 px
      // would count a line hidden under the bar as in view.
      if (!inSheet) {
        const barBottom = await page.evaluate(() => {
          const hs = [...document.querySelectorAll('flt-semantics-host [role="heading"], flt-semantics-host h1, flt-semantics-host h2')]
            .map((e) => e.getBoundingClientRect()).filter((r) => r.width > 0 && r.top < 60);
          return hs.length ? Math.max(...hs.map((r) => r.bottom)) : null;
        }).catch(() => null);
        if (barBottom != null && barBottom > top) top = barBottom;
      }
      // A snack bar is laid out by the Scaffold right above its bottom bar:
      // its semantics node ends at the bar's top, which is its limit (its
      // text span, measured before, reached up to 9 px into the bar).
      const navTop = !inSheet && vp.touch ? await page.evaluate((vh) => {
        const tops = [...document.querySelectorAll('flt-semantics-host [role="tab"]')].map((e) => e.getBoundingClientRect().top).filter((t) => t > vh / 2);
        return tops.length ? Math.min(...tops) : null;
      }, vp.height).catch(() => null) : null;
      const limit = bar ?? navTop ?? vp.height;
      r.view = { box: b && { x: Math.round(b.x), y: Math.round(b.y), w: Math.round(b.width), h: Math.round(b.height) }, top, limit: Math.round(limit), limitIs: bar != null ? 'the sheet\'s Save bar' : navTop != null ? (snackBar ? 'the bottom bar (a snack bar above it)' : 'the bottom bar') : snackBar ? 'the window bottom (a snack bar)' : 'the window bottom' };
      const shot = `${g.variant}_${g.vp}_${g.locale}_${id.replace(/[^A-Za-z]+/g, '-')}_at-save.png`;
      await page.screenshot({ path: join(out, shot) }).catch(() => {});
      // A snack bar's lines, for text_scaled_2x, while it is shown.
      const atSaveLines = snackBar ? await perLine(page, msg, vp, { pitch: true }) : null;
      r.text = (await msg.count()) > 0 ? noJoin(await nameIn(msg)) : null;
      // Taken away before the tool reads the store itself.
      if (fault === 'read') r.readFault = { ...r.readFault, ...(await readFaultDone()) };
      r.storeAfter = await store();
      r.freed = await freeStore();
      r.still = still ? await still() : null;
      // Flutter clips a semantics box at its list's edge: a line cut by the
      // Save bar has a short box that lies "in view". Its whole height is
      // read once the line is brought into view, and the box at the save
      // must be that tall (2 px slack); a line taller than the space must
      // start at its top. One box after the reveal is not enough: the
      // reveal's own top is 64 px, so on a page whose top bar grows at 2x
      // (the import page, about 190 px) a line clipped by that bar passed
      // as revealed (the dev run read 44 px for a 384 px notice). The
      // tallest box seen while the list is moved through the line in
      // 40 px steps is its whole height (a clipped box is never taller).
      let whole = null;
      if (!snackBar && b) {
        const x = inSheet ? sheetX : (x0 ?? await pageX());
        await reveal(msg, x, inSheet);
        const seen = async () => {
          const u = await msg.boundingBox({ timeout: 1_000 }).catch(() => null);
          if (u && (!whole || u.height > whole.height)) whole = u;
        };
        await seen();
        for (const [dy, n] of [[-40, 12], [40, 24], [-40, 12]]) {
          for (let i = 0; i < n; i++) {
            await page.mouse.move(x, vp.height / 2);
            await page.mouse.wheel(0, dy);
            await page.waitForTimeout(80);
            await seen();
          }
        }
        // Back where it was at the save (its box then, when whole), so the
        // cell's later checks (theme, screenshot) see the page as the
        // person did, not the sweep's last position.
        for (let i = 0; i < 12 && whole && Math.abs(b.height - whole.height) <= 2; i++) {
          const u = await msg.boundingBox({ timeout: 1_000 }).catch(() => null);
          if (!u) break;
          // A box clipped at the top is placed by its bottom, else by its top.
          const dy = u.height < whole.height - 2 && u.y <= top + 2 ? (u.y + u.height) - (b.y + b.height) : u.y - b.y;
          if (Math.abs(dy) < 1.5) break;
          await page.mouse.move(x, vp.height / 2);
          await page.mouse.wheel(0, dy);
          await page.waitForTimeout(150);
        }
      } else {
        whole = await msg.boundingBox({ timeout: 1_000 }).catch(() => null);
      }
      r.view.wholeHeight = whole ? Math.round(whole.height) : null;
      const space = limit - top;
      const fits = !!b && b.y >= top && b.x >= 0 && b.x + b.width <= vp.width + 0.5 && b.y + b.height <= limit + (snackBar ? 0.5 : 2);
      r.view.inView = fits && whole != null && (b.height >= whole.height - 2 || (whole.height > space && b.y <= top + 24 && b.y + b.height >= limit - 2));
      // What the person sees 1 s after the press, kept for the review by eye.
      r.screenshotAt = shot;
      q16[id] = r;
      if (snackBar) q16[id].probeLines = atSaveLines;
      log('q016', id, JSON.stringify({ ...r, storeBefore: r.storeBefore?.length, storeAfter: r.storeAfter?.length }));
    };
    const openSheet = async (area, addName, title) => {
      await atArea(area);
      const add = page.getByRole('button', { name: addName, exact: true }).first();
      await reveal(add, await wheelX(area));
      await tap(add);
      sheetOpen = true;
      await xh(title).waitFor({ timeout: 15_000 });
      await page.waitForTimeout(600);
      const b = await xh(title).boundingBox({ timeout: 2_000 }).catch(() => null);
      sheetX = b ? Math.max(2, b.x - 8) : 6;
    };
    const stillSheet = (title) => async () => (await xh(title).count()) > 0 && (await sheetSave().count()) > 0;
    // Medications: the second synthetic item, saved as a person saves it.
    const medItem = async () => {
      await atArea('Medications');
      const took = page.getByRole('button', { name: T.medsTookIt, exact: true }).first();
      if ((await took.count()) > 0) return;
      await openSheet('Medications', T.medsAdd, T.medsAdd);
      await fillInSheet(T.medsName, S16.synthetic.medB);
      await reveal(sheetSave(), sheetX, true);
      await tap(sheetSave());
      await xh(T.medsAdd).waitFor({ state: 'hidden', timeout: 15_000 }).catch(() => {});
      sheetOpen = false;
      await page.waitForTimeout(600);
    };
    const formCell = (go) => ({
      label: S16.failed[0],
      target: () => failureLoc(),
      perLine: true,
      sheet: true,
      x: () => sheetX,
      q016: true,
      go: async () => go(),
    });
    Object.assign(EXTRA, {
      'Import: nothing saved': {
        label: `${S16.nothingSavedStart}…`,
        target: () => nodeOf(startLoc(S16.nothingSavedStart)),
        perLine: true,
        x: () => null,
        col: true,
        q016: true,
        go: async () => {
          await choose();
          await toTop(await pageX());
          const add = page.getByRole('button', { name: I.confirm, exact: true }).first();
          await refusedSave('Import: nothing saved', add, nodeOf(startLoc(S16.nothingSavedStart)), {
            inSheet: false,
            still: async () => {
              const c = page.getByRole('button', { name: I.confirm, exact: true }).first();
              return (await reveal(c, await pageX())) && (await textLoc(I.summary).count()) === 0;
            },
          });
        },
      },
      'Activity: save failed': formCell(async () => {
        await openSheet('Activity', U.actAdd, U.actAdd);
        await fillInSheet(S16.actWhat, S16.synthetic.act);
        await refusedSave('Activity: save failed', sheetSave(), failureLoc(), { still: stillSheet(U.actAdd) });
      }),
      'Conditions: save failed': formCell(async () => {
        await openSheet('Conditions', U.condAdd, U.condAdd);
        await fillInSheet(S16.condName, S16.synthetic.cond);
        await refusedSave('Conditions: save failed', sheetSave(), failureLoc(), { still: stillSheet(U.condAdd) });
      }),
      'Nutrition: save failed': formCell(async () => {
        await openSheet('Nutrition', U.foodAdd, U.foodAdd);
        await fillInSheet(S16.foodWhat, S16.synthetic.food);
        await refusedSave('Nutrition: save failed', sheetSave(), failureLoc(), { still: stillSheet(U.foodAdd) });
      }),
      'Today: feeling save failed': formCell(async () => {
        await openSheet('Today', U.feelOpen, S16.feelTitle);
        const chip = chipLoc(U.feelChip);
        await reveal(chip, sheetX, true);
        await tap(chip);
        await page.waitForTimeout(400);
        await refusedSave('Today: feeling save failed', sheetSave(), failureLoc(), { still: stillSheet(S16.feelTitle) });
      }),
      'Medications: item save failed': formCell(async () => {
        await openSheet('Medications', T.medsAdd, T.medsAdd);
        await fillInSheet(T.medsName, S16.synthetic.medA);
        await refusedSave('Medications: item save failed', sheetSave(), failureLoc(), { still: stillSheet(T.medsAdd) });
      }),
      'Medications: plan save failed': formCell(async () => {
        await medItem();
        const mx = await wheelX('Medications');
        const planBtn = page.getByRole('button', { name: S16.planAdd, exact: true }).first();
        await reveal(planBtn, mx);
        await tap(planBtn);
        sheetOpen = true;
        await xh(S16.planAdd).waitFor({ timeout: 15_000 });
        await page.waitForTimeout(600);
        const b = await xh(S16.planAdd).boundingBox({ timeout: 2_000 }).catch(() => null);
        sheetX = b ? Math.max(2, b.x - 8) : 6;
        await fillInSheet(S16.planSchedule, S16.synthetic.plan);
        await refusedSave('Medications: plan save failed', sheetSave(), failureLoc(), { still: stillSheet(S16.planAdd) });
      }),
      'Medications: pause failed': {
        label: S16.failed[0],
        target: () => failureLoc(),
        perLine: true,
        x: () => null,
        area: 'Medications',
        // A line under the plan's actions since U055 (no longer a snack
        // bar, Q017): judged as a line, brought into view and swept for
        // its whole height.
        q016: true,
        go: async () => {
          // The plan of the cell before, saved now that the store has room
          // (Save again, as a person tries again); else written afresh.
          if ((await xh(S16.planAdd).count()) > 0) {
            await reveal(sheetSave(), sheetX, true);
            await tap(sheetSave());
            await xh(S16.planAdd).waitFor({ state: 'hidden', timeout: 15_000 }).catch(() => {});
            sheetOpen = false;
            await page.waitForTimeout(800);
          }
          await atArea('Medications');
          const mx = await wheelX('Medications');
          const pause = page.getByRole('button', { name: S16.pause, exact: true }).first();
          if ((await pause.count()) === 0 && !(await reveal(pause, mx))) {
            await medItem();
            const planBtn = page.getByRole('button', { name: S16.planAdd, exact: true }).first();
            await reveal(planBtn, mx);
            await tap(planBtn);
            sheetOpen = true;
            await xh(S16.planAdd).waitFor({ timeout: 15_000 });
            await page.waitForTimeout(600);
            const b = await xh(S16.planAdd).boundingBox({ timeout: 2_000 }).catch(() => null);
            sheetX = b ? Math.max(2, b.x - 8) : 6;
            await fillInSheet(S16.planSchedule, S16.synthetic.plan);
            await reveal(sheetSave(), sheetX, true);
            await tap(sheetSave());
            await xh(S16.planAdd).waitFor({ state: 'hidden', timeout: 15_000 }).catch(() => {});
            sheetOpen = false;
            await page.waitForTimeout(800);
          }
          await reveal(pause, mx);
          await refusedSave('Medications: pause failed', pause, failureLoc(), {
            inSheet: false,
            still: async () => (await page.getByRole('button', { name: S16.pause, exact: true }).count()) > 0,
          });
        },
      },
      'Medications: dose save failed': formCell(async () => {
        await medItem();
        const mx = await wheelX('Medications');
        const took = page.getByRole('button', { name: T.medsTookIt, exact: true }).first();
        await reveal(took, mx);
        await tap(took);
        sheetOpen = true;
        await xh(T.medsDose).waitFor({ timeout: 15_000 });
        await page.waitForTimeout(600);
        const b = await xh(T.medsDose).boundingBox({ timeout: 2_000 }).catch(() => null);
        sheetX = b ? Math.max(2, b.x - 8) : 6;
        await refusedSave('Medications: dose save failed', sheetSave(), failureLoc(), { still: stillSheet(T.medsDose) });
      }),
    });

    // Q017 cells (after S004, U053–U056). Each save cell is judged as a
    // Q016 cell (refusedSave), with the words its state must say.
    const S17 = Q017_TEXT[g.locale];
    const Qt = Q_TEXT[g.locale];
    // What each Q017 cell expects: [words, how the state was reached].
    const q17want = {};
    const lineLoc = (re) => nodeOf(sem().getByText(re).or(sem().getByLabel(re)).first());
    const exactRe = (t) => new RegExp(`^${esc(t).replace(/-/g, '-[\\u2060]?')}$`);
    const startRe = (t) => new RegExp(`^${esc(t).replace(/-/g, '-[\\u2060]?')}`);
    const weightSave = () => page.getByRole('button', { name: Qt.weightSave, exact: true }).first();
    const weightBox = () => page.getByRole('textbox', { name: Qt.weightField }).first();
    const todayX = async () => wheelX('Today');
    // The weight card's field, typed once (it keeps the text after a refusal).
    const weightTyped = async () => {
      const w = weightBox();
      await reveal(w, await todayX());
      await tap(w);
      await page.waitForTimeout(300);
      await page.keyboard.press('ControlOrMeta+A');
      await page.keyboard.press('Backspace');
      await page.keyboard.type(SYNTHETIC_BODY.weight, { delay: 40 });
      await page.waitForTimeout(200);
    };
    // Nothing shown as saved: the card still says no weight is recorded,
    // and offers its Save.
    const weightStill = async () => (await lineLoc(startRe(S17.noWeight)).count()) > 0 && (await weightSave().count()) > 0;
    // The Timeline record sheet of the synthetic glucose (Q008's), open.
    const glucoseRecord = async () => {
      if ((await xh(T.versions).count()) > 0) return;
      await open('Timeline');
      await H(names.Timeline.heading).waitFor({ timeout: 15_000 });
      const tx = await wheelX('Timeline');
      const row = page.getByRole('button', { name: U.glucoseRow }).first();
      await reveal(row, tx);
      await tap(row);
      sheetOpen = true;
      await xh(T.versions).waitFor({ timeout: 15_000 });
      await page.waitForTimeout(500);
      const b = await xh(T.versions).boundingBox({ timeout: 2_000 }).catch(() => null);
      sheetX = b ? Math.max(2, b.x - 8) : 6;
    };
    const correctionOpen = async () => {
      if ((await page.getByRole('button', { name: U.saveCorrection, exact: true }).count()) > 0) return;
      await glucoseRecord();
      const c = page.getByRole('button', { name: U.correct, exact: true }).first();
      await reveal(c, sheetX, true);
      await tap(c);
      await page.waitForTimeout(800);
      await fillInSheet(U.glucoseValue, '6.5', true);
    };
    const correctionStill = async () => (await page.getByRole('button', { name: U.saveCorrection, exact: true }).count()) > 0;
    // Medications: an item with a plan (Q016's synthetic ones).
    const medPlan = async () => {
      await atArea('Medications');
      const mx = await wheelX('Medications');
      const pause = page.getByRole('button', { name: S16.pause, exact: true }).first();
      if ((await pause.count()) > 0 || (await reveal(pause, mx))) return;
      await medItem();
      const planBtn = page.getByRole('button', { name: S16.planAdd, exact: true }).first();
      await reveal(planBtn, mx);
      await tap(planBtn);
      sheetOpen = true;
      await xh(S16.planAdd).waitFor({ timeout: 15_000 });
      await page.waitForTimeout(600);
      const b = await xh(S16.planAdd).boundingBox({ timeout: 2_000 }).catch(() => null);
      sheetX = b ? Math.max(2, b.x - 8) : 6;
      await fillInSheet(S16.planSchedule, S16.synthetic.plan);
      await reveal(sheetSave(), sheetX, true);
      await tap(sheetSave());
      await xh(S16.planAdd).waitFor({ state: 'hidden', timeout: 15_000 }).catch(() => {});
      sheetOpen = false;
      await page.waitForTimeout(800);
    };
    // A dialog's title, by its words (a heading in the dialog's route).
    const dialogTitle = (t) => page.getByRole('heading', { name: exactRe(t) }).or(page.getByText(exactRe(t))).or(page.getByLabel(exactRe(t))).first();
    const q17dialog = {};
    // The dialog's parts as the semantics tree has them: each must be one
    // node with the whole words, and its confirming button must be
    // reachable in the window by scrolling the dialog (U055: scrollable).
    const readDialog = async (id, parts, confirm) => {
      const r = { parts: {} };
      const dx = 30;
      for (const [k, t] of Object.entries(parts)) {
        const loc = k === 'confirm' || k === 'cancel' ? page.getByRole('button', { name: exactRe(t) }).last() : lineLoc(exactRe(t));
        if (t == null) continue;
        r.parts[k] = { want: t, found: (await loc.count()) > 0 };
      }
      const c = page.getByRole('button', { name: exactRe(confirm) }).last();
      let box = null;
      for (let i = 0; i < 20; i++) {
        box = await c.boundingBox({ timeout: 1_000 }).catch(() => null);
        if (box && box.y >= 0 && box.y + box.height <= vp.height) break;
        await page.mouse.move(dx, vp.height / 2);
        await page.mouse.wheel(0, 120);
        await page.waitForTimeout(200);
      }
      r.confirmBox = box && { x: Math.round(box.x), y: Math.round(box.y), w: Math.round(box.width), h: Math.round(box.height) };
      r.confirmInWindow = !!box && box.y >= 0 && box.y + box.height <= vp.height && box.x >= 0 && box.x + box.width <= vp.width + 0.5;
      // Back to the dialog's top, where its title is.
      for (let i = 0; i < 10; i++) { await page.mouse.move(dx, vp.height / 2); await page.mouse.wheel(0, -600); await page.waitForTimeout(80); }
      await page.waitForTimeout(300);
      q17dialog[id] = r;
    };
    // Cells: [words wanted, fault, how], and the go of each.
    const fieldCell = (id, want, fault, go) => {
      q17want[id] = { want, fault };
      return {
        label: (want ?? 'the line the card shows').slice(0, 60),
        // By its first words, as failureLoc finds it (the said check
        // compares the whole text).
        target: () => lineLoc(startRe((q17want[id].want ?? '\u0000').slice(0, 40))),
        perLine: true,
        x: () => (q17want[id].inSheet ? sheetX : q17want[id].x ?? null),
        get sheet() { return !!q17want[id].inSheet; },
        q017: true,
        go: async () => go(),
      };
    };
    Object.assign(EXTRA, {
      'Today: weight refused': fieldCell('Today: weight refused', S16.failed[0], 'full', async () => {
        await atArea('Today');
        await weightTyped();
        q17want['Today: weight refused'].x = await todayX();
        await refusedSave('Today: weight refused', weightSave(), failureLoc(), { inSheet: false, x0: q17want['Today: weight refused'].x, still: weightStill, field: weightBox() });
      }),
      'Today: weight unknown outcome': fieldCell('Today: weight unknown outcome', S17.unknown, 'read', async () => {
        await atArea('Today');
        await weightTyped();
        q17want['Today: weight unknown outcome'].x = await todayX();
        await refusedSave('Today: weight unknown outcome', weightSave(), failureLoc(), { inSheet: false, fault: 'read', x0: q17want['Today: weight unknown outcome'].x, still: weightStill, field: weightBox() });
      }),
      'Activity: time error': fieldCell('Activity: time error', S17.timeFormat, 'none', async () => {
        q17want['Activity: time error'].inSheet = true;
        await openSheet('Activity', U.actAdd, U.actAdd);
        await fillInSheet(S16.actWhat, S16.synthetic.act);
        await fillInSheet(U.actWhen, U.badTime, true);
        await refusedSave('Activity: time error', sheetSave(), lineLoc(startRe(S17.timeFormat.slice(0, 24))), { fault: 'none', still: stillSheet(U.actAdd), field: textbox(U.actWhen) });
      }),
      'Today: measurement error': fieldCell('Today: measurement error', S17.notPositive, 'none', async () => {
        q17want['Today: measurement error'].inSheet = true;
        await closeSheet();
        await openGlucoseSheet();
        await pickChip(U.glucoseUnit, sheetX);
        await fillInSheet(U.glucoseValue, '0', true);
        const save = page.getByRole('button', { name: U.saveMeasurement, exact: true }).first();
        await refusedSave('Today: measurement error', save, lineLoc(exactRe(S17.notPositive)), {
          fault: 'none',
          still: async () => (await page.getByRole('button', { name: U.saveMeasurement, exact: true }).count()) > 0,
          field: textbox(U.glucoseValue),
        });
      }),
      'Timeline: correction refused': fieldCell('Timeline: correction refused', S16.failed[0], 'full', async () => {
        q17want['Timeline: correction refused'].inSheet = true;
        // The glucose the corrections need, saved from the sheet the cell
        // before left open (its value typed again), as a person tries again.
        if ((await page.getByRole('button', { name: U.saveMeasurement, exact: true }).count()) === 0) await openGlucoseSheet();
        await pickChip(U.glucoseUnit, sheetX);
        await fillInSheet(U.glucoseValue, '6', true);
        const save = page.getByRole('button', { name: U.saveMeasurement, exact: true }).first();
        await reveal(save, sheetX, true);
        await tap(save);
        await chipLoc(U.glucoseTiming).waitFor({ state: 'detached', timeout: 15_000 }).catch(() => {});
        sheetOpen = false;
        await page.waitForTimeout(600);
        chipPicks = new Map();
        // "Saved: 6 mmol/L" stays until closed when navigation is
        // accessible (semantics on, as here); a person closes it. Left
        // open it covered the later cells' lines at the window bottom.
        const close = page.getByRole('button', { name: S17.closeSnack, exact: true }).first();
        if ((await close.count()) > 0) { await tap(close); await page.waitForTimeout(500); }
        await correctionOpen();
        const save2 = page.getByRole('button', { name: U.saveCorrection, exact: true }).first();
        await refusedSave('Timeline: correction refused', save2, failureLoc(), { still: correctionStill, field: textbox(U.glucoseValue) });
      }),
      'Timeline: correction unknown outcome': fieldCell('Timeline: correction unknown outcome', S17.unknown, 'read', async () => {
        q17want['Timeline: correction unknown outcome'].inSheet = true;
        await correctionOpen();
        const save = page.getByRole('button', { name: U.saveCorrection, exact: true }).first();
        await refusedSave('Timeline: correction unknown outcome', save, failureLoc(), { fault: 'read', still: correctionStill, field: textbox(U.glucoseValue) });
      }),
      'Timeline: entered in error dialog': {
        label: S17.eieTitle,
        target: () => dialogTitle(S17.eieTitle),
        perLine: true,
        x: () => 30,
        sheet: true,
        q017dialog: true,
        go: async () => {
          await glucoseRecord();
          // Leave the correction (its Cancel), back to the record's actions.
          const cc = page.getByRole('button', { name: exactRe(S17.cancel) }).first();
          if (await correctionStill()) { await reveal(cc, sheetX, true); await tap(cc); await page.waitForTimeout(600); }
          const eie = page.getByRole('button', { name: exactRe(S17.eie) }).first();
          await reveal(eie, sheetX, true);
          await tap(eie);
          await dialogTitle(S17.eieTitle).waitFor({ state: 'attached', timeout: 10_000 }).catch(() => {});
          await page.waitForTimeout(700);
          await readDialog('Timeline: entered in error dialog', { title: S17.eieTitle, body: S17.eieBody, cancel: S17.cancel, confirm: S17.eie }, S17.eie);
        },
      },
      'Timeline: entered in error refused': fieldCell('Timeline: entered in error refused', S16.failed[0], 'full', async () => {
        q17want['Timeline: entered in error refused'].inSheet = true;
        const confirm = page.getByRole('button', { name: exactRe(S17.eie) }).last();
        // The dialog of the cell before; its confirming button brought
        // into the window first (the dialog scrolls at 2×).
        if (!(await dialogTitle(S17.eieTitle).count())) {
          await glucoseRecord();
          const eie = page.getByRole('button', { name: exactRe(S17.eie) }).first();
          await reveal(eie, sheetX, true);
          await tap(eie);
          await page.waitForTimeout(700);
        }
        for (let i = 0; i < 20; i++) {
          const b = await confirm.boundingBox({ timeout: 1_000 }).catch(() => null);
          if (b && b.y >= 0 && b.y + b.height <= vp.height) break;
          await page.mouse.move(30, vp.height / 2);
          await page.mouse.wheel(0, 120);
          await page.waitForTimeout(200);
        }
        await refusedSave('Timeline: entered in error refused', confirm, failureLoc(), {
          inDialog: true,
          still: async () => (await page.getByRole('button', { name: exactRe(S17.eie) }).count()) > 0 && (await xh(T.versions).count()) > 0,
        });
      }),
      'Medications: pause refused line': fieldCell('Medications: pause refused line', S16.failed[0], 'full', async () => {
        await closeSheet();
        await medPlan();
        const mx = await wheelX('Medications');
        q17want['Medications: pause refused line'].x = mx;
        const pause = page.getByRole('button', { name: S16.pause, exact: true }).first();
        await refusedSave('Medications: pause refused line', pause, failureLoc(), {
          inSheet: false,
          x0: mx,
          still: async () => (await page.getByRole('button', { name: S16.pause, exact: true }).count()) > 0,
        });
      }),
      'Medications: stop dialog': {
        label: S17.stopTitle,
        target: () => dialogTitle(S17.stopTitle),
        perLine: true,
        x: () => 30,
        sheet: true,
        q017dialog: true,
        go: async () => {
          await medPlan();
          const mx = await wheelX('Medications');
          const stop = page.getByRole('button', { name: exactRe(S17.stop) }).first();
          await reveal(stop, mx);
          await tap(stop);
          await dialogTitle(S17.stopTitle).waitFor({ state: 'attached', timeout: 10_000 }).catch(() => {});
          await page.waitForTimeout(700);
          await readDialog('Medications: stop dialog', { title: S17.stopTitle, body: S17.stopBody, cancel: S17.cancel, confirm: S17.stop }, S17.stop);
        },
      },
      'Medications: stop refused': fieldCell('Medications: stop refused', S16.failed[0], 'full', async () => {
        const confirm = page.getByRole('button', { name: exactRe(S17.stop) }).last();
        if (!(await dialogTitle(S17.stopTitle).count())) {
          await medPlan();
          const stop = page.getByRole('button', { name: exactRe(S17.stop) }).first();
          await reveal(stop, await wheelX('Medications'));
          await tap(stop);
          await page.waitForTimeout(700);
        }
        for (let i = 0; i < 20; i++) {
          const b = await confirm.boundingBox({ timeout: 1_000 }).catch(() => null);
          if (b && b.y >= 0 && b.y + b.height <= vp.height) break;
          await page.mouse.move(30, vp.height / 2);
          await page.mouse.wheel(0, 120);
          await page.waitForTimeout(200);
        }
        q17want['Medications: stop refused'].x = await wheelX('Medications');
        await refusedSave('Medications: stop refused', confirm, failureLoc(), {
          inSheet: false,
          inDialog: true,
          x0: q17want['Medications: stop refused'].x,
          still: async () => (await page.getByRole('button', { name: S16.pause, exact: true }).count()) > 0,
        });
      }),
      'Today: restore damaged file': fieldCell('Today: restore damaged file', null, 'file', async () => restoreDamaged('Today: restore damaged file')),
      'Today: restore damaged file again': fieldCell('Today: restore damaged file again', null, 'file', async () => restoreDamaged('Today: restore damaged file again')),
    });
    // The Your data card's restore with the SYNTHETIC damaged file: what the
    // card says is read, and must end with the way out (another file).
    async function restoreDamaged(id) {
      await atArea('Today');
      const tx = await todayX();
      q17want[id].x = tx;
      const btn = page.getByRole('button', { name: T.restore, exact: true }).first();
      const msg = lineLoc(new RegExp(`${esc(S17.tryAnother)}$`));
      const r = { storeBefore: await store(), fault: 'file' };
      await reveal(btn, tx);
      const [chooser] = await Promise.all([page.waitForEvent('filechooser', { timeout: 15_000 }).catch(() => null), tap(btn)]);
      r.chooser = !!chooser;
      if (chooser) await chooser.setFiles({ name: SYNTHETIC_DAMAGED_NAME, mimeType: 'application/json', buffer: Buffer.from(SYNTHETIC_DAMAGED, 'utf8') });
      await msg.waitFor({ state: 'attached', timeout: 10_000 }).catch(() => {});
      await page.waitForTimeout(1_000);
      const b = await msg.boundingBox({ timeout: 1_000 }).catch(() => null);
      const navTop = vp.touch ? await page.evaluate((vh) => {
        const tops = [...document.querySelectorAll('flt-semantics-host [role="tab"]')].map((e) => e.getBoundingClientRect().top).filter((t) => t > vh / 2);
        return tops.length ? Math.min(...tops) : null;
      }, vp.height).catch(() => null) : null;
      const top = 56;
      const limit = navTop ?? vp.height;
      r.view = { box: b && { x: Math.round(b.x), y: Math.round(b.y), w: Math.round(b.width), h: Math.round(b.height) }, top, limit: Math.round(limit), limitIs: navTop != null ? 'the bottom bar' : 'the window bottom' };
      const shot = `${g.variant}_${g.vp}_${g.locale}_${id.replace(/[^A-Za-z]+/g, '-')}_at-save.png`;
      await page.screenshot({ path: join(out, shot) }).catch(() => {});
      r.screenshotAt = shot;
      r.text = (await msg.count()) > 0 ? noJoin(await nameIn(msg)) : null;
      r.storeAfter = await store();
      let whole = null;
      if (b) {
        await reveal(msg, tx);
        const seen = async () => {
          const u = await msg.boundingBox({ timeout: 1_000 }).catch(() => null);
          if (u && (!whole || u.height > whole.height)) whole = u;
        };
        await seen();
        for (const [dy, n] of [[-40, 8], [40, 16], [-40, 8]]) {
          for (let i = 0; i < n; i++) { await page.mouse.move(tx, vp.height / 2); await page.mouse.wheel(0, dy); await page.waitForTimeout(80); await seen(); }
        }
      }
      r.view.wholeHeight = whole ? Math.round(whole.height) : null;
      const space = limit - top;
      const fits = !!b && b.y >= top && b.x >= 0 && b.x + b.width <= vp.width + 0.5 && b.y + b.height <= limit + 2;
      r.view.inView = fits && whole != null && (b.height >= whole.height - 2 || (whole.height > space && b.y <= top + 24 && b.y + b.height >= limit - 2));
      // Restore is still offered: the card's button, under the line and
      // the card's explanation (at 2x text out of the semantics tree until
      // scrolled to): looked for below, then above.
      for (const [dy, n] of [[200, 15], [-200, 40]]) {
        for (let i = 0; i < n && (await btn.count()) === 0; i++) {
          await page.mouse.move(tx, vp.height / 2);
          await page.mouse.wheel(0, dy);
          await page.waitForTimeout(150);
        }
      }
      r.still = (await btn.count()) > 0;
      q16[id] = r;
      q17want[id].want = r.text && r.text.endsWith(S17.tryAnother) ? r.text : null;
      log('q017', id, JSON.stringify({ ...r, storeBefore: r.storeBefore?.length, storeAfter: r.storeAfter?.length }));
    }

    // The light-theme group chooses Light in Settings first (dark is the
    // default).
    let themeApplied = null;
    if (g.theme === 'light') {
      try {
        await open('Settings');
        const light = chipLoc(U.light);
        await reveal(light, await pageX());
        await tap(light);
        await page.waitForTimeout(600);
        themeApplied = (await light.getAttribute('aria-checked').catch(() => null)) === 'true';
        await toTop(await pageX());
      } catch (e) {
        log('theme', e.message.split('\n')[0]);
        themeApplied = false;
      }
    }

    // Palette groups set the palette through Settings first.
    let paletteApplied = null;
    if (g.palette) {
      try {
        await open('Settings');
        // Q011: TR palette groups; the swatch and its note in the page's
        // language (the Axolotl swatch is "Aksolotl" in Turkish).
        const pName = PALETTE_NAME[g.locale][g.palette];
        const swatch = page.getByRole('button', { name: pName, exact: true }).first();
        for (let i = 0; i < 30; i++) {
          const b = await swatch.boundingBox().catch(() => null);
          if (b && b.y > 60 && b.y + b.height < vp.height - 10) break;
          await page.mouse.move(await pageX(), vp.height / 2);
          await page.mouse.wheel(0, b ? Math.max(-400, Math.min(400, b.y - vp.height / 2)) : 300);
          await page.waitForTimeout(200);
        }
        await tap(swatch);
        await page.waitForTimeout(600);
        // The note under the swatches appears only once a palette other than
        // Standard is chosen.
        const note = page.getByText(paletteNoteRe(g.locale, pName)).or(page.getByLabel(paletteNoteRe(g.locale, pName)));
        await note.first().waitFor({ state: 'attached', timeout: 5_000 }).catch(() => {});
        paletteApplied = (await note.count()) > 0;
        await toTop(await pageX());
      } catch (e) {
        log('palette', e.message.split('\n')[0]);
        paletteApplied = false;
      }
    }

    let first = true;
    for (const id of g.screens) {
      const key = cellId(g, id);
      if (!first) sink = { pageErrors: [], consoleErrors: [], failedRequests: [], overflow: [], flutterErrors: [] };
      first = false;
      const cell = { id: key, variant: g.variant, viewport: g.vp, size: `${vp.width}x${vp.height}`, locale: g.locale, screen: id, checks: {} };
      cells[key] = cell;
      groupKeys.push(key);
      const set = (name, status, detail = '') => { cell.checks[name] = { status, detail }; };
      cutAtListEnd = [];
      chipPicks = new Map();
      disclosure = null;
      loadedView = null;
      let reached = false;
      log('cell', key);
      const ex = EXTRA[id];
      let x = 6;
      let probeHeight = null;
      let lockReasonSeen = false;
      try {
        if (ex) {
          if (!ex.firstRun) await leaveFirstRun();
          await ex.go();
          x = ex.x() ?? (ex.firstRun ? await headX(ex.label) : ex.area ? await wheelX(ex.area) : ex.col ? await pageX() : await wheelX('Today'));
          if (ex.probe && ex.perLine) {
            await toTop(x);
            const pl = await perLine(page, ex.probe(), vp);
            cell.probeLines = pl;
            probeHeight = pl?.lineHeight ?? null;
          } else if (ex.probeLines) {
            // Q011: measured by the cell itself, where the paragraph is
            // wholly in the window.
            cell.probeLines = ex.probeLines();
            probeHeight = cell.probeLines?.lineHeight ?? null;
          } else if (ex.probe) { await toTop(x); probeHeight = (await ex.probe().boundingBox({ timeout: 2_000 }).catch(() => null))?.height ?? null; }
          else if (ex.probeHeight) probeHeight = ex.probeHeight();
          // A title sits in the top bar (from y 0), like a sheet's content.
          // Q016: a snack bar leaves after its 4 s (SnackBar's default) and
          // cannot be scrolled back to; the cell's line counts as shown when
          // refusedSave saw it 1 s after the press (its box, whole text and
          // a kept screenshot), and its lines are measured then.
          reached = ex.snackBar ? !!(q16[id]?.view?.box && q16[id]?.text) : await reveal(ex.target(), x, !!ex.sheet || !!ex.title);
          if (!reached) cell.navError = 'target not brought into view';
          // Read while the section is on screen (lazy lists drop it later).
          if (reached && id === 'Settings: app lock') {
            await page.waitForTimeout(300);
            lockReasonSeen = (await page.getByText(T.lockReason, { exact: true }).count()) + (await page.getByLabel(T.lockReason, { exact: true }).count()) > 0;
          }
        } else {
          await leaveFirstRun();
          if (!(g.palette && id === 'Settings' && inSettings)) await open(id);
          await H(names[id].heading).waitFor({ timeout: 15_000 });
          reached = await H(names[id].heading).isVisible();
        }
      } catch (e) {
        cell.navError = e.message.split('\n')[0];
      }
      log('reached', reached, cell.navError ?? '');
      const targetLoc = ex ? ex.target() : H(names[id].heading);
      if (!ex) x = reached ? await wheelX(id) : 6;
      if (!ex && reached && id !== 'Settings') await toTop(x);
      if (mode === 'release') {
        const seenBox = ex?.snackBar ? q16[id]?.view?.box : null;
        const hb = !reached ? null : seenBox ? { x: seenBox.x, y: seenBox.y, width: seenBox.w, height: seenBox.h } : await targetLoc.boundingBox({ timeout: 2_000 }).catch(() => null);
        if (reached && ex?.perLine && !ex.probe && !ex.probeLines) {
          cell.probeLines = await perLine(page, targetLoc, vp);
          probeHeight = cell.probeLines?.lineHeight ?? null;
        }
        const what = `"${ex ? ex.label : names[id].heading}"`;
        set('heading_visible', reached && hb && hb.y >= 0 && hb.y + hb.height <= vp.height ? 'PASS' : 'FAIL', reached ? what : `${what} not shown${cell.navError ? `: ${cell.navError}` : ''}`);
        if (g.palette) set('palette_applied', paletteApplied ? 'PASS' : 'FAIL', `${g.palette} chosen in Settings`);
        // U043: the chip the cell selected is exposed as checked (a selected
        // WholeChip is a checkbox with aria-checked on the web).
        // The cell must have made the selection itself (U044): a chip that
        // was already checked proves nothing about selecting.
        if (ex?.chip) {
          const ac = reached ? await ex.target().getAttribute('aria-checked', { timeout: 2_000 }).catch(() => null) : null;
          const p = chipPicks.get(ex.label);
          const selected = !!p && p.tapped && p.before !== 'true' && p.after === 'true';
          const how = !p ? 'the cell did not pick it' : p.tapped ? `picked: aria-checked ${p.before} → ${p.after}` : `already checked before the cell (aria-checked ${p.before}): no selection was made`;
          set('chip_checked', selected && ac === 'true' ? 'PASS' : 'FAIL', `checkbox "${ex.label}" aria-checked=${ac}; ${how}`);
        }
        // Q009: the lab date helper is the whole pattern of the language on
        // one line (a line of bodySmall is about 17 px at 1× and 33 at 2×:
        // more than 24 px per 1× of text is a second line); the correction's
        // error says the whole message and lies within the window.
        if (ex && (id === 'Labs: date helper' || id === 'Timeline: correction error')) {
          const el = reached ? await ex.target().evaluate((e) => {
            const r = e.getBoundingClientRect();
            return { t: (e.getAttribute('aria-label') || e.textContent || '').replace(/⁠/g, '').trim(), x: r.left, y: r.top, w: r.width, h: r.height };
          }).catch(() => null) : null;
          cell.textBox = el;
          const box = el ? `box ${Math.round(el.x)},${Math.round(el.y)} ${Math.round(el.w)}x${Math.round(el.h)}` : 'not found';
          const inWindow = !!el && el.x >= 0 && el.x + el.w <= vp.width + 0.5 && el.y >= 0 && el.y + el.h <= vp.height;
          if (id === 'Labs: date helper') {
            const lineMax = 24 * (g.fontSize ? 2 : 1);
            set('date_helper_one_line', el && el.t === U.dateHelper && el.h <= lineMax && inWindow ? 'PASS' : 'FAIL',
              el ? `"${el.t}" ${box}, one line at most ${lineMax} px tall` : 'helper not found');
          } else {
            set('error_shown_whole', el && el.t === U.timeError && inWindow ? 'PASS' : 'FAIL',
              el ? `"${el.t.slice(0, 50)}…" (${el.t === U.timeError ? 'whole message' : 'NOT the whole message'}) ${box}` : `no error after typing "${U.badTime}" and ${U.saveCorrection}`);
          }
        }
        // Q008 (U044): the compact rail stays 80 dp wide and every one of
        // its 11 items (4 primary, 6 areas, Settings) lies whole inside
        // the rail and the window. Line counts are judged by eye.
        if (g.rail) {
          // U045: only the rail's own items count. The rail is the
          // outermost semantics node, above a button or tab near the left
          // edge, whose box lies within the rail's 80 dp (the web build
          // gives the rail a group node 80 wide); its items are the buttons
          // and tabs inside that node. A control elsewhere on the page, even
          // one drawn near the left edge, is not inside it.
          const found = await page.evaluate(() => {
            const host = document.querySelector('flt-semantics-host');
            if (!host) return { items: [], box: null };
            const sel = '[role="button"], [role="tab"]';
            const inRail = (r) => r.width > 0 && r.left >= -1 && r.right <= 81 && r.height >= 200;
            const containers = new Set();
            for (const e of host.querySelectorAll(sel)) {
              const r = e.getBoundingClientRect();
              if (!(r.width > 0 && r.left < 40 && r.top > 60)) continue;
              let top = null;
              for (let a = e.parentElement; a && a !== host; a = a.parentElement) if (inRail(a.getBoundingClientRect())) top = a;
              if (top) containers.add(top);
            }
            const best = [...containers].map((c) => ({ c, n: c.querySelectorAll(sel).length })).sort((a, b) => b.n - a.n)[0];
            if (!best) return { items: [], box: null };
            const br = best.c.getBoundingClientRect();
            const items = [...best.c.querySelectorAll(sel)].map((e) => ({ n: (e.getAttribute('aria-label') ?? e.textContent ?? '').trim().split('\n')[0], r: e.getBoundingClientRect() }))
              .filter(({ r }) => r.width > 0)
              .map(({ n, r }) => ({ n, x: Math.round(r.left), y: Math.round(r.top), w: Math.round(r.width), h: Math.round(r.height) }));
            return { items, box: { x: Math.round(br.left), y: Math.round(br.top), w: Math.round(br.width), h: Math.round(br.height) }, containers: containers.size };
          }).catch(() => ({ items: [], box: null }));
          const rail = found.items;
          const out = rail.filter((b) => b.x < 0 || b.x + b.w > 81 || b.y + b.h > vp.height);
          cell.rail = rail;
          cell.railBox = found.box;
          set('rail_in_window', rail.length >= 11 && out.length === 0 ? 'PASS' : 'FAIL',
            `${rail.length} items inside the rail node${found.box ? ` (${found.box.x},${found.box.y} ${found.box.w}x${found.box.h})` : ' (no rail node found)'}; widest ends at x ${Math.max(0, ...rail.map((b) => b.x + b.w))}, lowest at y ${Math.max(0, ...rail.map((b) => b.y + b.h))} of ${vp.height}${out.length ? `; outside: ${out.map((b) => `"${b.n}" ${b.x},${b.y} ${b.w}x${b.h}`).join('; ')}` : ''}`);
        }
        // Compared later: 2× text must really reach the app. Settings' title
        // is in the top bar, whose text Flutter caps at about 1.34×, so the
        // first heading of its content is measured there.
        const probe = id === 'Settings' ? H(SETTINGS_FIRST_HEADING[g.locale]) : null;
        cell.headingHeight = ex?.probe || ex?.probeHeight || ex?.probeLines || ex?.perLine ? probeHeight : probe ? (await probe.boundingBox().catch(() => null))?.height ?? null : hb?.height ?? null;
        const shot = `${g.variant}_${g.vp}_${g.locale}_${id.replace(/[^A-Za-z]+/g, '-')}.png`;
        await page.screenshot({ path: join(out, shot) }).catch(() => {});
        cell.screenshot = shot;
        // U045: the theme is checked on the rendered colours (dark unless
        // the group chose Light in Settings), not only on the chip's state.
        if ((!g.palette || g.theme) && !ex?.setsPalette) {
          const want = g.theme ?? 'dark';
          const col = await surfaceColours(join(out, shot)).catch((e) => ({ error: e.message.split('\n')[0] }));
          cell.colours = col;
          const ok = !col.error && col.topIs?.startsWith(`${want}.`) && col.share[want] >= 0.25 && (g.theme !== 'light' || themeApplied);
          const pct = (v) => `${Math.round(v * 100)} %`;
          set('theme_applied', ok ? 'PASS' : 'FAIL', col.error ? `screenshot not read: ${col.error}`
            : `want ${want}${g.theme === 'light' ? ` (${U.light} chosen in Settings: chip checked ${themeApplied})` : ''}; most common colour #${col.top} (${pct(col.topShare)}, ${col.topIs ?? 'not a theme surface'}); ${want} surfaces ${pct(col.share[want])}, ${want === 'dark' ? 'light' : 'dark'} surfaces ${pct(col.share[want === 'dark' ? 'light' : 'dark'])}`);
        }
        // A title (first run, Summary, Derived, the how-to) is drawn whole:
        // its box lies inside the window, at the top of the page.
        if (ex?.title && reached) {
          await toTop(x);
          const tb = await ex.title().boundingBox({ timeout: 2_000 }).catch(() => null);
          cell.titleBox = tb;
          set('title_whole', tb && tb.x >= 0 && tb.y >= 0 && tb.x + tb.width <= vp.width + 0.5 && tb.y + tb.height <= vp.height ? 'PASS' : 'FAIL',
            tb ? `title box ${Math.round(tb.x)},${Math.round(tb.y)} ${Math.round(tb.width)}x${Math.round(tb.height)} in ${vp.width}x${vp.height}` : 'title not found');
        }
      }
      // Sweep the screen top to bottom: Flutter builds lazy lists only near
      // the viewport and clips semantics rects at the list's edges, so each
      // control is measured at the largest size seen while scrolling.
      const seen = new Map();
      const headingsSeen = new Set();
      const labelsSeen = new Set();
      const stackedSeen = new Set();
      let hscroll = { max: 0, width: vp.width };
      if (reached && ex) await toTop(x);
      if (reached) {
        let lastSig = '';
        let same = 0;
        for (let i = 0; i < 80; i++) {
          const snap = await page.evaluate(({ TARGET_ROLES, vw, vh }) => {
            const nameOf = (e) => {
              const lab = e.getAttribute('aria-label');
              if (lab && lab.trim()) return lab.trim();
              const by = e.getAttribute('aria-labelledby');
              if (by) { const t = by.split(/\s+/).map((i) => document.getElementById(i)?.textContent ?? '').join(' ').trim(); if (t) return t; }
              return (e.textContent ?? '').replace(/\s+/g, ' ').trim();
            };
            const nodes = [];
            const headings = [];
            const labels = [];
            const visible = [];
            for (const e of document.querySelectorAll('flt-semantics-host [role="heading"], flt-semantics-host h1, flt-semantics-host h2, flt-semantics-host h3, flt-semantics-host h4, flt-semantics-host h5, flt-semantics-host h6')) {
              const n = nameOf(e);
              if (n) headings.push(n);
            }
            for (const e of document.querySelectorAll('flt-semantics-host [aria-label]')) {
              const l = e.getAttribute('aria-label')?.trim();
              if (l) labels.push(l);
            }
            for (const e of document.querySelectorAll('flt-semantics-host flt-semantics')) {
              const n = nameOf(e);
              if (n) labels.push(n);
              const r = e.getBoundingClientRect();
              if (r.width <= 0 || r.height <= 0 || r.bottom <= 0 || r.top >= vh || r.right <= 0 || r.left >= vw) continue;
              if (n) visible.push(`${n.slice(0, 40)}@${Math.round(r.top)}`);
            }
            for (const e of document.querySelectorAll('flt-semantics-host [role], flt-semantics-host a, flt-semantics-host [flt-tappable]')) {
              const role = e.tagName === 'A' ? 'link' : (e.getAttribute('role') ?? '');
              const tappable = e.hasAttribute('flt-tappable');
              if (!TARGET_ROLES.includes(role) && !tappable) continue;
              // A slider's semantics node holds the engine's own range
              // <input> (4 px shorter than the node, Q005); the node is what
              // Flutter reports, so measure it.
              const r = (e.tagName === 'INPUT' && e.parentElement?.tagName === 'FLT-SEMANTICS' ? e.parentElement : e).getBoundingClientRect();
              if (r.width <= 0 || r.height <= 0 || r.bottom <= 0 || r.top >= vh || r.right <= 0 || r.left >= vw) continue;
              nodes.push({ role: role || 'tappable', tappable, name: nameOf(e), x: Math.round(r.left), y: Math.round(r.top), w: Math.round(r.width), h: Math.round(r.height), disabled: e.getAttribute('aria-disabled') === 'true' });
            }
            // The page's own horizontal scroll: the document's scroll width
            // and whether the window really moves sideways. (Flutter's body
            // is fixed with overflow hidden, so content clipped inside it is
            // not page scroll.)
            // Headings stacked one above another (Q005): a heading whose
            // next visible text below it, in the same column, is another
            // heading with no other text between them.
            const isHead = (e) => e.getAttribute('role') === 'heading' || /^H[1-6]$/.test(e.tagName);
            const leaves = [];
            for (const e of document.querySelectorAll('flt-semantics-host flt-semantics, flt-semantics-host [role="heading"], flt-semantics-host h1, flt-semantics-host h2, flt-semantics-host h3, flt-semantics-host h4, flt-semantics-host h5, flt-semantics-host h6')) {
              const n = nameOf(e);
              if (!n) continue;
              const head = isHead(e);
              if (!head && [...e.querySelectorAll('flt-semantics, [role="heading"]')].some((c) => nameOf(c))) continue;
              const r = e.getBoundingClientRect();
              if (r.width <= 0 || r.height <= 0 || r.bottom <= 0 || r.top >= vh || r.right <= 0 || r.left >= vw) continue;
              leaves.push({ n: n.slice(0, 60), head, top: r.top, bottom: r.bottom, left: r.left, right: r.right });
            }
            leaves.sort((a, b) => a.top - b.top || a.left - b.left);
            const stacked = [];
            // The top bar's title (above y 56) stands over the whole page
            // and is not counted.
            for (const a of leaves.filter((l) => l.head && l.top >= 56)) {
              const below = leaves.filter((b) => b !== a && b.top >= a.bottom - 2 && b.left < a.right && b.right > a.left && b.n !== a.n && !a.n.includes(b.n));
              const next = below[0];
              if (next && next.head && next.top - a.bottom < 32) stacked.push(`"${a.n}" / "${next.n}"`);
            }
            const de = document.documentElement;
            const y = window.scrollY;
            window.scrollTo(100000, y);
            const sx = window.scrollX;
            window.scrollTo(0, y);
            return { nodes, headings, labels, visible, stacked, sw: Math.max(de.scrollWidth, window.innerWidth + sx), iw: window.innerWidth };
          }, { TARGET_ROLES, vw: vp.width, vh: vp.height });
          hscroll = { max: Math.max(hscroll.max, snap.sw), width: snap.iw };
          for (const h of snap.headings) headingsSeen.add(h);
          for (const p of snap.stacked) stackedSeen.add(p);
          for (const l of snap.labels) labelsSeen.add(l);
          for (const n of snap.nodes) {
            const k = `${n.role}|${n.name}|${n.x}`;
            const prev = seen.get(k);
            if (!prev) seen.set(k, { ...n });
            else { prev.w = Math.max(prev.w, n.w); prev.h = Math.max(prev.h, n.h); }
          }
          const sig = snap.visible.length ? snap.visible.join('|') : snap.nodes.map((n) => `${n.name}@${n.y}`).join('|');
          if (sig === lastSig) { if (++same >= 2) break; } else same = 0;
          lastSig = sig;
          log('sweep', i, snap.nodes.length);
          // MATRIX_SWEEP_SHOTS=<regex on the cell id>: one screenshot per
          // sweep step, for a review by eye of everything the sweep passes
          // (Q008: every field name of a sheet). Not part of the verdict.
          if (sweepShots && mode === 'release' && sweepShots.test(key)) {
            await page.screenshot({ path: join(out, `${g.variant}_${g.vp}_${g.locale}_${id.replace(/[^A-Za-z]+/g, '-')}_sweep${String(i).padStart(2, '0')}.png`) }).catch(() => {});
          }
          await page.mouse.move(x, vp.height / 2);
          await page.mouse.wheel(0, Math.round(vp.height * (mode === 'debug' ? 0.65 : 0.3)));
          await page.waitForTimeout(mode === 'debug' ? 300 : 250);
        }
        await toTop(x);
      }
      if (mode === 'release' && reached) {
        set('no_stacked_headings', stackedSeen.size === 0 ? 'PASS' : 'FAIL', stackedSeen.size ? [...stackedSeen].slice(0, 6).join('; ') : 'no heading directly above another');
        if (g.locale === 'tr-TR') {
          const hits = [...new Set([...labelsSeen, ...headingsSeen].filter((l) => englishIn(l, id, g.locale).length).map((l) => `"${l.slice(0, 70)}" (${englishIn(l, id, g.locale).join(', ')})`))];
          set('no_english_on_tr', hits.length === 0 ? 'PASS' : 'FAIL', hits.length ? hits.slice(0, 6).join('; ') : `${labelsSeen.size} labels read, no English word${EN_ON_TR_EXCEPTIONS.some((e) => e.screen === id && e.locale === g.locale) ? `; excepted: ${EN_ON_TR_EXCEPTIONS.filter((e) => e.screen === id && e.locale === g.locale).map((e) => `${e.text} (${e.reason})`).join('; ')}` : ''}${SYNTHETIC_FILE_TEXT[id] ? `; not counted: the synthetic file's own name, header and cells (${SYNTHETIC_FILE_TEXT[id].length} strings, whole tokens), shown as the file wrote them` : ''}`);
        }
      }
      // The how-to (U041): its tasks carry no numbers in front of them.
      if (mode === 'release' && reached && id === 'Learn: how-to') {
        const heads = [...headingsSeen].filter((h) => h !== T.howTo);
        const numbered = [...headingsSeen, ...labelsSeen].filter((l) => /^\d{1,2}([.)]|\s|$)/.test(l));
        set('howto_no_numbers', heads.length >= 6 && numbered.length === 0 ? 'PASS' : 'FAIL', `${heads.length} task headings; numbered: ${numbered.length ? numbered.slice(0, 4).map((l) => `"${l.slice(0, 40)}"`).join(', ') : 'none'}`);
      }
      // The Timeline switch (U041): its help line is read out with it.
      if (mode === 'release' && reached && id === 'Timeline: show deleted') {
        const sw = [...seen.values()].filter((n) => n.role === 'switch' || n.role === 'checkbox' || n.tappable).find((n) => n.name.includes(T.showHidden));
        set('switch_help_read_with_switch', sw && sw.name.includes(T.showHiddenHelp) ? 'PASS' : 'FAIL', sw ? `switch "${sw.name.slice(0, 120)}" ${sw.w}x${sw.h}` : 'no switch named with the title');
      }
      // The app lock in a development build: the reason is shown and every
      // lock control is disabled (none looks usable).
      if (mode === 'release' && reached && id === 'Settings: app lock') {
        const reason = lockReasonSeen ? 1 : 0;
        const ctl = [...seen.values()].filter((n) => T.lockControls.test(n.name));
        const enabled = ctl.filter((n) => !n.disabled);
        set('lock_state_clear', reason > 0 && ctl.length >= 2 && enabled.length === 0 ? 'PASS' : 'FAIL',
          `reason shown: ${reason > 0}; ${ctl.length} lock controls, ${enabled.length} enabled${enabled.length ? ` (${enabled.map((n) => n.name.slice(0, 30)).join(', ')})` : ''}`);
      }
      // Settings -> About Human OS (U032/Q003): both section titles are
      // standalone headings, not merged with their card bodies.
      if (mode === 'release' && reached && id === 'Settings: about') {
        const hasBuild = headingsSeen.has(T.aboutBuild);
        const hasCaps = headingsSeen.has(T.aboutCaps);
        set('about_sections_clear', hasBuild && hasCaps ? 'PASS' : 'FAIL',
          `headings "${T.aboutBuild}": ${hasBuild}, "${T.aboutCaps}": ${hasCaps}`);
      }
      // U046: Derived's titles are plain names; a machine ID is never a
      // heading, and under "Technical details" the ID is its own node, read
      // whole and on one line: at most 24 px tall per 1× of text (a line of
      // bodySmall is about 17 px, 33 at 2×).
      if (mode === 'release' && reached && id === 'Derived: technical details') {
        const idHeads = [...headingsSeen].filter((h) => /DERIVED-|MP-CORE/.test(h.replace(/\u2060/g, '')));
        const missing = V.plainNames.filter((n) => !headingsSeen.has(n));
        set('derived_plain_titles', idHeads.length === 0 && missing.length === 0 ? 'PASS' : 'FAIL',
          `plain titles ${V.plainNames.map((n) => `"${n}"`).join(', ')}${missing.length ? `; missing: ${missing.join(', ')}` : ''}; headings with a machine ID: ${idHeads.length ? idHeads.map((h) => `"${h.slice(0, 50)}"`).join(', ') : 'none'}`);
        await reveal(ex.target(), x);
        const b = await ex.target().boundingBox({ timeout: 2_000 }).catch(() => null);
        const lineMax = 24 * (g.fontSize ? 2 : 1);
        // U046 follow-up: the node must also be read as the ID itself,
        // without word joiners (its accessible name, or its text as the
        // semantics tree puts it in the page), not only drawn whole.
        const byName = await page.getByLabel(V.modelId, { exact: true }).count();
        const byText = await page.getByText(V.modelId, { exact: true }).count();
        const readWhole = byName + byText > 0;
        set('machine_id_whole', readWhole && b && b.height <= lineMax && b.x >= 0 && b.x + b.width <= vp.width + 0.5 ? 'PASS' : 'FAIL',
          `${b ? `"${V.modelId}" box ${Math.round(b.x)},${Math.round(b.y)} ${Math.round(b.width)}x${Math.round(b.height)}, one line: at most ${lineMax} px tall` : 'not found under Technical details'}; read without word joiners: ${readWhole ? `yes (${byName} by name, ${byText} by text)` : 'no node named or reading exactly the ID'}`);
      }
      // U046: the body guide's parts are text, not controls.
      if (mode === 'release' && reached && id === 'Learn: body guide parts') {
        const shown = V.heartParts.filter((p) => labelsSeen.has(p));
        const controls = [...seen.values()].filter((n) => V.heartParts.includes(n.name));
        set('parts_not_buttons', shown.length === V.heartParts.length && controls.length === 0 ? 'PASS' : 'FAIL',
          `${shown.length} of ${V.heartParts.length} parts read as text; as a control: ${controls.length ? controls.map((n) => `"${n.name}" ${n.role}`).join(', ') : 'none'}`);
      }
      // U046: Genetics and Plant chemicals sit in the reading column.
      if (mode === 'release' && reached && (id === 'Genetics' || id === 'Plant chemicals')) {
        const side = vp.width > 840 ? (vp.width - 840) / 2 : 0;
        const b = introBox;
        set('reading_column', b && Math.abs(b.x - (side + 16)) <= 2 && b.x + b.width <= vp.width - side - 16 + 2 ? 'PASS' : 'FAIL',
          b ? `intro ${Math.round(b.x)},${Math.round(b.y)} ${Math.round(b.width)}x${Math.round(b.height)}; column ${side + 16}..${vp.width - side - 16}` : 'intro not found');
      }
      // U046: a version the build was not given is said in the page's
      // language (the matrix builds pass no APP_VERSION).
      if (mode === 'release' && reached && id === 'About: version') {
        const all = [...labelsSeen];
        const foreign = g.locale === 'tr-TR' ? all.filter((l) => /\bunknown\b/i.test(l)) : [];
        set('version_localised', all.includes(V.notGiven) && foreign.length === 0 ? 'PASS' : 'FAIL',
          `"${V.notGiven}" shown: ${all.includes(V.notGiven)}${g.locale === 'tr-TR' ? `; "unknown": ${foreign.length ? foreign.map((l) => `"${l.slice(0, 40)}"`).join(', ') : 'none'}` : ''}`);
      }
      // U046: with a palette chosen, "Light or dark" says what it controls.
      // Q010: the same for each palette other than Standard.
      if (mode === 'release' && reached && (id === 'Settings: theme under palette' || ex?.themeNote)) {
        const re = ex?.themeNote ?? V.themeNote;
        const note = [...labelsSeen].find((l) => re.test(l));
        set('theme_note_shown', note && paletteChosen === 'true' ? 'PASS' : 'FAIL',
          `${ex?.palette ?? 'Matrix'} chosen: ${paletteChosen}; note: ${note ? `"${note.slice(0, 80)}…"` : 'missing'}`);
      }
      // Q010 (b): a disclosure button reads as closed before the cell's tap
      // and as open after it (aria-expanded false → true, read back from
      // the page).
      if (mode === 'release' && ex?.disclosure) {
        const st = disclosure?.states ?? [];
        const ok = st.length >= 2 && st[st.length - 2] === 'false' && st[st.length - 1] === 'true';
        set('expanded_state_read', ok ? 'PASS' : 'FAIL', disclosure
          ? `"${disclosure.name}": aria-expanded ${st.map((v) => (v == null ? 'absent' : v)).join(' → ')} (${disclosure.taps} tap${disclosure.taps === 1 ? '' : 's'} by the cell)`
          : 'the disclosure button was not reached');
      }
      // Q010 (c): the synthetic file was read and the page says what it
      // holds, in the page's language.
      if (mode === 'release' && id === 'Genetics: synthetic file') {
        const all = [...labelsSeen];
        const want = [Q.geneticsLoaded, Q.geneticsTotal, Q.geneticsNoCall];
        const missing = want.filter((w) => !all.some((l) => l === w || l.startsWith(`${w}\n`) || l.includes(w)));
        set('synthetic_file_loaded', reached && missing.length === 0 ? 'PASS' : 'FAIL',
          `synthetic ${SYNTHETIC_GENOME_NAME} (${SYNTHETIC_GENOME_COUNTS.total} rows, ${SYNTHETIC_GENOME_COUNTS.noCall} no call) given to the file chooser; ${missing.length ? `missing: ${missing.map((m) => `"${m}"`).join(', ')}` : `read: ${want.map((w) => `"${w}"`).join(', ')}`}`);
      }
      if (mode === 'release' && id === 'Plant chemicals: synthetic file') {
        const all = [...labelsSeen];
        const want = [Q.phytoLoaded, ...SYNTHETIC_PHYTO_ROWS.slice(1).map((r) => r[0]), ...Q.phytoGloss];
        const missing = want.filter((w) => !all.some((l) => l.includes(w)));
        set('synthetic_file_loaded', reached && missing.length === 0 ? 'PASS' : 'FAIL',
          `synthetic ${SYNTHETIC_PHYTO_NAME} (${SYNTHETIC_PHYTO_ROWS.length - 1} rows) given to the file chooser; ${missing.length ? `missing: ${missing.map((m) => `"${m}"`).join(', ')}` : `read: the row count, the ${SYNTHETIC_PHYTO_ROWS.length - 1} chemicals and the dose terms in words (${Q.phytoGloss.map((w) => `"${w}"`).join(', ')})`}`);
      }
      // Q012: the ClinVar summary was read against the first file: the
      // counts line and a card for each of its three matching entries (the
      // rsID with its gene, ClinVar's label), and none for the rows that
      // match only the second file or neither.
      if (mode === 'release' && id === 'Genetics: ClinVar loaded') {
        const all = [...labelsSeen].map(noJoin);
        const countsText = C.counts(SYNTHETIC_CLINVAR_LINES, SYNTHETIC_CLINVAR_FIRST.length);
        const countsSeen = all.some((l) => l.includes(countsText));
        const cards = SYNTHETIC_CLINVAR_FIRST.filter(([rs, gene, sig]) => all.some((l) => l.includes(`${rs} · ${gene}`) && l.includes(`${C.sig}${sig}`)));
        const others = SYNTHETIC_CLINVAR_ROWS.filter((r) => r[8] !== 1 && all.some((l) => l.includes(r[1])));
        set('clinvar_loaded', reached && countsSeen && cards.length === SYNTHETIC_CLINVAR_FIRST.length && others.length === 0 ? 'PASS' : 'FAIL',
          `synthetic ${SYNTHETIC_GENOME_NAME}, then ${SYNTHETIC_CLINVAR_NAME} (${SYNTHETIC_CLINVAR_ROWS.length} rows) given to the file choosers; "${countsText}" ${countsSeen ? 'read' : 'MISSING'}; cards: ${cards.length} of ${SYNTHETIC_CLINVAR_FIRST.length} (${SYNTHETIC_CLINVAR_FIRST.map((r) => r[0]).join(', ')})${others.length ? `; entries for other files shown: ${others.map((r) => r[0]).join(', ')}` : '; none for the rows matching only the second file or neither'}`);
      }
      // Q012: after the second file, nothing of the first file's ClinVar
      // read is shown (no counts line, no card, no ClinVar label, none of
      // its genes or rsIDs) and the second file is not matched silently
      // (its own ClinVar row stays unshown until ClinVar is loaded again);
      // the note is read whole and lies inside the window and the reading
      // column once brought into view.
      if (mode === 'release' && id === 'Genetics: second file after ClinVar') {
        const all = [...labelsSeen, ...headingsSeen].map(noJoin);
        const loaded2 = all.some((l) => l.includes(C.loaded2));
        const stalePat = [C.countsRe, ...SYNTHETIC_CLINVAR_ROWS.map((r) => new RegExp(esc(r[1]))), ...SYNTHETIC_GENOME_ROWS.map((r) => new RegExp(`${esc(r[0])}(?!\\d)`)), new RegExp(esc(C.sig))];
        const stale = all.filter((l) => stalePat.some((re) => re.test(l)));
        set('no_stale_clinvar', reached && loaded2 && stale.length === 0 ? 'PASS' : 'FAIL',
          `second synthetic file ${SYNTHETIC_GENOME2_NAME} (${SYNTHETIC_GENOME2_ROWS.length} rows, no rsID shared) ${loaded2 ? 'read' : 'NOT read'}; ClinVar counts, cards, labels, genes or first-file rsIDs shown: ${stale.length ? stale.slice(0, 4).map((l) => `"${l.slice(0, 70)}"`).join(', ') : 'none'}`);
        const whole = all.some((l) => l === C.cleared);
        await reveal(ex.target(), x);
        const b = await ex.target().boundingBox({ timeout: 2_000 }).catch(() => null);
        const side = vp.width > 840 ? (vp.width - 840) / 2 : 0;
        const inWindow = !!b && b.x >= 0 && b.x + b.width <= vp.width + 0.5 && b.y >= 56 && b.y + b.height <= vp.height + 4;
        const inColumn = !!b && b.x >= side + 16 - 2 && b.x + b.width <= vp.width - side - 16 + 2;
        cell.noteBox = b;
        set('clinvar_note_whole', reached && whole && inWindow && inColumn ? 'PASS' : 'FAIL',
          `note read ${whole ? 'whole' : 'NOT whole'} ("${C.cleared.slice(0, 40)}…"); ${b ? `box ${Math.round(b.x)},${Math.round(b.y)} ${Math.round(b.width)}x${Math.round(b.height)} (bottom ${(b.y + b.height).toFixed(1)}) in ${vp.width}x${vp.height}, column ${side + 16}..${vp.width - side - 16}` : 'not found'}${inWindow ? '' : '; NOT inside the window'}${inColumn ? '' : '; NOT inside the column'} (whether words are broken is judged by eye)`);
      }
      // Q010 (c): right after the file is read, the line naming it is in the
      // window (the person sees what was read without searching for it).
      if (mode === 'release' && ex?.synthetic) {
        if (loadedView?.shot) cell.screenshotAfterLoad = loadedView.shot;
        const lb = loadedView?.box;
        set('loaded_line_in_view', loadedView?.inView ? 'PASS' : 'FAIL', !loadedView ? 'the file was not given'
          : lb ? `"${ex.label}" box ${Math.round(lb.x)},${Math.round(lb.y)} ${Math.round(lb.width)}x${Math.round(lb.height)} (bottom ${(lb.y + lb.height).toFixed(1)}) 1.5 s after the file was read${loadedView.inView ? '' : ` (NOT in the window; ${loadedView.shot})`}`
            : `"${ex.label}" not in the page's semantics 1.5 s after the file was read (scrolled out of the window; ${loadedView.shot ?? 'no screenshot'})`);
      }
      // Q010 (c): Derived with numbers: both numbers worked out from the
      // synthetic values, each said with "worked out, not measured", the
      // records used named with their values, and no word that sorts or
      // judges the number (normal, overweight, healthy, risk …).
      if (mode === 'release' && id === 'Derived: with numbers') {
        const all = [...labelsSeen, ...headingsSeen];
        const spoken = Q.derivedSpoken.filter((w) => all.includes(w));
        const used = Q.derivedUsed.filter((re) => all.some((l) => re.test(l)));
        const judging = all.filter((l) => Q.judging.test(l));
        set('derived_numbers_shown', reached && spoken.length === Q.derivedSpoken.length && used.length === Q.derivedUsed.length && judging.length === 0 ? 'PASS' : 'FAIL',
          `synthetic ${SYNTHETIC_BODY.weight} kg, ${SYNTHETIC_BODY.height} cm, waist ${SYNTHETIC_BODY.waist} cm typed in; numbers read: ${spoken.length} of ${Q.derivedSpoken.length}${spoken.length < Q.derivedSpoken.length ? ` (missing: ${Q.derivedSpoken.filter((w) => !spoken.includes(w)).map((w) => `"${w}"`).join(', ')})` : ` (${spoken.map((w) => `"${w}"`).join(', ')})`}; records used named: ${used.length} of ${Q.derivedUsed.length}; judging words: ${judging.length ? judging.slice(0, 3).map((l) => `"${l.slice(0, 60)}"`).join(', ') : 'none'}`);
      }
      // Q011: the import guide is read whole: every paragraph, rule, the
      // example and each kind's line, from its first words to its last.
      if (mode === 'release' && id === 'Import: guide') {
        const all = [...labelsSeen, ...headingsSeen].map(noJoin);
        const missing = I.guide.filter(([a, z, mid]) => !all.some((l) => l.startsWith(a) && l.endsWith(z) && (!mid || l.includes(mid))));
        set('guide_whole', reached && missing.length === 0 ? 'PASS' : 'FAIL',
          `${I.guide.length - missing.length} of ${I.guide.length} pieces read from start to end (intro, where it is kept, 3 headings, the columns, 8 rules, the example and its note, ${IMPORT_KINDS.length} kinds)${missing.length ? `; missing or cut: ${missing.slice(0, 5).map(([a, z]) => `"${a.slice(0, 30)}…${z.slice(-25)}"`).join(', ')}` : ''}`);
      }
      // Q011: the preview of the synthetic file: the counts, the filter
      // chips and the confirm button; each line's outcome read back from
      // its row (the reason in the page's language); the long line
      // shortened; and the rows drawn in one quiet colour whatever their
      // outcome (read from the screenshot of each row).
      if (mode === 'release' && reached && id === 'Import: preview') {
        const all = [...labelsSeen].map(noJoin);
        const want = [I.fileLine, I.counts, ...I.chips, I.confirm];
        const missing = want.filter((w) => !all.some((l) => l.includes(w)));
        set('preview_counts', missing.length === 0 ? 'PASS' : 'FAIL',
          `${SYNTHETIC_IMPORT_NAME}: ${SYNTHETIC_IMPORT_ROWS.length} lines after the header; ${missing.length ? `missing: ${missing.map((m) => `"${m}"`).join(', ')}` : `read: ${want.map((w) => `"${w}"`).join(', ')}`}`);
        const rows = [];
        for (const [i, [text, outcome]] of SYNTHETIC_IMPORT_ROWS.entries()) {
          const n = i + 2;
          const loc = nameLoc(new RegExp(`^${esc(I.line)} ${n}(?!\\d)`));
          const inView = await reveal(loc, x);
          const name = noJoin(await nameIn(loc));
          const b = await loc.boundingBox({ timeout: 1_000 }).catch(() => null);
          const status = outcome === 'add' ? I.willAdd : `${I.skipped}${I.reasons[outcome]}`;
          const ok = !!name && name.includes(status) && (outcome !== 'add' || !name.includes(I.skipped));
          const ink = inView && b ? await inkStats(page, b, vp) : null;
          rows.push({ n, outcome, ok, name: name?.slice(0, 400) ?? null, box: b && { x: Math.round(b.x), y: Math.round(b.y), w: Math.round(b.width), h: Math.round(b.height) }, ink, long: text === SYNTHETIC_IMPORT_LONG });
        }
        cell.importRows = rows;
        const bad = rows.filter((r) => !r.ok);
        set('skip_reasons_read', bad.length === 0 ? 'PASS' : 'FAIL',
          `${rows.length - bad.length} of ${rows.length} lines read back with their outcome (${SYNTHETIC_IMPORT_COUNTS.add} "${I.willAdd}", ${SYNTHETIC_IMPORT_COUNTS.skip} "${I.skipped}…", one per reason)${bad.length ? `; wrong or missing: ${bad.slice(0, 4).map((r) => `line ${r.n} (${r.outcome}): ${r.name ? `"${r.name.slice(0, 90)}"` : 'not found'}`).join('; ')}` : ''}`);
        const lr = rows.find((r) => r.long);
        const clipped = !!lr?.name && lr.name.includes(`"${SYNTHETIC_IMPORT_SHOWN_LONG}"`) && !lr.name.includes(SYNTHETIC_IMPORT_LONG.slice(0, 121));
        set('long_line_clipped', clipped && lr.box && lr.box.x >= 0 && lr.box.x + lr.box.w <= vp.width + 0.5 ? 'PASS' : 'FAIL',
          lr ? `line ${lr.n} (${SYNTHETIC_IMPORT_LONG.length} characters) shown as its first 120 and "…": ${clipped}; row box ${lr.box ? `${lr.box.x},${lr.box.y} ${lr.box.w}x${lr.box.h}` : 'not found'} in ${vp.width} px` : 'long line not found');
        // One quiet colour whatever the outcome (D-057): every row's icon
        // and outcome words have the same colour, added or skipped (within
        // 3 per channel); on the Standard palette no row has more than 2 %
        // vivid ink.
        const measured = rows.filter((r) => r.ink?.icon && r.ink?.words);
        const near = (p, q) => [0, 2, 4].every((k) => Math.abs(parseInt(p.slice(k, k + 2), 16) - parseInt(q.slice(k, k + 2), 16)) <= 3);
        const ref = measured[0]?.ink;
        const odd = measured.filter((r) => !near(r.ink.icon, ref.icon) || !near(r.ink.words, ref.words));
        const colours = (out) => [...new Set(measured.filter((r) => (r.outcome === 'add') === out).map((r) => `icon #${r.ink.icon}, words #${r.ink.words}`))].join('; ');
        const vivid = g.palette ? [] : rows.filter((r) => r.ink && r.ink.vivid > 0.02);
        // U051 (Q014 R-3): an icon whose ink runs on into its words is
        // reported; the words' colour is then not its own.
        const touching = rows.filter((r) => r.ink?.iconTouchesText);
        set('no_judging_colour', measured.length === rows.length && odd.length === 0 && vivid.length === 0 && touching.length === 0 ? 'PASS' : 'FAIL',
          `${measured.length} of ${rows.length} rows measured on screen; added: ${colours(true) || 'none'}; skipped: ${colours(false) || 'none'}${odd.length ? `; different from line ${measured[0].n}: ${odd.map((r) => `line ${r.n}`).join(', ')}` : ''}${g.palette ? ` (${g.palette} palette: vivid ink not judged)` : `; rows with vivid ink over 2 %: ${vivid.length ? vivid.map((r) => `line ${r.n} ${Math.round(r.ink.vivid * 100)} %`).join(', ') : 'none'}`}${touching.length ? `; the icon runs on into its words past ${ICON_END_MAX} px: ${touching.map((r) => `line ${r.n}`).join(', ')}` : ''}`);
      }
      // Q011: Cancel writes nothing (the development log is the same
      // string before the file was chosen and after Cancel) and says so in
      // view, back on the guide.
      if (mode === 'release' && id === 'Import: cancel') {
        const before = imp.storeBeforeChoose;
        const after = imp.storeAfterCancel;
        const same = before != null && after != null && before === after;
        const chooseBack = !!imp.chooseBack;
        set('cancel_writes_nothing', reached && same && imp.noticeView?.inView && chooseBack ? 'PASS' : 'FAIL',
          `log before the file was chosen ${before?.length ?? 'unread'} characters, after Cancel ${after?.length ?? 'unread'} (${same ? 'identical' : 'CHANGED'}); "${I.nothingSaved}" ${imp.noticeView?.box ? `at ${Math.round(imp.noticeView.box.y)}..${Math.round(imp.noticeView.box.y + imp.noticeView.box.height)}${imp.noticeView.inView ? ' (in view)' : ' (NOT in view)'}` : 'not found'}; "${I.choose}" offered again: ${chooseBack}`);
      }
      // Q011: after the confirm, the summary and where the records went;
      // the log gained one line per added measurement, each imported with
      // the file's name and the format.
      if (mode === 'release' && id === 'Import: summary') {
        const all = [...labelsSeen].map(noJoin);
        const want = [I.summary, I.summaryWhere, I.openTimeline];
        const missing = want.filter((w) => !all.some((l) => l.includes(w)));
        const before = imp.storeBeforeSave ?? '';
        const after = imp.storeAfterSave ?? '';
        const grew = after.startsWith(before);
        const lines = grew ? after.slice(before.length).split('\n').filter(Boolean) : [];
        const imported = lines.filter((l) => l.includes('"imported"') && l.includes(SYNTHETIC_IMPORT_NAME) && l.includes('hhos-measurements-csv-1'));
        set('summary_shown', reached && missing.length === 0 && grew && imported.length === SYNTHETIC_IMPORT_COUNTS.add ? 'PASS' : 'FAIL',
          `${missing.length ? `missing: ${missing.map((m) => `"${m.slice(0, 60)}"`).join(', ')}` : `read: ${want.map((w) => `"${w.slice(0, 60)}"`).join(', ')}`}; log ${grew ? `grew by ${lines.length} lines, ${imported.length} of them imported records naming ${SYNTHETIC_IMPORT_NAME} and hhos-measurements-csv-1 (want ${SYNTHETIC_IMPORT_COUNTS.add})` : 'did NOT grow by appending'}`);
      }
      // Q011: the imported weight on the Timeline: its details name the
      // file it came from, under "Imported".
      if (mode === 'release' && id === 'Timeline: imported record') {
        const all = [...labelsSeen].map(noJoin);
        const from = all.find((l) => l.includes(I.fromFile));
        const imported = all.find((l) => l.endsWith(` · ${I.imported}`));
        set('provenance_line_shown', reached && !!from && !!imported ? 'PASS' : 'FAIL',
          `"${I.fromFile}": ${from ? 'shown' : 'missing'}; "${I.imported}": ${imported ? `shown ("${imported.slice(0, 60)}")` : 'missing'}`);
      }
      // Q013: the times file's preview. Every row read back (what the line
      // holds and its outcome in the page's language); the two zone notes
      // read whole in their rows; each row brought into view lies inside the
      // window's width and the reading column, and wholly inside the window
      // when it is shorter than the space below the top bar.
      if (mode === 'release' && id === 'Import: times and zones') {
        const side = vp.width > 840 ? (vp.width - 840) / 2 : 0;
        const rows = [];
        for (const [i, row] of TIMES_ROWS.entries()) {
          const n = i + 2;
          const loc = rowLoc(n);
          const { box: b, top, whole: inView, taller } = await showRow(loc, x);
          const name = noJoin(await nameIn(loc));
          // The row whose zone differs is kept as a screenshot, whole.
          if (row[2] === 'differs') {
            cell.screenshotRow = `${g.variant}_${g.vp}_${g.locale}_Import-zone-row.png`;
            await page.screenshot({ path: join(out, cell.screenshotRow) }).catch(() => {});
          }
          const what = timesWhat(row, g.locale);
          const status = row[1] === 'add' ? I.willAdd : `${I.skipped}${T13.reasons[row[1]]}`;
          const note = row[2] ? T13[row[2]] : null;
          const otherNote = [T13.same, T13.differs].filter((t) => t !== note);
          const read = !!name && name.includes(what) && name.includes(status) && (!note || name.includes(note)) && otherNote.every((t) => !name.includes(t));
          const inX = !!b && b.x >= side + 16 - 2 && b.x + b.width <= vp.width - side - 16 + 2 && b.x + b.width <= vp.width + 0.5;
          const inY = inView || taller;
          rows.push({ n, outcome: row[1], note: row[2], read, inX, inY, taller, barBottom: top, name: name?.slice(0, 500) ?? null, box: b && { x: Math.round(b.x), y: Math.round(b.y), w: Math.round(b.width), h: Math.round(b.height) } });
        }
        cell.timesRows = rows;
        const all = [...labelsSeen].map(noJoin);
        const countsSeen = all.some((l) => l.includes(T13.counts));
        const bad = rows.filter((r) => !r.read);
        set('times_rows_read', reached && countsSeen && bad.length === 0 ? 'PASS' : 'FAIL',
          `${SYNTHETIC_TIMES_NAME}: "${T13.counts}" ${countsSeen ? 'read' : 'MISSING'}; ${rows.length - bad.length} of ${rows.length} rows read back with what the line holds and its outcome (seconds, ISO with Z, ISO with +03:00, a fraction, +15:00, 24:00, the garbled line)${bad.length ? `; wrong or missing: ${bad.map((r) => `line ${r.n} (${r.outcome}): ${r.name ? `"${r.name.slice(0, 120)}"` : 'not found'}`).join('; ')}` : ''}`);
        const noted = rows.filter((r) => r.note);
        const outside = rows.filter((r) => !r.inX || !r.inY);
        set('zone_note_whole', reached && noted.length === 2 && noted.every((r) => r.read && r.inX && r.inY) ? 'PASS' : 'FAIL',
          `${noted.map((r) => `line ${r.n} (${r.note === 'same' ? 'same zone' : 'UTC+03:00 against the browser\'s UTC'}): note ${r.read ? 'read whole' : 'NOT read whole'}, row ${r.inY ? (r.taller ? 'taller than the space, top in view' : 'wholly in view') : 'NOT in view'}, box ${r.box ? `${r.box.x},${r.box.y} ${r.box.w}x${r.box.h}` : 'not found'}`).join('; ')} in ${vp.width}x${vp.height}, column ${side + 16}..${vp.width - side - 16} (whether words are broken is judged by eye)`);
        set('times_rows_in_window', reached && outside.length === 0 ? 'PASS' : 'FAIL',
          `${rows.length - outside.length} of ${rows.length} rows inside the window's width and the reading column, and wholly in view below the top bar (its bottom at ${rows[0]?.barBottom ?? '?'} px) when they fit${outside.length ? `; outside: ${outside.map((r) => `line ${r.n} ${r.box ? `${r.box.x},${r.box.y} ${r.box.w}x${r.box.h}` : 'not found'}`).join('; ')}` : ''}`);
      }
      // Q013: the garbled line is shown whole (its 120 characters, quoted:
      // not shortened, as it is not over 120) inside the window's width, and
      // drawn at the person's text size: the rows of ink of its lines are as
      // tall as the first line of the row's own outcome words (plain body
      // text at the person's size), at least 0.85 of it. A line drawn
      // smaller to fit (WholeWordText) would be far below that.
      if (mode === 'release' && id === 'Import: garbled line') {
        const loc = rowLoc(TIMES_GARBLED_LINE);
        const { box: b, whole: rowWhole, taller } = await showRow(loc, x);
        const name = noJoin(await nameIn(loc));
        cell.screenshotRow = `${g.variant}_${g.vp}_${g.locale}_Import-garbled-row.png`;
        await page.screenshot({ path: join(out, cell.screenshotRow) }).catch(() => {});
        const side = vp.width > 840 ? (vp.width - 840) / 2 : 0;
        const whole = !!name && name.includes(`"${GARBLED}"`) && name.includes(`${I.skipped}${T13.reasons.columns}`);
        const inX = !!b && b.x >= side + 16 - 2 && b.x + b.width <= vp.width - side - 16 + 2 && b.x + b.width <= vp.width + 0.5;
        set('garbled_row_whole', reached && whole && inX ? 'PASS' : 'FAIL',
          `line ${TIMES_GARBLED_LINE}: the ${GARBLED.length} characters ${whole ? 'read whole, quoted, with its reason' : 'NOT read whole'}; row box ${b ? `${Math.round(b.x)},${Math.round(b.y)} ${Math.round(b.width)}x${Math.round(b.height)}` : 'not found'} in ${vp.width} px, column ${side + 16}..${vp.width - side - 16}`);
        // Measured from the row's top down to the window's bottom: the
        // outcome icon must be in view (at 2× the whole row may be taller
        // than the space below the bar).
        const bands = b && (rowWhole || taller) ? await rowBands(page, b, vp) : null;
        cell.garbledRowInView = { whole: rowWhole, taller };
        cell.garbledBands = bands;
        const ratio = bands?.what?.length >= 2 && bands.status ? bands.whatMedian / bands.status : null;
        set('garbled_keeps_text_size', reached && ratio != null && ratio >= 0.85 && !bands.iconTouchesText ? 'PASS' : 'FAIL',
          bands ? `${rowWhole ? 'row wholly in view' : 'row taller than the space below the bar, measured from its top'}; ${bands.what.length} lines of the garbled text, ink ${bands.what.join(', ')} px tall (median ${bands.whatMedian}); the outcome's first line ${bands.status ?? 'not found'} px${ratio != null ? ` (×${ratio.toFixed(2)})` : ''}${bands.iconTouchesText ? `; the outcome icon runs on into its words past ${ICON_END_MAX} px` : ''}` : 'row not wholly in the window, not measured');
      }
      // Q013: a ClinVar summary cut short: the reason read whole (exactly
      // the page's text) inside the window and the reading column; no count
      // or card from the cut file (no "Reading…" line left, no counts line
      // other than the complete summary's); after a complete summary, its
      // counts line and its three cards are still shown (D-058: an earlier
      // complete result stays, as with every refusal).
      if (mode === 'release' && Q013_GEN_IDS.includes(id)) {
        const all = [...labelsSeen, ...headingsSeen].map(noJoin);
        const reason = ex.label;
        const whole = all.some((l) => l === reason);
        await reveal(ex.target(), x);
        const b = await ex.target().boundingBox({ timeout: 2_000 }).catch(() => null);
        const side = vp.width > 840 ? (vp.width - 840) / 2 : 0;
        const inWindow = !!b && b.x >= 0 && b.x + b.width <= vp.width + 0.5 && b.y >= 56 && b.y + b.height <= vp.height + 4;
        const inColumn = !!b && b.x >= side + 16 - 2 && b.x + b.width <= vp.width - side - 16 + 2;
        cell.reasonBox = b;
        const file = id === 'Genetics: cut .gz after ClinVar' ? `${SYNTHETIC_CLINVAR_CUT_GZ_NAME} (${SYNTHETIC_CLINVAR_CUT_GZ.length} of ${SYNTHETIC_CLINVAR_GZ.length} bytes)` : `${SYNTHETIC_CLINVAR_CUT_TXT_NAME} (cut inside its third row)`;
        set('cut_reason_whole', reached && whole && inWindow && inColumn ? 'PASS' : 'FAIL',
          `${file}: reason${id === 'Genetics: cut .gz after ClinVar' ? ' (web build: every .gz is refused before reading, GZ_HERE)' : ' (INCOMPLETE)'} read ${whole ? 'whole' : 'NOT whole'} ("${reason.slice(0, 50)}…"); ${b ? `box ${Math.round(b.x)},${Math.round(b.y)} ${Math.round(b.width)}x${Math.round(b.height)} (bottom ${(b.y + b.height).toFixed(1)}) in ${vp.width}x${vp.height}, column ${side + 16}..${vp.width - side - 16}` : 'not found'}${inWindow ? '' : '; NOT inside the window'}${inColumn ? '' : '; NOT inside the column'} (whether words are broken is judged by eye)`);
        // Every counts sentence on the page, also inside a parent node's
        // joined text, is read on its own: each must be the complete one.
        const countsAny = new RegExp(esc(C.counts('\u0001', '\u0002')).replace('\u0001', '\\d[\\d.,]*').replace('\u0002', '\\d[\\d.,]*'), 'g');
        const countLines = [...new Set(all.flatMap((l) => l.match(countsAny) ?? []))];
        const partial = countLines.filter((l) => l !== completeCounts);
        const reading = all.filter((l) => G13.reading.test(l));
        const cards = SYNTHETIC_CLINVAR_FIRST.filter(([rs, gene, sig]) => all.some((l) => l.includes(`${rs} · ${gene}`) && l.includes(`${C.sig}${sig}`)));
        const anyCard = all.filter((l) => l.includes(C.sig));
        const after = id !== 'Genetics: cut ClinVar, none before';
        const keptNote = all.some((l) => l === G13.earlierKept);
        set('no_partial_counts', reached && partial.length === 0 && reading.length === 0 && (after || (countLines.length === 0 && anyCard.length === 0 && !keptNote)) ? 'PASS' : 'FAIL',
          `counts lines seen: ${countLines.length ? countLines.map((l) => `"${l.slice(0, 80)}"`).join(', ') : 'none'}${partial.length ? ` (NOT the complete summary's: ${partial.length})` : ''}; "Reading…" lines: ${reading.length}; ${after ? `cards: ${cards.length} (the complete summary's)` : `ClinVar cards: ${anyCard.length}; note on an earlier file: ${keptNote ? 'SHOWN (there is none)' : 'not shown'}`}`);
        if (after) {
          const kept = countLines.length === 1 && countLines[0] === completeCounts && cards.length === SYNTHETIC_CLINVAR_FIRST.length;
          set('earlier_result_kept', reached && q13.picked[SYNTHETIC_CLINVAR_NAME] && kept && keptNote ? 'PASS' : 'FAIL',
            `complete ${SYNTHETIC_CLINVAR_NAME} loaded first: ${!!q13.picked[SYNTHETIC_CLINVAR_NAME]}; after the cut file, "${completeCounts}" ${countLines.includes(completeCounts) ? 'still shown' : 'MISSING'}; cards ${cards.length} of ${SYNTHETIC_CLINVAR_FIRST.length} (${SYNTHETIC_CLINVAR_FIRST.map((r) => r[0]).join(', ')}); "${G13.earlierKept}" ${keptNote ? 'read whole' : 'MISSING'}`);
        }
      }
      // Q016: a save the browser's store refused. The store was full (64
      // more characters refused) when the person pressed save; the page
      // then says, in its own words, that the entry was not (or may not
      // be) saved: on a screen one of the U052 texts, on the import page
      // I003's "Nothing was saved (CODE) …" with a stable code (capitals,
      // digits and _), never a type name; the log is the same string as
      // before; the page still offers to save (the sheet open, the import's
      // Add, the plan's Pause), so nothing is shown as saved; and the line
      // is in view 1 s after the press, before the tool scrolls.
      if (mode === 'release' && Q016_IDS.includes(id)) {
        const r = q16[id];
        if (!r) {
          for (const c of ['refused_save_said', 'refused_save_writes_nothing', 'refused_save_in_view']) set(c, 'FAIL', `the cell did not reach its save${cell.navError ? `: ${cell.navError}` : ''}`);
        } else {
          cell.q016 = { fill: r.fill, freed: r.freed, view: r.view, text: r.text, storeBefore: r.storeBefore?.length ?? null, storeAfter: r.storeAfter?.length ?? null, still: r.still, screenshotAt: r.screenshotAt ?? null };
          const full = !!r.fill?.full;
          const fillWhat = full ? `store full (${r.fill.keys} synthetic filler keys; 64 more characters refused)` : `store NOT full (${r.fill?.error ?? `${r.fill?.keys ?? 0} filler keys, 64 more characters still accepted`}): the refused save was not reached`;
          let said = false;
          let what;
          if (id === 'Import: nothing saved') {
            const m = r.text?.match(/\(([^)]*)\)/);
            const code = m?.[1] ?? null;
            const stable = !!code && /^[A-Z][A-Z0-9_]+$/.test(code);
            said = stable && r.text === S16.nothingSaved(code);
            what = r.text ? `"${r.text.slice(0, 140)}${r.text.length > 140 ? '…' : ''}"; code ${code ? `"${code}"` : 'none'}${stable ? ' (a stable code)' : ' (NOT a stable code)'}; ${r.text === S16.nothingSaved(code) ? 'the whole I003 text' : 'NOT the I003 text'}` : 'no "Nothing was saved (…" line';
          } else {
            said = !!r.text && S16.failed.includes(r.text);
            what = r.text ? `"${r.text.slice(0, 140)}${r.text.length > 140 ? '…' : ''}" (${said ? 'the text for a write the store refused' : 'NOT the text for a write the store refused'})` : 'no line saying the save failed';
          }
          set('refused_save_said', reached && full && said ? 'PASS' : 'FAIL', `${fillWhat}; ${what}`);
          const same = r.storeBefore != null && r.storeAfter != null && r.storeBefore === r.storeAfter;
          set('refused_save_writes_nothing', reached && full && same && r.still === true ? 'PASS' : 'FAIL',
            `log before the save ${r.storeBefore?.length ?? 'unread'} characters, after ${r.storeAfter?.length ?? 'unread'} (${same ? 'identical' : 'CHANGED'}); still offers to save (${id === 'Import: nothing saved' ? `"${I.confirm}", no summary` : id === 'Medications: pause failed' ? `"${S16.pause}"` : 'the sheet with its Save'}): ${r.still}; filler keys removed after: ${r.freed}`);
          const v = r.view;
          set('refused_save_in_view', reached && full && v.inView ? 'PASS' : 'FAIL',
            `1 s after the press, before any scroll: ${v.box ? `box ${v.box.x},${v.box.y} ${v.box.w}x${v.box.h} (bottom ${v.box.y + v.box.h})` : 'not found'}; whole line ${v.wholeHeight ?? '?'} px tall; space ${v.top}..${v.limit} (${v.limitIs})${v.inView ? '' : `; NOT wholly in view${r.screenshotAt ? ` (${r.screenshotAt})` : ''}`}`);
        }
      }
      // Q017: the Q016 checks for every Q017 cell that presses a save, with
      // the words its state must say: the store's refusal ("Not saved: …
      // Nothing was written"), the unknown outcome of a read that failed
      // (SAVE_FAILED, "may not be saved"), an error about what was typed,
      // or the Your data card's refusal of a damaged file (ending with the
      // way out). The stored log is the same before and after, the page
      // still offers the change, and the line is wholly in view 1 s after
      // the press. A line under a field (FieldRefusal, a field's error)
      // also has its field at least partly in view then, unless the line
      // alone fills the space.
      if (mode === 'release' && Q017_SAVE_IDS.includes(id)) {
        const r = q16[id];
        const w = q17want[id] ?? {};
        const names17 = ['refused_save_said', 'refused_save_writes_nothing', 'refused_save_in_view'];
        if (!r) {
          for (const c of names17) set(c, 'FAIL', `the cell did not reach its save${cell.navError ? `: ${cell.navError}` : ''}`);
        } else {
          cell.q017 = { fault: r.fault, fill: r.fill ?? null, readFault: r.readFault ?? null, chooser: r.chooser ?? null, freed: r.freed ?? null, view: r.view, fieldAsked: r.fieldAsked === true, fieldBox: r.fieldBox ?? null, text: r.text, storeBefore: r.storeBefore?.length ?? null, storeAfter: r.storeAfter?.length ?? null, still: r.still, screenshotAt: r.screenshotAt ?? null };
          let reachedState;
          let how;
          if (r.fault === 'full') { reachedState = !!r.fill?.full; how = reachedState ? `store full (${r.fill.keys} synthetic filler keys; 64 more characters refused)` : 'store NOT full: the refused save was not reached'; }
          else if (r.fault === 'read') { reachedState = r.readFault?.fired === 1; how = reachedState ? 'the browser\'s read of the app\'s key failed once (a SYNTHETIC DOMException from Storage.getItem), during the save' : `the read failure did NOT fire (${JSON.stringify(r.readFault)})`; }
          else if (r.fault === 'file') { reachedState = r.chooser === true; how = reachedState ? `the SYNTHETIC file ${SYNTHETIC_DAMAGED_NAME} (not a backup) chosen` : 'the file chooser did NOT open'; }
          else { reachedState = true; how = 'a store with room; the error is about what was typed'; }
          const want = w.want;
          const said = !!r.text && !!want && r.text === noJoin(want);
          set('refused_save_said', reached && reachedState && said ? 'PASS' : 'FAIL',
            `${how}; ${r.text ? `"${r.text.slice(0, 160)}${r.text.length > 160 ? '…' : ''}"` : 'no line'} (${said ? 'the words for this state' : `NOT the words for this state${want ? `: "${noJoin(want).slice(0, 80)}…"` : ''}`})`);
          const same = r.storeBefore != null && r.storeAfter != null && r.storeBefore === r.storeAfter;
          set('refused_save_writes_nothing', reached && reachedState && same && r.still === true ? 'PASS' : 'FAIL',
            `log before ${r.storeBefore?.length ?? 'unread'} characters, after ${r.storeAfter?.length ?? 'unread'} (${same ? 'identical' : 'CHANGED'}); still offers the change: ${r.still}${r.freed != null ? `; filler keys removed after: ${r.freed}` : ''}`);
          const v = r.view;
          const f = r.fieldBox;
          // The field: some of it between the top and the line's top. A
          // field the cell asked for whose locator found no box FAILs (Q018,
          // review R-3: it passed silently before).
          const fieldMissing = r.fieldAsked === true && !f;
          const fieldSeen = !fieldMissing && (!f || !v.box || (f.y + f.h > v.top + 4 && f.y < v.box.y) || (v.wholeHeight != null && v.wholeHeight >= v.limit - v.top - 24));
          set('refused_save_in_view', reached && reachedState && v.inView && fieldSeen ? 'PASS' : 'FAIL',
            `1 s after the press, before any scroll: ${v.box ? `box ${v.box.x},${v.box.y} ${v.box.w}x${v.box.h} (bottom ${v.box.y + v.box.h})` : 'not found'}; whole line ${v.wholeHeight ?? '?'} px tall; space ${v.top}..${v.limit} (${v.limitIs})${f ? `; its field ${f.x},${f.y} ${f.w}x${f.h}${fieldSeen ? ' (in view above it)' : ' (NOT in view)'}` : fieldMissing ? '; its field NOT found (the locator matched no box)' : ''}${v.inView ? '' : `; NOT wholly in view${r.screenshotAt ? ` (${r.screenshotAt})` : ''}`}`);
        }
      }
      // Q017: a dialog the changes touched (U055: scrollable at 2×). Its
      // title, explanation and both buttons are each one node with the
      // whole words, and its confirming button can be scrolled into the
      // window. (Where lines break is judged by eye: the web build draws
      // text on a canvas.)
      if (mode === 'release' && Q017_DIALOG_IDS.includes(id)) {
        const r = q17dialog[id];
        if (!r) set('dialog_whole', 'FAIL', `the dialog was not opened${cell.navError ? `: ${cell.navError}` : ''}`);
        else {
          cell.q017dialog = r;
          const missing = Object.entries(r.parts).filter(([, p]) => !p.found).map(([k, p]) => `${k} "${p.want.slice(0, 40)}"`);
          set('dialog_whole', reached && !missing.length && r.confirmInWindow ? 'PASS' : 'FAIL',
            `${Object.keys(r.parts).length} parts read whole${missing.length ? `; MISSING: ${missing.join(', ')}` : ''}; confirm button ${r.confirmBox ? `${r.confirmBox.x},${r.confirmBox.y} ${r.confirmBox.w}x${r.confirmBox.h}` : 'not found'}${r.confirmInWindow ? ' in the window' : ' NOT in the window'}`);
        }
      }
      // Labs -> Same test over time (F004-S4/Q003): the section heading on
      // Labs is its own heading and the chart carries its spoken summary.
      if (mode === 'release' && reached && id === 'Labs: same test over time') {
        const spoken = [...labelsSeen].find((l) => T.labGroupChartSpoken.test(l));
        set('lab_group_chart_spoken', labGroupsHeadingSeen && !!spoken ? 'PASS' : 'FAIL',
          `labs group heading: ${labGroupsHeadingSeen}; spoken chart: ${spoken ? `"${spoken.slice(0, 70)}"` : 'missing'}`);
      }
      // The restore entry opens the system file chooser; a chooser closed
      // without a file says so and changes nothing.
      if (mode === 'release' && reached && id === 'Today: restore from file') {
        try {
          await reveal(ex.target(), x);
          const [chooser] = await Promise.all([page.waitForEvent('filechooser', { timeout: 15_000 }), tap(ex.target())]);
          set('restore_chooser_opens', 'PASS', 'the browser file chooser opened');
          await chooser.setFiles([]);
          const msg = page.getByText(T.noFile, { exact: true }).or(page.getByLabel(T.noFile, { exact: true })).first();
          await msg.waitFor({ state: 'attached', timeout: 15_000 }).catch(() => {});
          // The card's status line sits above the explanation and the entry
          // (it also reports backups and exports); the app scrolls it into
          // view (Q002). Out of view fails, with a screenshot.
          // The app scrolls a new message into view after the frame that
          // shows it; measure once that has settled.
          await page.waitForTimeout(1_000);
          const mb = await msg.boundingBox({ timeout: 1_000 }).catch(() => null);
          const inView = !!mb && mb.y >= 0 && mb.y + mb.height <= vp.height;
          // What the person sees right after closing the chooser.
          if (!inView) {
            cell.screenshotAfter = cell.screenshot.replace(/\.png$/, '_after-cancel.png');
            await page.screenshot({ path: join(out, cell.screenshotAfter) }).catch(() => {});
          }
          // Flutter keeps no semantics for text scrolled out above the list,
          // so look upward from the entry in small steps.
          for (let k = 0; k < 30 && (await msg.count()) === 0; k++) {
            await page.mouse.move(x, vp.height / 2);
            await page.mouse.wheel(0, -200);
            await page.waitForTimeout(250);
          }
          const seenMsg = (await msg.count()) > 0;
          cell.restoreMessageInView = inView;
          set('restore_cancel_reported', seenMsg && inView ? 'PASS' : 'FAIL', seenMsg ? `"${T.noFile}"${inView ? ' (in view)' : ' (NOT in view after 1 s: above the entry, scrolled out; announced as a live region)'}` : 'no message after the chooser closed without a file');
        } catch (e) {
          set('restore_chooser_opens', 'FAIL', e.message.split('\n')[0]);
        }
      }
      await page.waitForTimeout(200);
      if (mode === 'release') {
        // After every reveal of the cell (the restore check above reveals
        // its entry again).
        set('not_cut_at_list_end', cutAtListEnd.length === 0 ? 'PASS' : 'FAIL', cutAtListEnd.length ? `cut at list end: ${cutAtListEnd.slice(0, 4).join('; ')}` : 'every revealed target ended at least 2 px above the bottom bar');
        set('no_page_errors', sink.pageErrors.length === 0 ? 'PASS' : 'FAIL', sink.pageErrors.slice(0, 3).join(' | '));
        set('no_console_errors', sink.consoleErrors.length === 0 ? 'PASS' : 'FAIL', sink.consoleErrors.slice(0, 3).join(' | '));
        set('no_failed_requests', sink.failedRequests.length === 0 ? 'PASS' : 'FAIL', sink.failedRequests.slice(0, 3).join(' | '));
        if (!reached) {
          for (const c of ['no_horizontal_scroll', 'controls_named', 'touch_targets']) set(c, 'NOT_TESTED', 'screen not reached');
        } else {
          set('no_horizontal_scroll', hscroll.max <= hscroll.width ? 'PASS' : 'FAIL', `scrollWidth ${hscroll.max} vs viewport ${hscroll.width}`);
          const all = [...seen.values()];
          const unnamed = all.filter((n) => NAMED_ROLES.includes(n.role) && !n.name);
          set('controls_named', unnamed.length === 0 ? 'PASS' : 'FAIL', unnamed.length ? `unnamed ${unnamed.map((n) => `${n.role} at ${n.x},${n.y} ${n.w}x${n.h}`).slice(0, 8).join('; ')}` : `${all.filter((n) => NAMED_ROLES.includes(n.role)).length} buttons/links/tabs named`);
          if (vp.touch) {
            // The modal barrier above a sheet (Flutter's "Scrim") is the
            // strip of page left above a sheet, as tall as the sheet leaves
            // it; it is not a control, and the sheet's own Cancel, drag
            // handle and the system back close it (WCAG 2.5.8 equivalent).
            const scrims = all.filter((n) => SCRIM.test(n.name));
            const small = all.filter((n) => !n.disabled && !SCRIM.test(n.name) && (n.w < MIN_TARGET || n.h < MIN_TARGET));
            cell.smallTargets = small;
            set('touch_targets', small.length === 0 ? 'PASS' : 'FAIL', small.length ? small.map((n) => `"${n.name.slice(0, 50) || '(no name)'}" ${n.role} ${n.w}x${n.h}`).slice(0, 12).join('; ') : `${all.length - scrims.length} targets >= ${MIN_TARGET}x${MIN_TARGET}${scrims.length ? ` (modal barrier not counted: ${scrims.map((n) => `${n.w}x${n.h}`).join(', ')})` : ''}`);
          } else {
            set('touch_targets', 'NOT_APPLICABLE', 'desktop pointer viewport');
          }
        }
      } else {
        // Debug pass: Flutter's own overflow and framework error reports.
        if (!reached) {
          set('no_flutter_overflow', 'NOT_TESTED', 'screen not reached in the debug build');
          set('no_flutter_exceptions', 'NOT_TESTED', 'screen not reached in the debug build');
        } else {
          set('no_flutter_overflow', sink.overflow.length === 0 ? 'PASS' : 'FAIL', [...new Set(sink.overflow)].slice(0, 5).join(' | '));
          set('no_flutter_exceptions', sink.flutterErrors.length === 0 ? 'PASS' : 'FAIL', [...new Set(sink.flutterErrors)].slice(0, 3).join(' | '));
        }
      }
    }
    await ctx.close();
    if (cacheFile) {
      const groupCells = Object.fromEntries(groupKeys.map((k) => [k, cells[k]]));
      await writeFile(cacheFile, JSON.stringify({ gitRev, buildHash, browser: browserVersion, cells: groupCells }, null, 2));
    }
    process.stdout.write(`${mode} ${g.variant} ${g.vp} ${g.locale} done\n`);
  }
  server.close();
  return cells;
}

function esc(t) { return t.replace(/[.*+?^${}()|[\]\\]/g, '\\$&'); }

const release = await runPass(releaseRoot, 'release');
const debug = debugRoot ? await runPass(debugRoot, 'debug') : null;
await browser.close();

// ---- merge and judge -----------------------------------------------------------
const cells = Object.values(release).map((c) => {
  const d = debug?.[c.id];
  if (d) Object.assign(c.checks, d.checks);
  else {
    c.checks.no_flutter_overflow = { status: 'NOT_TESTED', detail: 'no debug build given (Flutter reports overflow only in debug builds)' };
    c.checks.no_flutter_exceptions = { status: 'NOT_TESTED', detail: 'no debug build given' };
  }
  const st = Object.values(c.checks).map((k) => k.status);
  c.status = st.includes('FAIL') ? 'FAIL' : st.includes('NOT_TESTED') ? 'PASS_WITH_NOT_TESTED' : 'PASS';
  return c;
});
// 2× text cells: the larger text really reached the app (the heading is at
// least 1.6× as tall as on the same screen, size and language at 1×).
for (const c of cells.filter((c) => TWO_X_REF.has(c.variant))) {
  const refVariant = TWO_X_REF.get(c.variant);
  const ref = cells.find((r) => r.variant === refVariant && r.viewport === c.viewport && r.locale === c.locale && r.screen === c.screen);
  const ratio = ref?.headingHeight && c.headingHeight ? c.headingHeight / ref.headingHeight : null;
  c.checks.text_scaled_2x = ratio == null
    ? { status: 'NOT_TESTED', detail: 'heading not measured at 1× or 2×' }
    : { status: ratio >= 1.6 ? 'PASS' : 'FAIL', detail: c.probeLines || ref.probeLines
      ? c.probeLines?.pitch || ref.probeLines?.pitch
        ? `line pitch ${ref.headingHeight} → ${c.headingHeight} (×${ratio.toFixed(2)}; first to last line's top over ${ref.probeLines?.lines} → ${c.probeLines?.lines} lines)`
        : `height per line ${ref.headingHeight} → ${c.headingHeight} (×${ratio.toFixed(2)}; ${ref.probeLines?.height} px / ${ref.probeLines?.lines} lines → ${c.probeLines?.height} px / ${c.probeLines?.lines} lines)`
      : `heading height ${ref.headingHeight} → ${c.headingHeight} (×${ratio.toFixed(2)})` };
  // Q013: the garbled row at 2× text is also measured against the same row
  // at 1×: its lines' ink at least 1.6× as tall (the person's larger size
  // reached it; not drawn smaller to fit).
  if (c.checks.garbled_keeps_text_size) {
    const g1 = ref?.garbledBands?.whatMedian;
    const g2 = c.garbledBands?.whatMedian;
    const k = c.checks.garbled_keeps_text_size;
    if (g1 && g2) {
      const r2 = g2 / g1;
      if (r2 < 1.6) k.status = 'FAIL';
      k.detail += `; against 1×: ${g1} → ${g2} px (×${r2.toFixed(2)}, at least 1.6)`;
    } else {
      k.status = 'FAIL';
      k.detail += '; the 1× row was not measured, so 2× is not shown to be the person\'s size';
    }
  }
  const st = Object.values(c.checks).map((k) => k.status);
  c.status = st.includes('FAIL') ? 'FAIL' : st.includes('NOT_TESTED') ? 'PASS_WITH_NOT_TESTED' : 'PASS';
}
const NOT_TESTED_PLATFORMS = [
  'Real Android phones and tablets', 'Real iPhones and iPads (iOS/iPadOS)', 'Windows desktop app', 'macOS desktop app',
  'Firefox', 'Safari', 'Screen readers: TalkBack', 'Screen readers: VoiceOver', 'Screen readers: NVDA',
].map((what) => ({ what, status: 'NOT_TESTED', reason: 'not available in this container' }));

const counts = { cells: cells.length, PASS: cells.filter((c) => c.status === 'PASS').length, FAIL: cells.filter((c) => c.status === 'FAIL').length, PASS_WITH_NOT_TESTED: cells.filter((c) => c.status === 'PASS_WITH_NOT_TESTED').length };
const meta = {
  tool: 'tools/flutter_screen_matrix.mjs',
  ran_at: new Date().toISOString(),
  git_head: gitRev,
  working_tree_dirty: gitDirty,
  browser: `chromium ${browserVersion}`,
  release_build: releaseRoot,
  release_main_dart_js_sha256: await sha256(join(releaseRoot, 'main.dart.js')).catch(() => 'missing'),
  debug_build: debugRoot,
  debug_main_dart_js_sha256: debugRoot ? await sha256(join(debugRoot, 'main.dart.js')).catch(() => 'missing') : null,
  viewports: VIEWPORTS,
  min_touch_target_css_px: MIN_TARGET,
  checks: {
    heading_visible: 'the screen heading (semantics role heading) is on screen',
    palette_applied: 'palette groups only: the palette was chosen through the Settings UI and its note appeared',
    no_page_errors: 'no uncaught page errors while the cell was open (load errors count to the first cell of a page)',
    no_console_errors: 'no console messages of type error',
    no_failed_requests: 'no failed request and no HTTP status >= 400',
    no_horizontal_scroll: 'document scrollWidth <= viewport width at every scroll position',
    controls_named: 'every semantics button, link and tab has a non-empty accessible name',
    touch_targets: `touch viewports: every enabled semantics button/link/tab/checkbox/switch/radio/slider or tappable node is >= ${MIN_TARGET}x${MIN_TARGET} CSS px (48 dp since Q005) (largest size seen while scrolling the whole screen); the modal barrier above a sheet ("Scrim") is not counted`,
    no_flutter_overflow: 'debug build of the same revision: the console has no "overflowed by N pixels" report while the screen is opened and scrolled',
    no_flutter_exceptions: 'debug build: no other Flutter framework exception report',
    lock_state_clear: 'Settings: app lock: in a build without an encrypted vault the reason text is shown and every lock control (minute chips, lock-when-hidden switch) is disabled',
    about_sections_clear: 'Settings: about: both section titles ("This build" and "Capabilities on this device", EN/TR) are exposed as standalone headings, not merged with their cards',
    lab_group_chart_spoken: 'Labs: same test over time: "Same test over time" is exposed as its own heading on Labs and the group chart carries its spoken dated-values summary',
    restore_chooser_opens: 'Today: restore from file: tapping the entry opens the browser file chooser',
    restore_cancel_reported: 'Today: restore from file: closing the chooser without a file shows "No file chosen. Nothing was changed." on screen within 1 s',
    not_cut_at_list_end: 'U042: every target the script scrolled to ended at least 2 px above the bottom navigation bar (in a sheet, above its pinned Save bar, U044; else the window bottom); one that stops moving at the end of its list with its bottom still under the bar is a finding (cut at list end), not in view',
    no_stacked_headings: 'Q005: no heading has another heading as the next visible text directly below it in the same column (less than 32 px between them, nothing in between)',
    no_english_on_tr: 'Q005, tr-TR cells: no accessible label or heading seen while sweeping the screen contains an English word from a fixed list (names shared by both languages allowed; exact exceptions, each a quoted outside-site label glossed in Turkish: U046, on Plant chemicals the USDA button "Download these results as: CSV"; Q010 review, on Genetics with a file the dbSNP menu path, the two ClinVar file names and six UniProt labels, listed in EN_ON_TR_EXCEPTIONS; Q010: in the synthetic-file cells the file\'s own name, header and cells, as whole tokens, shown as the file wrote them; Q011: on the TR import guide and Cancel cells "Kod: <code>" and "Bu ad da olur: <English name>" for each importable kind and the example\'s "glucose.capillary;", and on the preview, summary and Timeline cells the synthetic file\'s name, each an exact substring; Q012: on the two Genetics cells with ClinVar, the Q010-review Genetics exceptions above, and, as whole tokens, the synthetic files\' names, rows and ClinVar\'s own words shown verbatim (gene symbols, labels, conditions, review status); Q013: on the three Genetics cut-file cells, the same Genetics exceptions and whole tokens as the Q012 cells (the web .gz reason quotes "variant_summary.txt", already listed); the import cells need none)',
    theme_applied: 'U045: every group without a palette: the cell\'s screenshot is read back and its most common colour is a surface, card or raised container of the expected theme, or one of them under the black 54 % modal barrier (dark by default; light in the groups that chose Light in Settings, whose chip must also read as checked), those three covering at least 25 % of the window (every 4th pixel, each channel within 3)',
    chip_checked: 'Q007 (U043) chip cells: the chip the cell selected is a semantics checkbox with aria-checked=true; U044: the cell selected it itself (it was not checked before its tap, and is after); a chip that starts checked fails',
    derived_plain_titles: 'U046: Derived titles are the plain names (EN/TR); no heading holds a machine ID',
    machine_id_whole: 'U046: under Technical details, the formula ID is its own node, read whole (a node named or reading exactly the ID, no word joiners) and drawn on one line (at most 24 px tall per 1× of text)',
    parts_not_buttons: 'U046: the heart page\'s parts are read as text and none is a button, checkbox or other control',
    reading_column: 'U046: Genetics and Plant chemicals: the intro starts 16 px inside the centred 840 dp reading column (at 16 on a narrow window)',
    version_localised: 'U046: About shows the missing version in the page\'s language ("unknown" / "bilinmiyor"); no "unknown" on a TR page',
    theme_note_shown: 'U046: with Matrix chosen in Settings (its palette note appeared), the note under "Light or dark" says the palette sets light or dark; Q010: the same for Matrix, Axolotl and Trans (each palette\'s own note and name), EN/TR',
    expanded_state_read: 'Q010: a disclosure button (Derived "Technical details", the Labs sheet\'s "What to type here") is read back from the page as aria-expanded="false" right before the cell\'s tap and "true" after it (one already open is closed first by the cell; an absent attribute fails)',
    synthetic_file_loaded: 'Q010: Genetics and Plant chemicals: a small SYNTHETIC file generated by the tool (invented ids and names, labelled synthetic in the file) is given to the page\'s own file chooser; the page then names the file and its counts (Genetics: "Read from …", variants in the file, no call; Plant chemicals: "…: 3 rows", each chemical, and the dose abbreviations explained in the page\'s language)',
    loaded_line_in_view: 'Q010: Genetics and Plant chemicals: 1.5 s after the synthetic file is read, before the tool scrolls, the line naming the file ("Read from …", "…: 3 rows") lies inside the window below the top bar (its semantics box may end up to 4 px below the window, as a whole line drawn at the bottom does); else a screenshot of that moment is kept (…_after-load.png)',
    derived_numbers_shown: 'Q010: Derived after synthetic 70 kg, 175 cm and waist 80 cm are typed into the app: both numbers are read with "worked out, not measured" (BMI 22.9 kg/m², waist-to-height 0.46; TR 22,9 and 0,46), the three records used are named with their values, and no label holds a sorting or judging word (normal, overweight, obese, healthy, ideal, risk …; TR normal, fazla kilolu, obez, sağlıklı, ideal, risk …)',
    clinvar_loaded: `Q012: Genetics after the SYNTHETIC ${SYNTHETIC_GENOME_NAME} and then the SYNTHETIC ${SYNTHETIC_CLINVAR_NAME} (written by the tool at run time, never committed; ${SYNTHETIC_CLINVAR_ROWS.length} invented rows: ${SYNTHETIC_CLINVAR_FIRST.length} match the first file, 1 only the second, 1 neither) are given to the page's file choosers: the counts line ("${SYNTHETIC_CLINVAR_LINES} lines read; ${SYNTHETIC_CLINVAR_FIRST.length} ClinVar entries match …", TR "… ClinVar kaydı …") and a card for each first-file entry (rsID · gene, "ClinVar label: …") are read, and none for the other rows`,
    no_stale_clinvar: `Q012: after the SYNTHETIC ${SYNTHETIC_GENOME2_NAME} (other invented rsIDs) is chosen on the same page, its line "Read from …" is read and no label or heading holds the ClinVar counts, a "ClinVar label:" line, any synthetic ClinVar gene or any rsID of the first file (so no result of the first file shows, and the second file is not matched silently)`,
    clinvar_note_whole: 'Q012: after the second file, the note "The ClinVar results were for the previous DNA file and have been cleared. Load the ClinVar summary file again …" (TR "ClinVar sonuçları önceki DNA dosyası içindi ve temizlendi. …") is read as its whole text and, brought into view, its box lies inside the window (below the top bar; up to 4 px past the bottom, as for loaded_line_in_view) and inside the reading column; whether a word is broken inside is judged by eye',
    times_rows_read: `Q013: after the SYNTHETIC ${SYNTHETIC_TIMES_NAME} (written by the tool at run time, never committed; the browser's zone set to UTC) is given to the import page's chooser: the counts ("${TIMES_COUNTS.add} will be added · ${TIMES_COUNTS.skip} skipped") are read, and each of its ${TIMES_ROWS.length} rows is read back from its row: what the line holds as shown (date and time as written, the kind in the page's language, value and unit; the garbled line quoted) and its outcome: added for HH:MM:SS, ISO with Z and ISO with +03:00; skipped with the exact reason in the page's language for a fraction of a second, the offset +15:00, 24:00 (its own reason, 00:00 of the next day) and the garbled line (not four parts)`,
    zone_note_whole: 'Q013: the two ISO lines with a zone: the note in this device\'s time is read whole in its row (Z: "the file\'s time zone, UTC, is the same as this device\'s"; +03:00: "The file gives this time in UTC+03:00; at that moment this device\'s time zone is UTC …"), and not the other note; each row, brought into view, lies inside the window and the reading column (16 px inside the centred 840 dp column on a wide window)',
    times_rows_in_window: 'Q013: every row of the times preview, brought into view and scrolled as a person would, lies inside the window\'s width and the reading column, and wholly in the window below the page\'s top bar (its bottom read from the title\'s box: about 185 px at 2× text on 320 dp) when it is not taller than that space; the row whose zone differs and the garbled row are kept as screenshots (…_Import-zone-row.png, …_Import-garbled-row.png)',
    garbled_row_whole: `Q013: the garbled line (${GARBLED.length} characters, letters and digits, no space or separator) is read whole and quoted in its row with its reason, and the row lies inside the window\'s width and the reading column`,
    garbled_keeps_text_size: 'Q013: the garbled row is cut from a screenshot; right of the outcome icon, the rows of ink of the garbled text (every line holds a letter above and one below the line) are at least 0.85 as tall (median) as the first line of the row\'s outcome words, which is body text at the person\'s size (a loose floor: that line\'s letters differ by language); at 2× text also at least 1.6× as tall as the same row at 1×: the line is not drawn smaller to fit (I002 review M-1); an outcome icon whose ink runs on past ' + ICON_END_MAX + ' px into its words fails (U051, Q014 R-3)',
    cut_reason_whole: 'Q013: Genetics after a SYNTHETIC ClinVar summary cut short (a .txt cut inside its third row; a .gz of the whole summary cut to its first half): the reason is read whole, exactly the page\'s text (INCOMPLETE for the .txt; for the .gz, the web build\'s GZ_HERE, as every .gz is refused before reading there), and lies inside the window and the reading column once brought into view',
    no_partial_counts: 'Q013: after the cut file, no "Reading…" line is left and no counts line other than the complete summary\'s is shown; with no earlier summary, no counts line, no ClinVar card and no line about an earlier file',
    earlier_result_kept: 'Q013: after the complete SYNTHETIC summary (7 lines read, 3 entries) and then a cut file, the complete summary\'s counts line and its three cards are still shown (D-058: an earlier complete result stays, as with every refusal), and the line under the reason says they are the earlier file\'s ("The results below are from the ClinVar file you loaded before." / "Aşağıdaki sonuçlar daha önce yüklediğin ClinVar dosyasından.", the Q013 fix)',
    guide_whole: `Q011: the import guide (Your data > Import measurements from a file) is read whole while sweeping the page: the intro, where added measurements are kept, the 3 headings, the columns, the 8 rules, the example and its note, and each of the ${IMPORT_KINDS.length} kinds with its code, unit(s) and other name, each from its first words to its last (word joiners ignored)`,
    preview_counts: `Q011: after the SYNTHETIC file ${SYNTHETIC_IMPORT_NAME} (written by the tool at run time, never committed: ${SYNTHETIC_IMPORT_ROWS.length} lines after a header, ${SYNTHETIC_IMPORT_COUNTS.add} to add, ${SYNTHETIC_IMPORT_COUNTS.skip} to skip) is given to the page's file chooser, the page names the file, the counts ("${SYNTHETIC_IMPORT_COUNTS.add} will be added · ${SYNTHETIC_IMPORT_COUNTS.skip} skipped"), the three filter chips with their counts and the confirm button with its number, in the page's language`,
    skip_reasons_read: 'Q011: each line of the preview is read back from its row: "Will be added" on lines 2–5 (line 5 a quoted kind name holding the separator), and "Skipped: " with the exact reason in the page\'s language on lines 6–14, one each: unknown kind, another unit, a date without a time, a future date, an empty value, not a number, outside the entry limits, the same as an earlier line, not four parts (the long line)',
    long_line_clipped: `Q011: the ${SYNTHETIC_IMPORT_LONG.length}-character line (no separator) is shown in its row as its first 120 characters and "…" in quotes, never whole, and its row lies within the window's width`,
    no_judging_colour: 'Q011: every preview row is cut from a screenshot once in view; the colour of its outcome icon (the lowest ink in its left 22 px) and of its outcome words (the ink right of the icon, from its top down), each the ink colour farthest from the background seen at least 5 times, are the same in every row, added or skipped, within 3 per channel (one quiet colour for both outcomes, D-057); on the Standard palette no row has more than 2 % vivid ink (a channel spread of 90 or more, as a red, amber or green status colour would have); the icon\'s right edge is read up to ' + ICON_END_MAX + ' px (U051, Q014 R-3), and ink that runs on past it into the words fails the row',
    cancel_writes_nothing: 'Q011: Cancel on the preview: the development log (localStorage "hhos.vault.v1") is the same string after Cancel as before the file was chosen, "Nothing was saved." is in the window right after, and the guide with "Choose a file" is back',
    summary_shown: 'Q011: after the confirm, the summary ("4 added, 9 skipped"), where they went (on the Timeline, marked Imported, from the file) and "See them on the Timeline" are read; the development log grew by appending, with exactly 4 new imported records naming the file and hhos-measurements-csv-1',
    provenance_line_shown: 'Q011: the imported weight opened from the Timeline ("See them on the Timeline"), its Details opened by the cell: the details read "Imported" and "From the file “…”" with the synthetic file\'s name (TR "İçe aktarıldı", "“…” dosyasından")',
    refused_save_said: `Q016: right before the cell's save the tool fills the page's localStorage with SYNTHETIC filler keys until the browser refuses 64 more characters (its own QuotaExceededError; nothing in the app is changed), then saves as a person does (the import's "${I_TEXT['en-US'].confirm}" with ${SYNTHETIC_IMPORT_NAME}; Save on the Activity, Conditions, Nutrition, feeling, Medications item, plan and dose sheets; a plan's "Pause the plan"): the page says so in its own words, read whole: on the import page I003's "Nothing was saved (CODE). The save could not finish, so none of the ${SYNTHETIC_IMPORT_COUNTS.add} measurements were kept, …" with a stable code (capitals, digits and _), never a type name; elsewhere one of the texts for a failed save listed in Q016_TEXT (never the generic "This value could not be saved."); a store that was not full fails the cell (the state was not reached) Q017: the same check on the Q017 cells, with the words of each state: the store's refusal (filled as above) on the weight card, a Timeline correction, "Entered in error", a plan's pause and stop (VAULT_WRITE_FAILED); the unknown outcome on the weight card and a correction, reached by making the browser's next read of the app's key throw once (a SYNTHETIC DOMException from Storage.getItem in the page; the app unchanged), which must say SAVE_FAILED ("may not be saved"), never "Not saved" nor "saved"; an error about what was typed (Activity's time, the measurement sheet's 0) with the store left with room; the Your data card's answer to a SYNTHETIC damaged backup file, which must end with the way out ("You can choose another file to try again.")`,
    dialog_whole: 'Q017: a confirming dialog (Timeline "Entered in error", Medications "Stop this plan?"), opened as a person opens it: its title, explanation, Cancel and confirming button are each one semantics node with the whole words, and the confirming button can be scrolled into the window (U055: the dialog scrolls at 2×). Where its lines break is judged by eye (the web build draws text on a canvas)',
    refused_save_writes_nothing: 'Q016: the development log (localStorage "hhos.vault.v1") is the same string after the refused save as before it, and the page still offers to save (the sheet with its Save; the import\'s Add, brought into view, and no summary; the plan\'s Pause): nothing is shown as saved; the filler keys are removed right after Q017: the same on every Q017 save cell (the field still holds what was typed, the correction its Save, the record its actions, the plan its Pause, the card its restore button)',
    refused_save_in_view: 'Q016: 1 s after the press, before the tool scrolls, the line saying the save failed lies wholly in view: below the window top (a sheet) or the top bar (a page: the bottom of its title, at least 56 px; the title wraps at 2×), above the sheet\'s pinned Save bar, a screen\'s bottom bar, or the window bottom (the import page), within 2 px (a snack bar, laid out right above the bottom bar, ends at most at the bar\'s top); its box then must be as tall as the whole line (the tallest box seen while the list is moved through it in 40 px steps; Flutter clips a semantics box at its list\'s edge), or, for a line taller than the space, start at its top; boxes are those of the line\'s semantics node, not of the text span Flutter scales to roughly fit it; a screenshot of that moment is kept (…_at-save.png) Q017: the same on every Q017 save cell; a line under a field (the weight card, a correction, Activity\'s time, the measurement sheet) also has its field at least partly in view between the top and the line, unless the line alone fills the space; Q018: a field the cell asks for that its locator does not find FAILs; Medications "pause failed" (Q016) is judged as a line, not a snack bar, since U055 made it one',
    title_whole: 'Q005: first run, Summary, Derived and how-to titles: the title box lies wholly inside the window at the top of the page',
    howto_no_numbers: 'Q005 (U041): the how-to has at least six task headings and no heading or label starts with a number',
    switch_help_read_with_switch: 'Q005 (U041): the Timeline "show deleted and withdrawn" switch is one control whose accessible name includes its help line',
    rail_in_window: 'Q008 compact-rail groups only (840 and 1000 wide): at least 11 rail items (4 primary, 6 areas, Settings), each ending within 81 px from the left and above the window bottom (U044: the rail stays 80 dp wide); U045: only buttons and tabs inside the rail\'s own semantics node count (the outermost node within 81 px of the left edge, at least 200 px tall, above a control near the left edge)',
    date_helper_one_line: 'Q009: Labs add sheet: the sample-date helper is the whole date pattern of the language (EN YYYY-MM-DD, TR YYYY-AA-GG; word joiners ignored) on one line (its box at most 24 px tall per 1× of text) inside the window',
    error_shown_whole: 'Q009: Timeline correction: after typing an invalid time (25:99) and Save correction, the error under the time field reads the whole TIME_FORMAT message and its box lies inside the window (whether its lines are drawn uncut is judged by eye)',
    text_scaled_2x: '2× text cells only (every group with a browser font size, against the 1× group it names, U044): the heading (on Settings the first content heading; Flutter caps top-bar titles near 1.34×) is at least 1.6× as tall as at 1×, so the setting reached the app; where a paragraph is measured (Genetics and Plant chemicals intro, the palette note; Q010: the note of each palette, the line naming a synthetic file, the first number on Derived; Q011: the import guide\'s columns paragraph (guide and Cancel cells), the preview counts, the summary and the Timeline\'s "From the file" line; Q012: the ClinVar counts line and the note after a second file; Q013: the times preview counts and the cut-file reason; Q016: the line saying a save failed) its height per line, its lines counted from the screenshot, so text that only wraps onto more lines cannot pass',
  },
  counts,
  not_tested: NOT_TESTED_PLATFORMS,
};
await writeFile(join(out, 'matrix.json'), JSON.stringify({ ...meta, cells }, null, 2));

// ---- readable report -------------------------------------------------------------
const label = (s) => (s === 'PASS_WITH_NOT_TESTED' ? 'PASS*' : s);
const md = [];
md.push(`# Screen matrix (Chromium) at ${gitRev.slice(0, 12)}`, '');
md.push(`Tool: \`tools/flutter_screen_matrix.mjs\` · ${meta.ran_at} · chromium ${browserVersion} · working tree dirty: ${gitDirty}`);
md.push(`Release build main.dart.js sha256 \`${meta.release_main_dart_js_sha256}\`${debugRoot ? ` · debug build sha256 \`${meta.debug_main_dart_js_sha256}\`` : ' · no debug build (overflow NOT TESTED)'}`, '');
md.push(`**${counts.cells} cells: ${counts.PASS} PASS, ${counts.FAIL} FAIL${counts.PASS_WITH_NOT_TESTED ? `, ${counts.PASS_WITH_NOT_TESTED} PASS* (a check NOT TESTED)` : ''}.**`, '');
md.push('Touch sizes run as Android Chrome (touch, mobile user agent); desktop runs as desktop Chromium. 2× text sets the browser font size to 32px (Flutter web reads it as its text scale). Checks are listed in matrix.json → checks.', '');
const variants = [...new Set(cells.map((c) => c.variant))];
for (const v of variants) {
  const vc = cells.filter((c) => c.variant === v);
  const cols = [...new Set(vc.map((c) => `${c.viewport} ${c.size}|${c.locale}`))];
  const rows = [...new Set(vc.map((c) => c.screen))];
  md.push(`## ${v}`, '');
  md.push(`| Screen | ${cols.map((c) => c.replace('|', ' · ')).join(' | ')} |`);
  md.push(`|---|${cols.map(() => '---').join('|')}|`);
  for (const r of rows) {
    md.push(`| ${r} | ${cols.map((col) => { const c = vc.find((x) => x.screen === r && `${x.viewport} ${x.size}|${x.locale}` === col); return c ? label(c.status) : '–'; }).join(' | ')} |`);
  }
  md.push('');
}
md.push('## FAIL list', '');
const fails = cells.filter((c) => c.status === 'FAIL');
if (!fails.length) md.push('None.');
for (const c of fails) {
  md.push(`- **${c.screen}** · ${c.variant} · ${c.viewport} ${c.size} · ${c.locale} (${c.screenshot})`);
  for (const [k, v] of Object.entries(c.checks)) if (v.status === 'FAIL') md.push(`  - ${k}: ${v.detail}`);
}
md.push('', '## NOT TESTED', '');
md.push('| What | Status | Reason |', '|---|---|---|');
for (const n of NOT_TESTED_PLATFORMS) md.push(`| ${n.what} | NOT TESTED | ${n.reason} |`);
if (!debugRoot) md.push('| Flutter overflow (every cell) | NOT TESTED | no debug build given |');
md.push('');
await writeFile(join(out, 'matrix.md'), md.join('\n'));
console.log(`report: ${out}`);
console.log(`matrix: ${counts.cells} cells, ${counts.PASS} PASS, ${counts.FAIL} FAIL${counts.PASS_WITH_NOT_TESTED ? `, ${counts.PASS_WITH_NOT_TESTED} PASS with a check NOT TESTED` : ''}`);
process.exit(0);
