# pozicovna

Malý nástroj príkazového riadka na evidenciu požičiavania náradia v komunitnej dielni.
Dáta sú v jednom súbore JSON, aplikácia píše textový log.

## Použitie

    python -m pozicovna pozicaj <nastroj> <clen>
    python -m pozicovna vrat <nastroj>
    python -m pozicovna zoznam

Kódy skončenia: 0 v poriadku, 1 pravidlo požičovne porušené (správa ide na stderr), 2 zlé argumenty.

## Nastavenie cez premenné prostredia

- `POZICOVNA_DATA` – cesta k súboru s dátami (predvolene `data/sklad.json`)
- `POZICOVNA_BEH` – identifikátor behu, zapisuje sa do každého riadku logu (predvolene náhodný)
- `POZICOVNA_DNES` – dátum vo formáte `RRRR-MM-DD`, nahrádza dnešný dátum (na testy poplatkov)

## Vývoj

    python -m pip install -e ".[test]"
    python -m pytest

Pravidlá commitov: `typ: popis`, kde typ je `feat`, `fix`, `test` alebo `docs`. Zmeny idú cez pull request,
ktorý musí mať zelený workflow `test` a jedno schválenie.
