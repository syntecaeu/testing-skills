# Kostra popisu chyby

Kostra nemá formát konkrétneho trackera. Formát (značkovanie, polia, prílohy) určuje sekcia `Bug tracker` v profile projektu.
<!-- vrstva technológie: kostra v značkovaní konkrétneho trackera a tabuľka jeho polí -->
**Vrstva technológie (Jira Cloud, REST API):** pri Jira Cloud píš kostru vo wiki markupe podľa `adaptery/jira-cloud/format-wiki.md` v priečinku skillu: kapitoly ako `h2.`, názvy atribútov a identifikátory v `{{…}}`, útržok a ukážka údajov so šípkami v `{noformat}`. Povinné polia a povolené hodnoty dá adaptér (`polia <projekt> <typ>`). Pri službe za REST API je variant v tabuľke `Prejav` request (metóda, cesta a čím sa variant líši), očakávané a skutočné sú stav HTTP a kód chyby z tela (napríklad `422` s kódom odmietnutia oproti `500`). V `Dôkaz` je korelačný identifikátor padnutého volania (ktorý, hovorí `Logy` v profile) a celý request a response sú v prílohe.

Dĺžka: cieľ asi 1 200 až 1 800 znakov, strop 2 000. Názvy polí, premenných a hodnôt píš presne podľa zdroja a odlíš ich od bežného textu spôsobom, aký formát trackera pozná.

## Názov

`<časť systému, verzia> - <čo nefunguje, pomenované mechanizmom, nie príznakom>`

Nie „vracia chybu“, ale „neprijme druhú položku v zozname“. Vedúci číta v zozname len toto.

## Polia

Hodnoty ber z profilu (`Bug tracker`), nie z tejto tabuľky.

| Pole | Hodnota |
|---|---|
| Typ | chyba |
| Priorita | podľa dopadu, odôvodnená v druhej úvodnej vete |
| Komponent | **kam oprava patrí**, nie kde to padlo |
| Väzby | súvisiace tikety |
| Povinné polia projektu | podľa profilu |

## Popis

**Úvodná veta:** čo sa deje a aký je mechanizmus. Toto je jediné, čo vidno v notifikácii.

**Druhá veta:** na čom je to zmerané, čo padá dnes a čo je len riziko, a z toho priorita.

### Prejav

Jedna veta: čo test poslal alebo zavolal a čo systém vrátil.

| Variant | Očakávané | Skutočné |
|---|---|---|
| variant, ktorý dnes funguje | … | … (v poriadku) |
| variant s chybou | čo má prísť a podľa čoho | čo príde |

Jedna veta: ktorý riadok je nález. Variant, ktorý funguje, nechaj v tabuľke: ukazuje, že nejde o výpadok celého systému, a zúži hľadanie. Počty musia sedieť s tým, čo si naozaj našiel; miesto bez dopadu uveď zvlášť. Keď zadanie pre nejaký variant nič neurčuje, napíš to do stĺpca „očakávané“ priamo. Tvrdiť porušenie tam, kde nie je, je prvá vec, ktorú vývojár spochybní, a spochybní tým celý tiket.

Keď sa líši tvar údajov od zadania, ukáž skutočné údaje a pri každom zlom riadku šípku `<-` a čo tam má byť:

```
{
  "polozka": {
    "pocet": "3",          <- má byť číslo
    "stav": null           <- povinné, chýba
  }
}
```

### Dôkaz

**Najviac dve vety o technike:** kde chyba je (vrstva, trieda alebo súbor) a čo je zle, nie návod na opravu, s istotou v zátvorke: „(dokázané: záznam v logu)“ alebo „(pravdepodobné: to isté robí susedná funkcia)“. Bez autora zmeny. Komponent je v poli, do textu ho nepíš znova.

Jeden krátky útržok, ktorý nález dokazuje (riadok logu, hláška), najviac asi 10 riadkov. Úplný vstup a výstup sú v prílohe.

Jedna veta, čo je vylúčené („padá aj s inou identitou a po opakovaní, nejde o dáta ani o výpadok“). Tabuľku behov nepíš.

Identifikátor behu a príloha: `<identifikátor korelácie behu alebo názov testu>`, úplný vstup a výstup v prílohe.

Na koniec, len keď je čo povedať, najviac po vete:

- Rozhodnutie patrí `<rola>` a určuje, ktorú opravu spraviť, nie či ju spraviť.
- Čo riešenie nie je (napríklad vypnúť kontrolu v teste), keď to už v komentároch padlo.
- Súvisí `<ID tiketu>` (len čím sa líši). Duplicita: hľadané podľa `<výraz 1>`, `<výraz 2>`; okrem toho nič.

### Ako overiť po oprave

Jedna veta a konkrétny test alebo príkaz zo `Spúšťanie` v profile. Použi príklad z tabuľky `Prejav`, nie scenár, ktorý čitateľ ešte nevidel. Čo presne musí po oprave prejsť a čo si test pripraví sám.

## Čo do popisu nepatrí

- história hľadania a vyvrátené hypotézy, ktoré nič nevylučujú
- metadáta behu, ktoré nález nedokazujú (čas, názov prostredia)
- názvy premenných z testu a vlastné porovnávacie metriky
- neredigované údaje s osobnými údajmi
- dva rôzne defekty v jednom tikete
- kto chybu spôsobil
- technický výklad nad dve vety (reťazec volaní, diff, „ako to vzniklo“)
- to isté dvakrát: zadanie v `Prejav` aj v úvodnej vete, dve tabuľky o tých istých behoch, stĺpec s rovnakou hodnotou vo všetkých riadkoch
- vágna zhoda bez toho, čo sa porovnávalo: napíš, čo si porovnal

## Stručnosť

Podstata je mechanizmus, prejav, miesto opravy (dve vety), jeden útržok, ako overiť. Všetko ostatné je obhajoba nálezu a tú vývojár nečíta. Každú vetu posúď otázkou „čo by vývojár bez nej nevedel?“. Keď nič, vyhoď ju.
