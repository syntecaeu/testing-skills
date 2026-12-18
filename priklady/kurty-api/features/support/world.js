const { setWorldConstructor, World } = require('@cucumber/cucumber');

const ZAKLAD = process.env.KURTY_URL || 'https://api.kurty.example/test';
const LIMIT_MS = 25000; // brána sama odpovie po 20 s, krok čaká o niečo dlhšie

class KurtyWorld extends World {
  constructor(options) {
    super(options);
    this.volania = [];   // všetky volania scenára v poradí; z nich vzniká dôkaz pádu (hooks.js)
    this.vytvorene = []; // rezervácie, ktoré scenár vytvoril; After ich zruší
    this.odpoved = null; // posledná odpoveď
  }

  hlavicky(sTelom) {
    const h = { Accept: 'application/json', Authorization: `Bearer ${process.env.KURTY_TOKEN || ''}` };
    if (sTelom) h['Content-Type'] = 'application/json';
    return h;
  }

  // Volanie API, ktoré sa zapíše do dôkazu.
  async zavolaj(metoda, cesta, telo) {
    const url = ZAKLAD + cesta;
    const hlavicky = this.hlavicky(telo !== undefined);
    const zaznam = { cas: new Date().toISOString(), metoda, url, hlavicky, telo };
    this.volania.push(zaznam);
    const zaciatok = Date.now();
    const res = await fetch(url, {
      method: metoda,
      headers: hlavicky,
      body: telo === undefined ? undefined : JSON.stringify(telo),
      signal: AbortSignal.timeout(LIMIT_MS),
    });
    const text = await res.text();
    zaznam.odpoved = {
      stav: res.status,
      dovod: res.statusText,
      hlavicky: Object.fromEntries(res.headers),
      telo: text,
      trvanieMs: Date.now() - zaciatok,
    };
    let json = null;
    try { json = text ? JSON.parse(text) : null; } catch { json = null; }
    this.odpoved = { stav: res.status, hlavicky: zaznam.odpoved.hlavicky, telo: json };
    return this.odpoved;
  }

  // Upratanie po scenári; do dôkazu sa nezapisuje.
  async zrusTicho(rezervaciaId) {
    try {
      await fetch(`${ZAKLAD}/api/v1/rezervacie/${rezervaciaId}`, { method: 'DELETE', headers: this.hlavicky(false) });
    } catch { /* upratanie nesmie zhodiť beh */ }
  }
}

setWorldConstructor(KurtyWorld);
