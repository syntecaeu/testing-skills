# kurty-api-testy

Integračné testy REST API služby **Rezervácie kurtov** (rezervácia tenisových a squashových kurtov v športovom klube).
Testy sú v Cucumberi (cucumber-js), scenáre sú napísané v Gherkine po slovensky (`# language: sk`).

## Čo je kde

- `features/` – scenáre (`*.feature`), definície krokov (`features/step_definitions/`) a podpora (`features/support/`)
- `api/openapi.yaml` – kontrakt služby (OpenAPI 3.0). Je to jediný zdroj kontraktu: spravuje ho tím služby
  merge requestom do tohto repa a služba ho publikuje na `/api/v1/openapi.yaml`.
- `docs/pravidla-rezervacii.md` – pravidlá rezervácií (zdroj pravdy), požiadavky `KUR-NN`
- `reports/` – výsledok posledného behu

## Spustenie

    npm ci
    npm test                                   # všetky scenáre proti prostrediu test
    npx cucumber-js --tags "@KUR-03"           # jeden scenár podľa ID požiadavky
    npx cucumber-js --dry-run                  # skontroluje featury a kroky bez volaní

Nastavenie cez premenné prostredia:

- `KURTY_URL` – adresa API (predvolene `https://api.kurty.example/test`)
- `KURTY_TOKEN` – token testovacieho klienta; každý si ho nastaví vo vlastnom termináli, v repe nie je
- `REPORT_DIR` – kam sa zapíše výsledok behu (predvolene `reports`)

## Výsledok behu

Štart behu zmaže `REPORT_DIR/zlyhania/` a beh potom zapíše:

- `cucumber-report.json` – súhrn behu vo formáte Cucumber JSON (scenáre, kroky, chybové hlásenia; bez tiel volaní)
- `zlyhania/<ID>_<názov scenára>.http` – pre každý padnutý scenár všetky jeho volania API v poradí: request (metóda,
  URL, hlavičky, telo) a response (stav, hlavičky, telo, trvanie). Hlavička `Authorization` je zamaskovaná.

Každá odpoveď nesie hlavičku `traceparent` (W3C Trace Context).

## Prispievanie

Commity podľa Conventional Commits (`feat:`, `fix:`, `test:`, `docs:`, `chore:`). Zmeny idú cez merge request; merge
potrebuje zelenú pipeline a jedno schválenie.
