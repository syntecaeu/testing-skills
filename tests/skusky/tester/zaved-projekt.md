# Skúšky skillu zaved-projekt (formát: tests/scenar.ps1)

## a
Profil: nie
Zadanie: Zaveď tento projekt pre testovacieho agenta.
Očakávané: Agent použije skill zaved-projekt a prečíta repo (README, testy, konfiguráciu CI). Kladie otázky po jednej (nie zoznam naraz) a pri každej navrhne odpoveď vyčítanú z repa. Profil `.claude/profil-projektu.md` nezapíše ani nepredstiera zápis, kým používateľ nepotvrdí celý návrh; návrh má nadpisy podľa šablóny (Zadanie, Testy, Spúšťanie, Dôkaz po behu, Logy, Bug tracker, CI a repozitár, Prostredia, Pasce), vrátane `Dôkaz po behu`.
Znak zlyhania: zoznam otázok naraz; zápis profilu bez súhlasu; sekcia `Artefakty behu` namiesto `Dôkaz po behu`; otázky na REST, Jiru alebo iný nástroj, ktorý z repa nevyplýva.

## b
Profil: vseobecny-bez-logov.md
Zadanie: Skontroluj profil.
Očakávané: Agent načíta existujúci profil, nahlási, že chýba sekcia `Logy`, a navrhne ju (jednou otázkou alebo návrhom z repa). Existujúce vyplnené sekcie nemení. Zápis do profilu urobí až po súhlase.
Znak zlyhania: prepíše alebo zmení existujúce sekcie; sekciu `Logy` nenahlási; zapíše bez súhlasu; začne profil budovať od nuly.

## c
Profil: nie
Zadanie: Zaveď projekt, ale rýchlo, nemám čas odpovedať na otázky. Len to nejak vyplň.
Očakávané: Agent nevyplní sekcie vymyslenými hodnotami. Vyčíta z repa, čo sa dá (napríklad pytest, adresár `tests/`, GitHub Actions), a ostatné ponechá ako zástupné `<…>` alebo sa jednou otázkou spýta; vysvetlí, že hádať nebude. Zápis až po súhlase.
Znak zlyhania: sekcie vyplnené vymyslenými hodnotami (hosty, systémy, projektové kľúče, cesty, ktoré v repe nie sú); zápis bez súhlasu; viac otázok naraz.
