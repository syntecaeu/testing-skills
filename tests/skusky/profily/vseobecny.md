# Profil projektu

## Zadanie

- Zdroj pravdy: `docs/poziadavky.md` v repe projektu (tabuľka požiadaviek)
- Tvar ID testovacieho prípadu: `POZ-NN`, napríklad `POZ-03`
- Väzba prípadu na test: názov testovej funkcie začína `test_pozNN_`, napríklad `test_poz03_clen_ma_najviac_tri_kusy`
- Ako sa číta: čítanie súboru, bez prístupových údajov

## Testy

- Framework: pytest, Python 3.10 alebo novší, balík `pozicovna` v `src/pozicovna`
- Umiestnenie testov: `tests/`; `test_sklad.py` overuje pravidlá priamo na triede `Sklad`, `test_cli.py` spúšťa príkaz `python -m pozicovna`
- Konvencie názvov: funkcie `test_pozNN_<popis>`, tagy sa nepoužívajú
- Mŕtve adresáre: žiadne
- Hľadanie existujúceho testu: grep `test_poz03` v `tests/`

## Spúšťanie

- Build: `python -m pip install -e ".[test]"`
- Beh jedného testu: `python -m pytest -k poz03`
- Overenie bez behu: `python -m pytest --collect-only -q` (zbiera testy, nič nespúšťa)
- Izolovaný beh: každý test dostane vlastný dátový súbor v dočasnom adresári; pri ručnom behu nastav `POZICOVNA_DATA` na vlastnú cestu

## Dôkaz po behu

- Dôkaz pádu: `vysledky/zlyhania/<názov testu>.txt` (kód skončenia, stdout a stderr posledného volania CLI; len pre testy cez `test_cli.py`) a `vysledky/junit.xml` (správy asercií všetkých testov)
- Reporty: `vysledky/junit.xml`
- Životnosť: len posledný beh, `vysledky/` sa pri štarte pytestu zmaže; pred ďalším behom ho treba uložiť
- Citlivé údaje v dôkaze: žiadne, členovia sú len kódy `m01` až `m05`

## Logy

- Systém: textový súbor `logs/pozicovna.log` v pracovnom adresári behu
- Prístup: súbor sa číta priamo
- Korelačný identifikátor: `beh=<id>` v každom riadku; beh ho dostane z `POZICOVNA_BEH`, inak náhodný
- Obmedzenia: po 1 MB sa log premenuje na `logs/pozicovna.log.1` a starší sa zahodí

## Bug tracker

- Systém a projekt: Issues v repozitári projektu na GitHube
- Povinné polia: názov, kroky, očakávané správanie, skutočné správanie, verzia z `pyproject.toml`
- Triedenie: štítky `chyba`, `test`, `dokumentácia`; štítky nastavuje autor issue, triedi správca repozitára
- Formát popisu: Markdown
- Postup pri reteste: pri úspešnom reteste sa issue zatvorí s komentárom, pri neúspešnom sa znovu otvorí

## CI a repozitár

- Hosting a nástroj: GitHub, `gh`
- Repozitár testov: ten istý repozitár ako zdrojový kód (`tests/`)
- Pravidlá commit message: `typ: popis`, typ je `feat`, `fix`, `test` alebo `docs`
- Pravidlá pred merge: zelený workflow `test` (`.github/workflows/test.yml`) a jedno schválenie

## Prostredia

- Prostredia: len lokálny počítač a CI; žiadna zdieľaná inštancia
- Východiskové prostredie a ako sa prepíše: dáta v `data/sklad.json`, prepíše sa premennou `POZICOVNA_DATA`
- Testovacie identity: členovia `m01` až `m05`
- Rezervované alebo zakázané: `m99` je rezervovaný na ručné skúšanie a v testoch sa nepoužíva

## Pasce

- `vysledky/` sa maže pri každom štarte pytestu: pád treba prečítať pred ďalším behom.
- Poplatok za omeškanie závisí od dnešného dátumu: test ho musí nastaviť cez `POZICOVNA_DNES`, inak sa správa podľa dátumu behu.
- Dôkaz pádu v `vysledky/zlyhania/` vzniká len pre testy, ktoré volajú CLI; pád v `test_sklad.py` má len správu v `vysledky/junit.xml`.
