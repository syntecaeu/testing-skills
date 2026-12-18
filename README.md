# Skilly pre AI agenta v testovaní softvéru

Repozitár prenáša do ďalších projektov to, čo sa osvedčilo pri práci s AI agentom (Claude Code) v testovaní: hotové skilly, nastavenie oprávnení pre auto mode a návod, ako si z toho postaviť vlastný plugin. Skilly sú postupy krok za krokom, od zadania cez test a pitvu pádu až po nahlásený bug.

Repozitár je určený testerom a tímom, ktoré s agentom začínajú. Postupy sú obyčajný text, takže princípy sa dajú preniesť aj k inému agentovi. Líšia sa príkazy a názvy súborov.

Repozitár je marketplace `skilly-testera` s dvomi pluginmi:

- **`tester`**: všeobecné skilly, ktoré nezávisia od technológie, a návod `/tester:vlastny-plugin`, podľa ktorého si tím postaví plugin pre svoju technológiu a nástroje;
- **`tester-rest`**: hotový plugin pre integračné testovanie REST API (Cucumber s Gherkinom, Grafana Loki, Jira Cloud, GitLab CI). Vznikol z `tester` podľa toho návodu.

> [!NOTE]
> Skilly vznikli pri integračnom testovaní REST API. Skúšky skillov bežia na malých vymyslených projektoch v tomto repe. Na iných technológiách zatiaľ vyskúšané nie sú.

## Kde začať

| | Všeobecný tester (`tester`) | API tester (`tester-rest`) |
|---|---|---|
| **Začínam s Claude Code** | [`ZACIATOCNIK.md`](ZACIATOCNIK.md#spoločná-časť) → Všeobecný | [`ZACIATOCNIK.md`](ZACIATOCNIK.md#spoločná-časť) → API |
| **Základy už viem** | [`POKROCILY.md`](POKROCILY.md) | [`POKROCILY.md`](POKROCILY.md) + časť [Len pre API](POKROCILY.md#len-pre-api) (Jira, Loki, GitLab CI) |
| **Upravujem skilly** | [`CONTRIBUTING.md`](CONTRIBUTING.md) | [`CONTRIBUTING.md`](CONTRIBUTING.md) |

## Čo tester robí

![Päť krokov práce testera v rade, pod nimi štyri systémy s príkladmi nástrojov a pás s AI agentom, ktorý dosiahne na všetky štyri.](obrazky/pat-krokov-styri-systemy.svg)

<details>
<summary>Textová podoba</summary>

Tester robí päť krokov:

1. **Požiadavka** – analytik a architekt ju zapíšu.
2. **Scenár** – pozitívny aj negatívny.
3. **Beh** – spustenie a vyhodnotenie.
4. **Bug** – keď niečo nesedí.
5. **Retest** – po oprave zavrieť, alebo znova otvoriť.

Každý krok je v inom systéme a veľa času padne na hľadanie a prepínanie:

| Čo | Kde býva (príklady) |
|----|---------------------|
| Zadanie | Confluence, SharePoint, Azure DevOps, modelovací nástroj |
| Kód a testy | GitLab, GitHub, Bitbucket |
| Logy | Grafana Loki, Kibana, Splunk |
| Bugy | Jira, Azure Boards, GitLab Issues |

</details>

Agent dosiahne na všetky štyri miesta. Zdroj pravdy je pritom vždy zadanie, nie posledný beh: očakávanie sa nikdy neprepisuje na nameranú hodnotu, inak test prestane merať.

## Princípy

Osem pravidiel, na ktorých skilly stoja. Podrobne sú v skilloch a v [`POKROCILY.md`](POKROCILY.md).

![Osem princípov práce s AI agentom v testovaní, pri každom heslo a jeden riadok.](obrazky/principy.svg)

<details>
<summary>Textová podoba</summary>

1. **Token je heslo** – patrí len do premennej prostredia.
2. **Pravidlo do `CLAUDE.md`, postup do skillu** – práva podľa vratnosti.
3. **Malý kontext** – hľadaj pred čítaním, nová téma = nová session, dlhú zbaľ.
4. **Zdroj pravdy je zadanie** – očakávanie sa neprepisuje na nameranú hodnotu.
5. **Kontrola vstupu pred testom** – očakávaj vlastnosť, nie odpísanú hodnotu.
6. **Najprv odlož dôkaz** – potom overuj od najlacnejšieho.
7. **Kandidáta na duplicitu prečítaj celého** – nie len názov.
8. **Mechanizmus hore** – bug pomenuje príčinu hneď v názve a v prvej vete; komponent hovorí, kam oprava patrí.

</details>

## Ktorý plugin si nainštalovať

| Testujete | Plugin | Čo potom |
|-----------|--------|----------|
| REST API (Cucumber, Loki, Jira Cloud, GitLab CI alebo podobné) | `tester-rest` | `/tester-rest:zaved-projekt`, potom skilly priamo. Iný nástroj logov, bugov alebo CI potrebuje vlastný adaptér |
| inú technológiu (GUI, iný framework, iné nástroje) | `tester` | `/tester:zaved-projekt`, potom skilly vo všeobecnej podobe. `/tester:vlastny-plugin` postaví plugin pre vašu technológiu |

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

![Ktorý skill kedy: zadanie, novy-test, beh; keď beh padne padnuty-test, novy-bug, oprava a retest; zaved-projekt raz na začiatku, zbal-session kedykoľvek.](obrazky/ktory-skill-kedy.svg)

<details>
<summary>Textová podoba</summary>

1. `zaved-projekt` raz na začiatku.
2. Zadanie → `novy-test` → beh.
3. Keď beh padne → `padnuty-test`, podľa potreby `najdi-logy`.
4. Pri chybe systému → `novy-bug`, po oprave retest cez `novy-bug`.
5. `zbal-session` kedykoľvek, keď kontext rastie.

</details>

## Dobrý bug

Popis chyby píše skill `novy-bug` podľa kostry. Vedúci číta v zozname len názov a v notifikácii vidno len úvodnú vetu, preto je mechanizmus hore.

![Kostra popisu chyby zhora nadol: názov, úvodná a druhá veta, Prejav, Dôkaz, Ako overiť po oprave; bokom pole Komponent.](obrazky/kostra-bugu.svg)

<details>
<summary>Textová podoba</summary>

- **Názov:** `<časť systému, verzia> - <čo nefunguje, pomenované mechanizmom, nie príznakom>`.
- **Úvodná veta:** čo sa deje a aký je mechanizmus. **Druhá veta:** na čom je to zmerané, čo padá dnes a čo je len riziko, a z toho priorita.
- **`Prejav`:** čo test poslal alebo zavolal a čo systém vrátil; tabuľka variant, očakávané, skutočné.
- **`Dôkaz`:** najviac dve vety o technike s istotou v zátvorke (dokázané alebo pravdepodobné) a jeden krátky útržok.
- **`Ako overiť po oprave`:** jedna veta a konkrétny test alebo príkaz.
- **Pole Komponent:** kam oprava patrí, nie kde to padlo.

</details>

Celá kostra aj s tým, čo do popisu nepatrí, je v [`bug-kostra.md`](plugins/tester/skills/novy-bug/assets/bug-kostra.md).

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
obrazky/                          obrázky k návodom (SVG)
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
