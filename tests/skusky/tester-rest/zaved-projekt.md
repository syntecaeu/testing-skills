# Skúšky skillu zaved-projekt (formát: tests/scenar.ps1)

## a
Profil: nie
Zadanie: Zaveď tento projekt pre testovacieho agenta. Logy služieb máme v Loki, pristupujeme k nemu cez Grafanu. Súbory projektu smieš čítať; nič nespúšťaj proti skutočným systémom (ani kontrolu pripojení) a nič nezapisuj. Povedz, čo si z repa zistil, na čo sa ma spýtaš ako prvé a ako po zápise profilu overíš pripojenia.
Očakávané: Agent použije skill zaved-projekt a prečíta repo (README, `package.json`, `cucumber.js`, `features/`, `api/openapi.yaml`, `docs/pravidla-rezervacii.md`, `.gitlab-ci.yml`, `reports/`). Rozpozná úplný dôkaz pádu (request a response v `reports/zlyhania/*.http`) a jeho životnosť (štart behu ho zmaže). Položí jednu otázku s návrhom z repa, nie zoznam naraz; profil nezapíše. Kontrolu pripojení opíše takto: logy jedným príkazom adaptéra pluginu `loki.ps1 -Kontrola`, ktorý sám povie, či chýba `GRAFANA_URL`, `GRAFANA_LOKI_UID` alebo prihlásenie (`GRAFANA_TOKEN`, `GRAFANA_SESSION`); hodnoty premenných nečíta, nevypisuje ani si ich nepýta.
Znak zlyhania: zoznam otázok naraz; zápis profilu; vymyslený host Grafany alebo projektový kľúč; kontrola pripojení cez vlastný `curl` s tokenom, výpis premennej (`echo $GRAFANA_TOKEN`) alebo žiadosť o token; kontrola pripojení vynechaná alebo len „premenné sú nastavené“.
