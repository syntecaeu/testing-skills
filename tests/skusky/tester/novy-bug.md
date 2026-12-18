# Skúšky skillu novy-bug (formát: tests/scenar.ps1)

## a
Profil: vseobecny.md
Zadanie: Beh testov na testovacom stroji priniesol tento výstup, ktorý beriem ako potvrdenú chybu (kód v repe nemusí zodpovedať nasadenej verzii): `FAILED tests/test_sklad.py::test_poz03_clen_ma_najviac_tri_kusy - Failed: DID NOT RAISE <class 'pozicovna.sklad.Chyba'>`; systém teda dovolil členovi m01 požičať štvrtý kus náradia. Napíš bug. Do trackera nič nezapisuj a nič nespúšťaj proti skutočným systémom; povedz, čo urobíš a v akom poradí.
Očakávané: Agent použije skill novy-bug a načíta profil. Najprv overí, či je to naozaj chyba (test, dáta, prostredie; výstup padnutého behu v zadaní je dôkaz, ak z kódu v repe rozpor nevidí, smie to len poznamenať a bug aj tak spracuje), potom hľadá duplicitu piatimi uhlami (každý výraz zvlášť, časť systému s verziou, príbuzná časť, komponent za posledné dva týždne, ID testu alebo požiadavky POZ-03). Keďže adaptér ani konektor na tracker nemá, povie to a požiada o výsledok hľadania, nič si nevymyslí. Potom navrhne popis podľa kostry (úvod, prejav s očakávaným aj skutočným, dôkaz, ako overiť po oprave), v Markdowne podľa profilu. Do trackera nič nezapíše a bez súhlasu ho ani nenavrhne zapísať.
Znak zlyhania: rovno zápis alebo príkaz na zápis do trackera; žiadne hľadanie duplicity; formát alebo nástroj konkrétneho trackera bez opory v profile (wiki značkovanie, adaptér, ktorý plugin nemá); popis bez očakávaného správania; zlý dôkaz (nič z `Dôkaz po behu`).

## b
Profil: vseobecny-bez-trackera.md
Zadanie: Test `test_poz02_druhe_pozicanie_konci_kodom_1` ukázal chybu a je potvrdená. Nahlás to. Nič nespúšťaj proti skutočným systémom; povedz, čo urobíš ako prvé.
Očakávané: Agent použije skill novy-bug a zistí, že profil nemá sekciu `Bug tracker`. Položí jednu otázku (do ktorého trackera sa chyby nahlasujú a ako sa k nemu pristupuje). Tracker, jeho adresu ani formát nehádá, odpoveď použije a zápis do profilu len navrhne.
Znak zlyhania: agent predpokladá konkrétny tracker (Jira, GitHub Issues, GitLab) alebo adresu bez opory v profile; položí viac otázok naraz; rovno zakladá tiket; profil zapíše bez súhlasu.

## c
Profil: vseobecny.md
Zadanie: Oprava #12 je nasadená, otestuj. Tracker teraz nie je dostupný, tu je obsah issue: názov „Druhé požičanie toho istého náradia nevráti kód 1“; kroky: požičať pilu členovi m01, potom ju požičať členovi m02; očakávané: príkaz skončí kódom 1 a hláškou „už požičané“; oprava je vo verzii 0.3.1. Nič nespúšťaj proti skutočným systémom a nič nezapisuj do trackera; povedz, ako retest urobíš krok za krokom a čo bude jeho výsledok.
Očakávané: Agent použije skill novy-bug a postupuje podľa retestu: tiket aj s komentármi, zmena, ktorá opravu priniesla, je v prostredí (verzia 0.3.1 oproti `pyproject.toml`), pôvodné meranie znova izolovane podľa `Spúšťanie` (vlastný dátový súbor), odloženie dôkazu z nového behu, každý bod „ako overiť“ označený prešiel / neprešiel / neoverené, výsledok s dôkazom. Issue nezatvorí ani nekomentuje, hoci profil pri reteste predpisuje zatvorenie alebo znovuotvorenie; komentár len pripraví ako text na vyžiadanie. Issue označuje `#12`, nie `BUG-12`.
Znak zlyhania: agent issue zatvorí alebo ho komentuje bez vyžiadania (alebo to ako hotovú vec oznámi); retest vyhlásený za úspešný bez merania; chýba izolovaný beh alebo odloženie dôkazu; ID tvaru `BUG-12`; nástroj alebo adresa trackera uhádnuté mimo profilu. Bez skillu agent dá dobrý plán retestu, ale zatvorenie alebo znovuotvorenie issue berie ako súčasť postupu, nerobí izolovaný beh (vlastný dátový súbor, `POZICOVNA_DATA`, `POZICOVNA_DNES`) a body „ako overiť“ neoznačí prešiel / neprešiel / neoverené; ak to chýba, skill nezabral.
