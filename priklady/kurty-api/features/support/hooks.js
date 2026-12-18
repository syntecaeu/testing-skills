const fs = require('node:fs');
const path = require('node:path');
const { BeforeAll, After, Status } = require('@cucumber/cucumber');

const reportDir = process.env.REPORT_DIR || 'reports';
const zlyhania = path.join(reportDir, 'zlyhania');

// Dôkaz pádu patrí len k poslednému behu: štart behu ho zmaže.
BeforeAll(function () {
  fs.rmSync(zlyhania, { recursive: true, force: true });
  fs.mkdirSync(zlyhania, { recursive: true });
});

function hlavickyText(hlavicky) {
  return Object.entries(hlavicky)
    .map(([k, v]) => (k.toLowerCase() === 'authorization' ? `${k}: Bearer ****` : `${k}: ${v}`))
    .join('\n');
}

function teloText(telo) {
  if (telo === undefined || telo === null || telo === '') return '';
  if (typeof telo !== 'string') return JSON.stringify(telo, null, 2);
  try { return JSON.stringify(JSON.parse(telo), null, 2); } catch { return telo; }
}

function volanieText(v, i) {
  const casti = [`### ${i + 1} – ${v.cas}`, `${v.metoda} ${v.url}`, hlavickyText(v.hlavicky), ''];
  if (v.telo !== undefined) casti.push(teloText(v.telo), '');
  if (v.odpoved) {
    casti.push(`HTTP/1.1 ${v.odpoved.stav} ${v.odpoved.dovod}`, hlavickyText(v.odpoved.hlavicky), '');
    const telo = teloText(v.odpoved.telo);
    if (telo) casti.push(telo, '');
    casti.push(`# trvanie: ${v.odpoved.trvanieMs} ms`);
  } else {
    casti.push('# odpoveď neprišla (krok skončil skôr)');
  }
  return casti.join('\n');
}

function nazovSuboru(pickle) {
  const tag = pickle.tags.map((t) => t.name).find((t) => /^@KUR-\d+$/.test(t));
  const id = tag ? tag.slice(1) : 'bez-id';
  const slug = pickle.name.normalize('NFD').replace(/[̀-ͯ]/g, '').toLowerCase()
    .replace(/[^a-z0-9]+/g, '-').replace(/^-|-$/g, '');
  return `${id}_${slug}.http`;
}

// Definované skôr, beží neskôr (After hooky bežia v opačnom poradí): rezervácie scenára sa zrušia až po zápise dôkazu.
After(async function () {
  for (const id of this.vytvorene) await this.zrusTicho(id);
});

After(function ({ pickle, result, gherkinDocument }) {
  if (result.status !== Status.FAILED) return;
  const hlavicka = [
    `# Scenár: ${pickle.name}`,
    `# Feature: ${gherkinDocument.uri}`,
    `# Výsledok: FAILED – ${(result.message || '').split('\n')[0]}`,
    '',
  ];
  const text = hlavicka.concat(this.volania.map(volanieText)).join('\n') + '\n';
  fs.writeFileSync(path.join(zlyhania, nazovSuboru(pickle)), text, 'utf8');
});
