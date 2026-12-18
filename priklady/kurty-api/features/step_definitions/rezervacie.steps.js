const { Given, When, Then } = require('@cucumber/cucumber');
const assert = require('node:assert/strict');
const { overSchemu } = require('../support/schema');

// Deň D+n od dnešného dňa, čas v miestnom pásme klubu (+01:00).
function cas(posun, hodina) {
  const d = new Date();
  d.setDate(d.getDate() + posun);
  const den = d.toISOString().slice(0, 10);
  return `${den}T${hodina}:00+01:00`;
}

async function rezervuj(world, kto, kurt, posun, od, doCasu) {
  const telo = { kurtId: kurt, od: cas(posun, od), do: cas(posun, doCasu) };
  if (kto.clenId) telo.clenId = kto.clenId;
  if (kto.hostId) telo.hostId = kto.hostId;
  const odpoved = await world.zavolaj('POST', '/api/v1/rezervacie', telo);
  if (odpoved.stav === 201) world.vytvorene.push(odpoved.telo.rezervaciaId);
  return odpoved;
}

Given('som člen {string}', function (clenId) {
  this.ja = { clenId };
});

Given('som hosť {string}', function (hostId) {
  this.ja = { hostId };
});

Given('člen {string} má rezerváciu kurtu {string} na deň D+{int} od {string} do {string}',
  async function (clenId, kurt, posun, od, doCasu) {
    const odpoved = await rezervuj(this, { clenId }, kurt, posun, od, doCasu);
    assert.equal(odpoved.stav, 201, `príprava: rezervácia pre ${clenId} vrátila ${odpoved.stav}`);
  });

Given('mám rezerváciu kurtu {string} na deň D+{int} od {string} do {string}',
  async function (kurt, posun, od, doCasu) {
    const odpoved = await rezervuj(this, this.ja, kurt, posun, od, doCasu);
    assert.equal(odpoved.stav, 201, `príprava: rezervácia vrátila ${odpoved.stav}`);
    this.rezervaciaId = odpoved.telo.rezervaciaId;
  });

When('si rezervujem kurt {string} na deň D+{int} od {string} do {string}',
  async function (kurt, posun, od, doCasu) {
    await rezervuj(this, this.ja, kurt, posun, od, doCasu);
  });

When('zruším rezerváciu', async function () {
  await this.zavolaj('DELETE', `/api/v1/rezervacie/${this.rezervaciaId}`);
});

Then('dostanem stav {int}', function (stav) {
  const posledne = this.volania[this.volania.length - 1];
  assert.equal(this.odpoved.stav, stav,
    `čakal som stav ${stav}, prišiel ${this.odpoved.stav} (${posledne.metoda} ${new URL(posledne.url).pathname})`);
});

Then('odpoveď zodpovedá schéme {string}', function (meno) {
  overSchemu(meno, this.odpoved.telo);
});

Then('rezervácia má stav {string}', function (stav) {
  assert.equal(this.odpoved.telo.stav, stav);
});

Then('rezervácia má stav {string} a poplatok {int}', async function (stav, poplatok) {
  const odpoved = await this.zavolaj('GET', `/api/v1/rezervacie/${this.rezervaciaId}`);
  assert.equal(odpoved.telo.stav, stav);
  assert.equal(odpoved.telo.poplatok ? odpoved.telo.poplatok.suma : 0, poplatok);
});

Then('chyba má kód {string}', function (kod) {
  assert.equal(this.odpoved.telo.kod, kod);
});
