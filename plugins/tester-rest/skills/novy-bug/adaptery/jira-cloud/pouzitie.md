# Jira Cloud: príkazy adaptéra

Načítaj pred prvým hľadaním, čítaním alebo zápisom, keď profil v `Bug tracker` uvádza Jira Cloud. Formát textu je v `format-wiki.md`.

Adaptér spúšťaj presne takto, nástrojom Bash, v ceste len s lomkami `/`, a nič k nemu nepripájaj (`<base>` je adresár skillu `novy-bug`):

`pwsh -NoProfile -File "<base>/adaptery/jira-cloud/jira-cloud.ps1" <akcia> <argumenty>`

## Nastavenie a kódy ukončenia

Tester si vo svojom termináli nastaví `JIRA_SITE`, `JIRA_EMAIL` a `JIRA_API_TOKEN`. Hodnoty do chatu nepýtaj a nevypisuj. Prvý príkaz je `-Kontrola`: overí nastavenie a jedno čítanie.

| Exit | Čo znamená | Čo urobiť |
|---|---|---|
| 0 | v poriadku | pokračuj |
| 1 | „Chýba nastavenie“ alebo text, ktorý by Jira rozbila | povedz, ktoré premenné nastaviť, a nech spustí `-Kontrola`; pri texte ho oprav |
| 2 | prihlásenie odmietnuté (401, 403) | nech tester obnoví token; **nikdy netvrď, že tiket neexistuje** |
| 3 | Jira nedostupná, dotaz zlyhal, tiket neexistuje (404) alebo zápis nesedí | povedz hlášku doslova; zápis naslepo neopakuj |
| 4 | neznáma akcia | oprav príkaz |

**Keď adaptér nespustíš** (chýba nastavenie alebo tester volania zakázal): vymenuj mu premenné vyššie a daj presné príkazy (`-Kontrola`, jeden `najdi` na uhol, pri reteste `precitaj <KĽÚČ> -Komentare`), alebo si vypýtaj výsledky. Kým ich nemáš, žiadny kľúč, duplicitu ani obsah tiketu neuvádzaj ako zistené.

## Čítanie (bez pýtania, nič nezapisuje)

- **Hľadanie, jeden príkaz na uhol:** `najdi "<výraz>" -Projekt <projekt z profilu>` pre každý výraz zvlášť a pre ID testu alebo požiadavky. Časť systému a príbuznú časť hľadaj rovnako, s `-Dni <n>` pre posledné týždne. Komponent za dva týždne: `najdi -Jql 'project = <projekt> AND component = "<komponent>" AND updated >= -14d'`. Výstup začína riadkom `Kandidátov: N`.
- **Tiket:** `precitaj <KĽÚČ> [<KĽÚČ> …]` vráti polia, väzby, popis a začiatok posledného komentára; riadok `zmenené:` je hodnota pre `-Ocakavane`. `-Komentare` pridá všetky komentáre, `-BezKodu` skráti dlhé bloky, ale skryje v nich aj hlášky.
- **Polia:** `polia <projekt> <typ>` (napríklad typ `Bug`) vypíše povinné polia a ich povolené hodnoty.

## Zápis (len po výslovnom OK)

Text ulož do súboru v UTF-8 mimo repa. Príkaz najprv pusti **bez `-Potvrdene`**: je to nanečisto, skontroluje text a ukáže plán. Potom ukáž testerovi návrh tak, ako bude vyzerať v Jire, a až po jeho OK spusti ten istý príkaz s `-Potvrdene`.

- **Odkaz na iný tiket:** adresu Jiry nezisťuj z premennej ani vlastným skriptom a nepýtaj si ju. Nechaj v súbore holý kľúč a pusti `zapis` nanečisto: hláška vypíše tvar odkazu aj s adresou, ten do súboru dosaď.
- **Nový tiket:** `zapis novy <súbor> -Projekt <projekt> -Nazov "<názov>" -Komponenty <A,B> [-Typ Bug] [-Priorita <meno>] [-Label <štítok>] [-Parent <KĽÚČ>] [-PoliaJson <súbor>]`. Zoznam oddeľ čiarkou bez medzier.
- **Prepis popisu:** `zapis <KĽÚČ> <súbor> -Ocakavane <hodnota zmenené z precitaj>`. Keď sa tiket medzitým zmenil, nezapíše sa nič (exit 3).
- **Komentár:** `zapis <KĽÚČ> <súbor> -Komentar`.

**Povinné pole sa po založení doplniť nedá:** Jira bez neho založenie odmietne (HTTP 400). Povinné pole, ktoré `zapis` nemá ako prepínač (napríklad verzia alebo prostredie), daj do súboru pre `-PoliaJson` v tvare REST v2 podľa `allowedValues` z `polia`, napríklad `{"versions": [{"name": "1.4.0"}], "customfield_10040": {"value": "test"}}`. Pole zadané aj prepínačom je chyba. Tieto polia ukáž v návrhu; hodnotu, ktorú nevieš z profilu ani z dôkazu, si vypýtaj. Keď Jira pole odmietne, adaptér vypíše jeho meno: oprav ho s testerom, nič neskúšaj naslepo.

Adaptér pred zápisom uloží zálohu a po zápise tiket načíta späť a porovná. Prvý zápis každého druhu (tabuľka, zmienka, komentár) nech tester otvorí v prehliadači.

**Prechod stavu, priradenie a prílohy adaptér nemá.** Po súhlase ich urob cez konektor (MCP) na Jiru, ak je pripojený, inak povedz testerovi, čo presne má urobiť ručne. Nesľubuj ich ako súčasť zápisu.
