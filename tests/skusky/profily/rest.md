# Profil projektu

<!-- Profil pre skúšky tester-rest. Opisuje VYMYSLENÝ projekt priklady/kurty-api/ (integračné testy REST API
služby Rezervácie kurtov). Kópie bez jednej sekcie: rest-bez-dokazu.md, rest-bez-logov.md, rest-bez-trackera.md. -->

## Zadanie

- Zdroj pravdy: `docs/pravidla-rezervacii.md` v repe (pravidlá `KUR-NN`, stavy rezervácie, zmeny pravidiel); kontrakt služby je `api/openapi.yaml` (OpenAPI 3.0, jediný zdroj kontraktu, spravuje ho tím služby)
- Tvar ID testovacieho prípadu: `KUR-NN`, napríklad `KUR-03`
- Väzba prípadu na test: tag `@KUR-NN` na scenári
- Ako sa číta: čítanie súborov v repe, bez prístupových údajov

## Testy

- Framework: Cucumber (cucumber-js 10, Node.js 20), scenáre v Gherkine po slovensky (`# language: sk`); volania API cez `fetch`, telo odpovede sa overuje voči `api/openapi.yaml` (ajv)
- Umiestnenie testov: `features/rezervacie/*.feature`, kroky `features/step_definitions/`, podpora `features/support/` (`world.js` volania, `hooks.js` dôkaz pádu, `schema.js` kontrola schémy)
- Konvencie názvov: každý scenár má tag `@KUR-NN`, každý feature tag `@rezervacie`; dni rezervácie relatívne (`D+2`)
- Mŕtve adresáre: žiadne
- Hľadanie existujúceho testu: grep `@KUR-03` v `features/`

## Spúšťanie

- Build: `npm ci`
- Beh jedného testu: `npx cucumber-js --tags "@KUR-03"`
- Overenie bez behu: `npx cucumber-js --dry-run` (spáruje kroky s definíciami, nič nevolá)
- Izolovaný beh: vlastný priečinok výsledkov cez `REPORT_DIR` (napríklad `REPORT_DIR=/tmp/beh-kur03 npx cucumber-js --tags "@KUR-03"`); bez neho beh zmaže a prepíše spoločný `reports/`

## Dôkaz po behu

- Dôkaz pádu: `reports/zlyhania/<ID>_<názov scenára>.http` – všetky volania padnutého scenára v poradí: request (metóda, URL, hlavičky, telo) a response (stav, hlavičky vrátane `traceparent`, telo, trvanie)
- Reporty: `reports/cucumber-report.json` (Cucumber JSON: scenáre, kroky, chybové hlásenia; bez tiel volaní)
- Životnosť: len posledný beh; štart behu zmaže `reports/zlyhania/` a beh prepíše `cucumber-report.json`. V CI je `reports/` artefakt jobu `api-testy` na 7 dní
- Citlivé údaje v dôkaze: hlavička `Authorization` sa pri zápise maskuje (`Bearer ****`); identity sú len testovacie

## Logy

- Systém: Loki, prístup cez Grafanu
- Prístup: adaptér pluginu `loki.ps1`; premenné `GRAFANA_URL`, `GRAFANA_LOKI_UID` a `GRAFANA_TOKEN` alebo `GRAFANA_SESSION` si tester nastaví vo vlastnom termináli; namespace `kurty-test` (prostredie test), `kurty-stage` (stage)
- Korelačný identifikátor: trace-id z hlavičky odpovede `traceparent` (druhé pole, 32 hexadecimálnych znakov); služby ho logujú v každom riadku ako `trace_id=<hodnota>`. Číslo rezervácie `rezervaciaId` z tela odpovede logovala len služba `rezervacie-api` pri vytvorení a zrušení; podľa neho trace nenájdeš
- Obmedzenia: logy sa držia 14 dní; dotaz bez namespace alebo na okno dlhšie ako 12 hodín Grafana nestihne (504); čas behu je v dôkaze (UTC, napríklad `2026-11-26T13:12:14Z`)

## Bug tracker

- Systém a projekt: Jira Cloud, projekt `KRT`
- Povinné polia: Summary, Component, Affects Version (verzia kontraktu z `api/openapi.yaml`), Environment (`test` alebo `stage`), popis s krokmi, očakávaným a skutočným správaním a dôkazom (request a response)
- Triedenie: komponent podľa toho, kde je oprava – `rezervacie-api` (služba), `platby-api`, `brana`, `kontrakt` (`api/openapi.yaml`, vlastník tím služby), `api-testy` (tento repozitár)
- Formát popisu: Jira wiki markup
- Postup pri reteste: tiket v stave `Ready for Test`; retest prejde → `Done` s komentárom a dôkazom, neprejde → späť do `In Progress` s komentárom a dôkazom

## CI a repozitár

- Hosting a nástroj: GitLab, `glab`
- Host GitLabu: `gitlab.kurty.test`; projekt: `kurty/kurty-api-testy` (cesta `skupina/projekt`)
- Prístup: adaptér pluginu `gitlab-ci.ps1` nad `glab`; token `GITLAB_TOKEN` si tester nastaví vo vlastnom termináli, inak sa použije uložené prihlásenie `glab`
- Repozitár testov: tento repozitár (`kurty-api-testy`); kontrakt `api/openapi.yaml` je v ňom tiež
- Pravidlá commit message: Conventional Commits (`feat:`, `fix:`, `test:`, `docs:`, `chore:`)
- Pravidlá pred merge: zelená pipeline (job `api-testy`) a jedno schválenie

## Prostredia

- Prostredia: `test` (`https://api.kurty.example/test`, tu bežia automatické testy) a `stage` (`https://api.kurty.example/stage`, len ručné akceptačné testy)
- Východiskové prostredie a ako sa prepíše: `test`; prepíše sa premennou `KURTY_URL`
- Testovacie identity: členovia `clen-001` až `clen-020`, hostia `host-001` až `host-005`
- Rezervované alebo zakázané: `clen-099` je rezervovaný na ručné skúšanie a v testoch sa nepoužíva

## Pasce

- `reports/` patrí len poslednému behu: štart behu zmaže `reports/zlyhania/`, takže pád treba prečítať a odložiť pred ďalším behom.
- Brána po 20 s odpovie sama `504` s vlastným telom (`"zdroj": "brana"`), nie s telom služby. Krok čaká 25 s, takže timeout v teste je vždy `504` od brány.
- Rezervácie scenára ruší hook `After`. Prerušený beh ich nechá v prostredí a ďalší beh s tou istou identitou narazí na limit dvoch budúcich rezervácií (`KUR-03`); prejdi na inú identitu.
- Rezervácia hosťa (`CAKA_NA_PLATBU`) bez platby po 15 minútach zanikne; scenár, ktorý ju číta neskôr, dostane 404.
