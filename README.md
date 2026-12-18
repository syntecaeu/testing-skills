# Skilly pre AI agenta v testovaní softvéru

Repozitár prenáša do ďalších projektov to, čo sa osvedčilo pri práci s AI agentom (Claude Code) v testovaní: hotové skilly, nastavenie oprávnení pre auto mode a návod, ako si z toho postaviť vlastný plugin. Skilly sú postupy krok za krokom, od zadania cez test a pitvu pádu až po nahlásený bug.

Repozitár je marketplace `skilly-testera` s dvomi pluginmi:

- **`tester`**: všeobecné skilly, ktoré nezávisia od technológie, a návod `/tester:vlastny-plugin`, podľa ktorého si tím postaví plugin pre svoju technológiu a nástroje;
- **`tester-rest`**: hotový plugin pre integračné testovanie REST API (Cucumber s Gherkinom, Grafana Loki, Jira Cloud, GitLab CI). Vznikol z `tester` podľa toho návodu.

Skilly vznikli pri integračnom testovaní REST API. Skúšky skillov bežia na malých vymyslených projektoch v tomto repe. Na iných technológiách zatiaľ vyskúšané nie sú.

Je určený testerom a tímom, ktoré s agentom začínajú. Postupy sú obyčajný text, takže princípy sa dajú preniesť aj k inému agentovi. Líšia sa príkazy a názvy súborov.

## Kde začať

