const fs = require('node:fs');
const path = require('node:path');
const assert = require('node:assert/strict');
const Ajv = require('ajv');
const YAML = require('yaml');

// Telo odpovede sa overuje voči kontraktu api/openapi.yaml (jediný zdroj kontraktu, pozri README).
const cesta = path.join(__dirname, '..', '..', 'api', 'openapi.yaml');
const openapi = YAML.parse(fs.readFileSync(cesta, 'utf8'));
const ajv = new Ajv({ allErrors: true, strict: false });
ajv.addSchema({ components: openapi.components }, 'openapi');

function overSchemu(meno, telo) {
  const validuj = ajv.getSchema(`openapi#/components/schemas/${meno}`);
  assert.ok(validuj, `schéma ${meno} nie je v api/openapi.yaml`);
  if (validuj(telo)) return;
  const chyby = validuj.errors.map((e) => {
    const detail = e.params.allowedValues ? `: ${e.params.allowedValues.join(', ')}`
      : e.params.additionalProperty ? `: ${e.params.additionalProperty}` : '';
    return `  ${e.instancePath || '/'} ${e.message}${detail}`;
  });
  assert.fail(`odpoveď nezodpovedá schéme ${meno} (api/openapi.yaml ${openapi.info.version}):\n${chyby.join('\n')}`);
}

module.exports = { overSchemu };