| | Všeobecný tester (`tester`) | API tester (`tester-rest`) |
|---|---|---|
| **Začínam s Claude Code** | [`ZACIATOCNIK.md`](ZACIATOCNIK.md#spoločná-časť) → Všeobecný | [`ZACIATOCNIK.md`](ZACIATOCNIK.md#spoločná-časť) → API |
| **Základy už viem** | [`POKROCILY.md`](POKROCILY.md) | [`POKROCILY.md`](POKROCILY.md) + časť [Len pre API](POKROCILY.md#len-pre-api) (Jira, Loki, GitLab CI) |
| **Upravujem skilly** | [`CONTRIBUTING.md`](CONTRIBUTING.md) | [`CONTRIBUTING.md`](CONTRIBUTING.md) |

## Čo tester robí

Tester robí päť krokov:

1. **Požiadavka** – analytik a architekt ju zapíšu.
2. **Scenár** – pozitívny aj negatívny.
3. **Beh** – spustenie a vyhodnotenie.
4. **Bug** – keď niečo nesedí.
5. **Retest** – po oprave zavrieť, alebo znova otvoriť.

```mermaid
%%{init: {"htmlLabels": false, "markdownAutoWrap": false, "flowchart": {"htmlLabels": false, "wrappingWidth": 1000, "rankSpacing": 139}}}%%
flowchart LR
    P["1 · Požiadavka"] --> S["2 · Scenár"] --> B["3 · Beh"] --> G["4 · Bug"] --> R["5 · Retest"]
    R -. "oprava nesedí" .-> G

    Z[("Zadanie")] -.- P
    K[("Kód a testy")] -.- S
    L[("Logy")] -.- B
    J[("Bugy")] -.- G

    A(["AI agent"]) --- Z
    A --- K
    A --- L
    A --- J
```

Každý krok je v inom systéme a veľa času padne na hľadanie a prepínanie:

| Čo | Kde býva (príklady) |
|----|---------------------|
| Zadanie | Confluence, SharePoint, Azure DevOps, modelovací nástroj |
| Kód a testy | GitLab, GitHub, Bitbucket |
| Logy | Grafana Loki, Kibana, Splunk |
| Bugy | Jira, Azure Boards, GitLab Issues |

Agent dosiahne na všetky štyri miesta. Zdroj pravdy je pritom vždy zadanie, nie posledný beh: očakávanie sa nikdy neprepisuje na nameranú hodnotu, inak test prestane merať.

## Ktorý plugin si nainštalovať

| Testujete | Plugin | Čo potom |
|-----------|--------|----------|
| REST API (Cucumber, Loki, Jira Cloud, GitLab CI alebo podobné) | `tester-rest` | `/tester-rest:zaved-projekt`, potom skilly priamo; iný nástroj = iný adaptér |
| inú technológiu (GUI, iný framework, iné nástroje) | `tester` | `/tester:zaved-projekt` a skilly hneď vo všeobecnej podobe; `/tester:vlastny-plugin` postaví plugin pre vašu technológiu |

Skilly v pluginoch:

| Skill | `tester` | `tester-rest` | Kedy ho použiť |
|-------|:--------:|:-------------:|----------------|
| `zaved-projekt` | áno | áno | prvé zavedenie projektu: vytvorí alebo doplní profil projektu |
| `novy-test` | áno | áno | nový alebo zmenený test zo zadania; najprv zistí, či test už neexistuje |
| `padnuty-test` | áno | áno | test padá, vyprší mu čas alebo je nestabilný |
| `najdi-logy` | áno | áno | logy k padnutému behu podľa korelačného identifikátora |
| `novy-bug` | áno | áno | potvrdený nález ide do bug trackera, s kontrolou duplicity a retestom opravy |
| `zbal-session` | áno | áno | dlhá session: zápis na disk pred jej koncom, pokračovanie v novej |
| `ci-stav` | – | áno | stav merge requestu, pipeline a log jobu v GitLabe |
| `vlastny-plugin` | áno | – | návod: z `tester` postaví plugin pre technológiu a nástroje tímu |

Príkazy majú prefix pluginu: `/tester:padnuty-test`, `/tester-rest:padnuty-test`. Agent skill spustí aj sám, keď zadanie zodpovedá jeho popisu.

Postup v práci: zadanie → `novy-test` → beh. Keď beh padne → `padnuty-test` (podľa potreby `najdi-logy`). Pri chybe systému → `novy-bug`, po oprave retest cez `novy-bug`. `zbal-session` kedykoľvek, keď kontext rastie.

## Štruktúra repozitára

```
.claude-plugin/marketplace.json   marketplace skilly-testera s dvomi pluginmi
plugins/
  tester/                         všeobecné skilly, hooky, návod vlastny-plugin
  tester-rest/                    skilly pre REST API, frameworky/, adaptery/, hooky
priklady/
  pozicovna/                      cvičný projekt pre tester (Python)
  kurty-api/                      cvičný projekt pre tester-rest (REST API)
settings/
  tester/, tester-rest/           vzory settings.json a settings.local.json na skopírovanie do .claude/ projektu
tests/                            nástroje repa: kontrola.ps1, adaptery.ps1, scenar.ps1
  skusky/                         skúšky skillov, vymyslené profily, vlastný projekt tímu
LICENSE                           Apache License 2.0
README.md                         rozcestník
ZACIATOCNIK.md                    prvý projekt krok za krokom
POKROCILY.md                      oprávnenia, hooky, pojmy, premenné, časť Len pre API
CONTRIBUTING.md                   úprava skillov a skúšok
```

## Ako prispieť

- Zmeny sa robia cez pull request, nie priamo do vetvy `main`. Každý pull request musí niekto schváliť.
- Pred každým zápisom spusti `pwsh -NoProfile -File tests/kontrola.ps1`.
- Ako pridať adaptér, vrstvu a skúšku je v [`CONTRIBUTING.md`](CONTRIBUTING.md).

## Bezpečnosť

Repozitár je verejný. Nepatria doň mená zákazníkov, projektov a osôb, interné URL, heslá, API kľúče, tokeny, interné dokumenty, osobné údaje ani reálne dáta z testovaných systémov. Token je heslo: patrí len do premennej prostredia. Podrobne je to v [`POKROCILY.md`](POKROCILY.md#bezpečnosť).
