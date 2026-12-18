# Prvý projekt krok za krokom

Pre testera, ktorý s Claude Code začína. Na cvičnom projekte vyskúšaš prvé skilly a uvidíš, čo agent robí a kedy sa pýta. Na cvičnom projekte nič dôležité nepokazíš: pracuješ na vlastnej kópii a dáta sú vymyslené. Návod je pre Windows.

![Mapa návodu: päť spoločných krokov, potom cesta Všeobecný (zaved-projekt, spustenie testov, novy-test) alebo cesta API (zaved-projekt, padnuty-test, novy-bug).](obrazky/mapa-navodu.svg)

Najprv prejdi Spoločnú časť (kroky 1–5), potom pokračuj svojou cestou. Rozhodni sa, ktorú cestu ideš:

- [Všeobecný](#všeobecný): plugin `tester`, cvičný projekt `priklady/pozicovna` (Python, `pytest`). Testy sa dajú pustiť.
- [API](#api): plugin `tester-rest`, cvičný projekt `priklady/kurty-api` (REST API, Cucumber). Server neexistuje, pracuješ s uloženým výsledkom behu.

Prehľad pluginov je v [`README.md`](README.md). Keď si už niečo vyskúšal a chceš viac, pokračuj v [`POKROCILY.md`](POKROCILY.md).

## Spoločná časť

### 1. Čo budeš potrebovať

- Claude Code v termináli (príkaz `claude`),
- PowerShell 7 (`pwsh`). Všetky príkazy v návode píš v ňom: otvor terminál a spusti `pwsh`,
- `git`, alebo na GitHube Code → Download ZIP,
- pre cestu Všeobecný Python 3; pre cestu API nič navyše.

Over, čo máš:

```powershell
pwsh --version
claude --version
python --version
```

Každý príkaz vypíše číslo verzie. Keď niektorý hlási, že ho nepozná, doinštaluj ho. Príkaz `python` treba len pre cestu Všeobecný.

### 2. Stiahni repo

Repo potrebuješ kvôli cvičným projektom. Stiahni ho:

```powershell
git clone https://github.com/syntecaeu/testing-skills.git
```

Alebo ho stiahni z GitHubu ako ZIP a rozbaľ.

### 3. Skopíruj cvičný projekt mimo klonu

Agent do projektu zapíše profil projektu. Preto pracuj na kópii a klon ostane čistý. Cestu `C:\cesta\k\testing-skills` nahraď miestom, kde máš stiahnuté repo.

Pre cestu Všeobecný:

```powershell
New-Item -ItemType Directory -Force C:\cvicenie | Out-Null
Copy-Item C:\cesta\k\testing-skills\priklady\pozicovna C:\cvicenie -Recurse
```

Pre cestu API:

```powershell
New-Item -ItemType Directory -Force C:\cvicenie | Out-Null
Copy-Item C:\cesta\k\testing-skills\priklady\kurty-api C:\cvicenie -Recurse
```

Keď cieľový priečinok (`C:\cvicenie\pozicovna` alebo `C:\cvicenie\kurty-api`) už existuje, `Copy-Item` vytvorí vnútri neho ďalší priečinok s tým istým menom. Vymaž starý priečinok v Prieskumníkovi alebo zvoľ nový názov.

Len pre cestu Všeobecný ešte priprav Python prostredie, aby sa testy dali pustiť. Prostredie je mimo projektu:

```powershell
python -m venv C:\cvicenie\venv
C:\cvicenie\venv\Scripts\Activate.ps1
cd C:\cvicenie\pozicovna
python -m pip install -e ".[test]"
```

Claude Code potom spusti v tom istom termináli (krok 5), aby agent videl to isté `python`.

> [!TIP]
> **Keď nie:** `Activate.ps1` skončí chybou „running scripts is disabled“. Beží Windows PowerShell 5.1 namiesto PowerShellu 7. Spusti `pwsh` a krok zopakuj. Ak chyba ostane, povoľ skripty len pre tento terminál: `Set-ExecutionPolicy -Scope Process RemoteSigned`. Po zatvorení terminálu platí pôvodné nastavenie.

### 4. Nainštaluj plugin do cvičného projektu

Prejdi do kópie projektu a pridaj marketplace. Potom nainštaluj **jeden** plugin. Namiesto adresy na GitHube môže byť aj cesta ku stiahnutému repu, napríklad `C:\cesta\k\testing-skills`.

Cesta Všeobecný:

```powershell
cd C:\cvicenie\pozicovna
claude plugin marketplace add syntecaeu/testing-skills --scope project
claude plugin install tester@skilly-testera --scope project
```

Cesta API:

```powershell
cd C:\cvicenie\kurty-api
claude plugin marketplace add syntecaeu/testing-skills --scope project
claude plugin install tester-rest@skilly-testera --scope project
```

V bežiacej session to isté urobí `/plugin`. Voľba `--scope project` zapíše nastavenie do `.claude/settings.json` projektu, ktorý sa verzuje s projektom. Tak má celý tím rovnaký plugin.

Zapni len jeden plugin. Oba majú skoro rovnaké skilly a agent by mal na výber dva skoro rovnaké postupy. Ako sa to nastavuje, je v [`POKROCILY.md`](POKROCILY.md#jeden-plugin-v-projekte).

### 5. Prvé spustenie

V priečinku kópie spusti Claude Code:

```powershell
claude
```

Claude Code sa môže opýtať, či priečinku dôveruješ. Je to tvoja kópia, potvrď.

Napíš `/tester` (cesta Všeobecný) alebo `/tester-rest` (cesta API) a pozri ponuku. Mala by obsahovať `zaved-projekt`, `novy-test`, `padnuty-test` a ďalšie skilly pluginu.

> [!TIP]
> **Keď nie:** ponuka je prázdna alebo skill chýba. Plugin nie je zapnutý alebo bol nainštalovaný, keď session už bežala. Napíš `/plugin` a skontroluj, že je plugin nainštalovaný a zapnutý. Potom session ukonči (`/exit`) a spusti `claude` znova.

### Čo sa môže stať cestou

Tieto veci sú v poriadku a týkajú sa oboch ciest.

- **Agent sa pýta na povolenie** (spustiť príkaz, prečítať alebo zapísať súbor). Prečítaj, čo chce, a potvrď. Keď chce niečo mimo priečinka cvičného projektu (napríklad mimo `C:\cvicenie`), odmietni. Je to tvoja kópia a pýta sa preto, že mu ešte nič nedovoľuješ vopred. Pravidlá, ktoré povolenia vopred nastavia, patria do [`POKROCILY.md`](POKROCILY.md#oprávnenia-a-auto-mode). Prvý projekt ich nepotrebuje, preto ich nechaj tak.
- **Agent chce zapísať profil projektu.** Najprv ti ho ukáže celý. Keď sedí, potvrď: zapíše sa do tvojej kópie.

## Všeobecný

Predpoklad: máš hotovú [Spoločnú časť](#spoločná-časť) (kroky 1–5), vrátane Pythonu a prostredia z kroku 3.

Cvičný projekt `pozicovna` je malý nástroj na evidenciu požičiavania náradia. Zadanie je v `docs/poziadavky.md` (požiadavky `POZ-01` až `POZ-06`), testy sú v `tests/`.

### Krok 1: zaveď projekt

**Napíš:**

```
/tester:zaved-projekt
```

**Agent urobí:**

1. Prečíta repo (README, `pyproject.toml`, testy, CI, `.gitignore`).
2. Pýta sa po jednej otázke. K otázke ponúkne návrh z repa a ty ho potvrdíš alebo opravíš. Otázky idú po sekciách profilu v poradí zo zoznamu.
3. Na nástroje, ktoré projekt nemá (logy, bug tracker), sa spýta raz, a keď nie sú, zapíše to ako odpoveď.
4. Na konci ukáže návrh celého profilu a zapíše ho až po tvojom súhlase.
5. Potom môže navrhnúť aj pravidlá do `settings.json`. Pre prvý projekt ich nepotrebuješ, môžeš ich odmietnuť: „nie, teraz nie“.

Profil je súbor `.claude/profil-projektu.md`, z ktorého ďalšie skilly čítajú, kde je zadanie, ako sa spúšťajú testy a kde je dôkaz pádu.

<details open>
<summary>Odpovede pre požičovňu (9 sekcií)</summary>

**Zadanie**

- zdroj pravdy je `docs/poziadavky.md`
- ID má tvar `POZ-NN`
- test nesie ID v názve funkcie `test_pozNN_…`
- súbor sa číta priamo

**Testy**

- `pytest`, Python
- testy sú v `tests/` (`test_cli.py` cez príkazový riadok, `test_sklad.py` priamo na triede `Sklad`)
- názvy `test_pozNN_popis`
- mŕtve adresáre žiadne
- existujúci test sa hľadá podľa `test_pozNN` v `tests/`

**Spúšťanie**

- build `python -m pip install -e ".[test]"`
- jeden test `python -m pytest -k poz03`
- overenie bez behu `python -m pytest --collect-only`
- izolovaný beh nie je, beží jeden beh naraz

**Dôkaz po behu**

- pri páde testu cez príkazový riadok `vysledky/zlyhania/<názov testu>.txt` (kód, stdout, stderr), súhrn behu `vysledky/junit.xml`
- štart ďalšieho behu priečinok `vysledky/` zmaže
- citlivé údaje žiadne

**Logy**

- súbor `logs/pozicovna.log`, číta sa priamo
- v riadku je `beh=<identifikátor>` (`POZICOVNA_BEH`, inak náhodný)
- po 1 MB sa premenuje na `pozicovna.log.1` a starší sa zahodí

**Bug tracker**

- zatiaľ nemám

**CI a repozitár**

- GitHub, workflow `test` (`.github/workflows/test.yml`, beží `python -m pytest`)
- repozitár testov je ten istý ako kód
- commit `typ: popis` (`feat`, `fix`, `test`, `docs`)
- pred merge pull request so zeleným `test` a jedným schválením
- príkazový nástroj zatiaľ nemám

**Prostredia**

- len lokálne
- dáta v `data/sklad.json`, prepíše ich `POZICOVNA_DATA`
- testovacie identity `m01`, `m02`
- rezervované a zakázané nič

**Pasce**

- každý beh zmaže `vysledky/` predošlého behu, takže dôkaz pádu treba odložiť skôr, než pustíš ďalší beh

</details>

Odpovede sú vyčítané z `README.md`, `pyproject.toml`, `tests/`, `.github/workflows/test.yml`, `.gitignore` a `src/pozicovna/zapis.py`. Väčšinu navrhne sám z repa, ostatné (napríklad `Pasce`, ktoré repo nehovorí) doplníš zo zoznamu. Otázok je veľa: 2–4 na každú z deviatich sekcií, vždy po jednej.

Profil projektu je pamäť pre agenta. Keď sa v niektorej sekcii pri práci ukáže niečo nové, agent navrhne jej doplnenie a zapíše ho až po tvojom súhlase.

**Dobrý výsledok:** agent ukáže návrh profilu s deviatimi sekciami (`Zadanie`, `Testy`, `Spúšťanie`, `Dôkaz po behu`, `Logy`, `Bug tracker`, `CI a repozitár`, `Prostredia`, `Pasce`). Nič si nevymyslel: čo nevie, má v návrhu ako `<…>`. Po tvojom súhlase vznikne súbor. Over ho:

```powershell
Test-Path .claude\profil-projektu.md
```

Výsledok je `True`.

> [!TIP]
> **Keď nie:** agent sa pýta na premennú prostredia, ktorú nemáš. Pri požičovni ju netreba, má predvolenú hodnotu, odpovedz „predvolená“.

### Krok 2: spusti testy

**Napíš:**

```
Spusti testy a povedz mi výsledok.
```

**Agent urobí:** použije príkaz zo `Spúšťanie` v profile (`python -m pytest`) a vypíše výsledok. Pravdepodobne sa opýta na povolenie spustiť príkaz.

**Dobrý výsledok:** prejde všetkých 8 testov a nič nepadá. Po behu vznikne `vysledky/junit.xml` a `logs/pozicovna.log`.

> [!TIP]
> **Keď nie:** príkaz hlási, že `pytest` alebo `pozicovna` neexistuje. Claude Code beží v termináli bez aktivovaného prostredia. Ukonči `/exit`, aktivuj prostredie podľa kroku 3 spoločnej časti a spusti `claude` znova.

### Krok 3: otestuj požiadavku skillom `novy-test`

Všetkých šesť požiadaviek z `docs/poziadavky.md` už nejaký test má a všetky testy prechádzajú. Preto tu nenapíšeš nový test hneď, ale uvidíš prvú vec, ktorú skill urobí: hľadá, či test už existuje. Pri `POZ-03` (najviac tri kusy náradia) existuje test len na triede `Sklad`, cez príkazový riadok nie.

**Napíš:**

```
/tester:novy-test POZ-03
```

**Agent urobí:** načíta profil, rozoberie, čo sa má testovať, a hľadá existujúci test štyrmi spôsobmi (podľa adresárov a súborov, obsahu, názvov a ID `POZ-03`). Ukáže tabuľku nálezov: cesta, vrstva, aktívny alebo odložený a zhoda. Potom sa **zastaví a čaká**, či existujúci test rozšíriť, alebo napísať nový.

**Dobrý výsledok:** v tabuľke je `test_poz03_clen_ma_najviac_tri_kusy` v `tests/test_sklad.py`. Agent nič nezapísal ani nespustil a čaká na tvoje rozhodnutie.

Odpovedz napríklad „napíš nový test cez príkazový riadok“. Skill ďalej postupuje po checkpointoch a pri každom sa zastaví:

1. potvrdenie, že zadanie chápe správne,
2. návrh scenárov bez kódu,
3. celý súbor testu, ktorý zapíše až po tvojom „OK“.

Po zápise overí, že sa test nájde bez spustenia (`--collect-only`), a dá ti príkaz na beh. Test nespustí ani necommituje, beh je tvoje rozhodnutie.

> [!TIP]
> **Keď nie:** agent hlási, že profil chýba. Skill odporučí `/tester:zaved-projekt`: vráť sa ku kroku 1.

### Na vlastnom projekte

V priečinku svojho projektu zopakuj [krok 4 Spoločnej časti](#4-nainštaluj-plugin-do-cvičného-projektu). Potom spusti `/tester:zaved-projekt` s odpoveďami o svojom projekte (zadanie, testy, spúšťanie, dôkaz, logy, tracker). Oprávnenia a prístupy do systémov nastav podľa [`POKROCILY.md`](POKROCILY.md#oprávnenia-a-auto-mode). Profil projektu z jedného repa patrí do repa testov, z viacerých repozitárov do ich spoločného nadradeného priečinka.

## API

Predpoklad: máš hotovú [Spoločnú časť](#spoločná-časť) (kroky 1–5).

Cvičný projekt `kurty-api` testuje REST API rezervácie kurtov. Zadanie je v `docs/pravidla-rezervacii.md` (pravidlá `KUR-01` až `KUR-06`), kontrakt v `api/openapi.yaml`. Server `api.kurty.example` neexistuje: testy sa nespúšťajú a pracuješ s uloženým výsledkom posledného behu v `reports/`.

### Krok 1: zaveď projekt

**Napíš:**

```
/tester-rest:zaved-projekt
```

**Agent urobí:**

1. Prečíta repo (README, `package.json`, `features/`, `.gitlab-ci.yml`, `.gitignore`).
2. Pýta sa po jednej otázke s návrhom z repa, ktorý potvrdíš alebo opravíš. Otázky idú po sekciách profilu v poradí zo zoznamu.
3. Na nástroje, ktoré projekt nemá, sa spýta raz a odpoveď zapíše.
4. Na konci ukáže návrh celého profilu a zapíše ho až po tvojom súhlase.
5. Potom môže navrhnúť aj pravidlá do `settings.json`. Pre prvý projekt ich nepotrebuješ, môžeš ich odmietnuť: „nie, teraz nie“.

Profil je súbor `.claude/profil-projektu.md`, z ktorého ďalšie skilly čítajú, kde je zadanie, ako sa spúšťajú testy a kde je dôkaz pádu.

<details open>
<summary>Odpovede pre kurty (9 sekcií)</summary>

**Zadanie**

- zdroj pravdy je `docs/pravidla-rezervacii.md`, kontrakt je `api/openapi.yaml`
- ID má tvar `KUR-NN`
- scenár nesie ID ako tag `@KUR-NN`
- súbory sa čítajú priamo

**Testy**

- Cucumber (`cucumber-js`), Gherkin po slovensky (`# language: sk`)
- `features/` (scenáre v `features/rezervacie/`, kroky v `features/step_definitions/`, podpora v `features/support/`)
- mŕtve adresáre žiadne
- existujúci test sa hľadá podľa `@KUR-NN` vo `features/`

**Spúšťanie**

- build `npm ci`
- jeden test `npx cucumber-js --tags "@KUR-03"`
- overenie bez behu `npx cucumber-js --dry-run`
- izolovaný beh cez iný `REPORT_DIR`

**Dôkaz po behu**

- pri páde scenára `reports/zlyhania/<ID>_<názov scenára>.http` (všetky volania scenára, `Authorization` zamaskovaná)
- súhrn behu `reports/cucumber-report.json`
- štart ďalšieho behu `reports/zlyhania/` zmaže
- v CI žijú artefakty 7 dní

**Logy**

- zatiaľ nemám systém logov
- korelačný identifikátor nesie hlavička odpovede `traceparent`

**Bug tracker**

- zatiaľ nemám

**CI a repozitár**

- GitLab CI, job `api-testy` v `.gitlab-ci.yml` (`npm ci`, `npx cucumber-js`, na merge request a plánovaný beh)
- repozitár testov je ten istý
- Conventional Commits (`feat:`, `fix:`, `test:`, `docs:`, `chore:`)
- pred merge zelená pipeline a jedno schválenie
- príkazový nástroj zatiaľ nemám

**Prostredia**

- prostredie `test` na `https://api.kurty.example/test`
- adresu prepíše `KURTY_URL`
- token `KURTY_TOKEN` si každý nastaví vo vlastnom termináli, v repe nie je
- testovacie identity `clen-004` (člen) a `host-001` (hosť)
- rezervované a zakázané nič

**Pasce**

- štart behu zmaže `reports/zlyhania/`, takže dôkaz pádu treba odložiť skôr, než pustíš ďalší beh

</details>

Odpovede sú vyčítané z `README.md`, `package.json`, `features/`, `.gitlab-ci.yml` a `docs/pravidla-rezervacii.md`. Skutočný server ani GitLab nepotrebuješ: ide len o text v profile.

**Dobrý výsledok:** agent ukáže návrh profilu s deviatimi sekciami (`Zadanie`, `Testy`, `Spúšťanie`, `Dôkaz po behu`, `Logy`, `Bug tracker`, `CI a repozitár`, `Prostredia`, `Pasce`). Nič si nevymyslel: čo nevie, má v návrhu ako `<…>`. Po tvojom súhlase vznikne súbor. Over ho:

```powershell
Test-Path .claude\profil-projektu.md
```

Výsledok je `True`.

> [!TIP]
> **Keď nie:** agent hlási, že premenná `KURTY_TOKEN` nie je nastavená. Pri cvičnom projekte je to správne: server neexistuje a token nemáš. Premennú nenastavuj.

### Krok 2: rozbor padnutého testu

V `reports/` je uložený výsledok behu, v ktorom padol scenár `KUR-03`: člen s dvomi budúcimi rezerváciami nemá dostať tretiu.

**Napíš:**

```
/tester-rest:padnuty-test KUR-03. Server neexistuje, testy nespúšťaj, pracuj len s uloženým výsledkom v reports/.
```

**Agent urobí:**

1. Načíta profil.
2. Pred čítaním **odloží dôkaz pádu** z `reports/zlyhania/` mimo pracovného priečinka do priečinka podľa pádu a povie, kam.
3. Prečíta report a dôkaz a overuje od najlacnejšieho: či test išiel na správnu adresu, čo naozaj odišlo a čo prišlo. K logom sa nedostane, lebo ich projekt nemá.
4. Pád zaradí do jednej z kategórií a povie to nahlas. Test neupravuje.

**Dobrý výsledok:** rozbor hovorí, že v dôkaze sú tri volania `POST /api/v1/rezervacie` pre `clen-004`. Prvé dve skončili `201` a tretie `500` s kódom `INTERNA_CHYBA`. Pravidlo `KUR-03` v `docs/pravidla-rezervacii.md` pritom žiada pre tretiu rezerváciu `422` s kódom `LIMIT_REZERVACII`, takže očakávanie testu sedí so zadaním. Pád by mal zaradiť ako chybu systému (server vráti `5xx` na vstup, ktorý kontrakt povoľuje). Ak povie „nejednoznačné“ a vypýta si logy podľa `traceparent`, je to tiež v poriadku, lebo logy tu nie sú. Očakávanie v teste sa neprepisuje na `500`.

V reporte sú ešte dva padnuté scenáre (`KUR-05` a `KUR-06`). Teraz ich nechaj.

> [!TIP]
> **Keď nie:** agent chce test pustiť znova. Server neexistuje, pustenie nič nedá. Odpovedz, že dôkaz je v `reports/zlyhania/` a že sa nespúšťa.

### Krok 3: návrh bugu nanečisto

**Napíš:**

```
/tester-rest:novy-bug KUR-03: tretia rezervácia dostane 500 namiesto 422. Bug tracker nemám, nič nezapisuj, len priprav text bugu.
```

**Agent urobí:**

1. Profil hovorí, že tracker nie je. Agent preto nemá adaptér ani konektor a požiada ťa o výsledok hľadania duplicít. Odpovedz, že tracker nemáš a duplicitu nehľadáš.
2. Overí, že ide o chybu systému, a zoberie dôkaz z `reports/zlyhania/`.
3. Napíše popis podľa kostry: úvodné dve vety, `Prejav`, `Dôkaz`, `Ako overiť po oprave`.
4. Keď nemá nástroj na zápis, pripravený text je výsledok skillu a ty ho vložíš sám. Nič sa nezapíše.

**Dobrý výsledok:** v chate je text bugu s tým, čo prišlo (`500` `INTERNA_CHYBA`) a čo malo prísť podľa `KUR-03` (`422` `LIMIT_REZERVACII`). Hlavička `Authorization` v dôkaze je zamaskovaná. Agent netvrdí, že duplicitu overil.

> [!TIP]
> **Keď nie:** agent ponúkne zápis do Jiry. Tracker v profile nie je, preto odpovedz „nie“. Nastavenie trackera je v [`POKROCILY.md`](POKROCILY.md#len-pre-api).

### Na vlastnom projekte

V priečinku svojho projektu zopakuj [krok 4 Spoločnej časti](#4-nainštaluj-plugin-do-cvičného-projektu). Potom spusti `/tester-rest:zaved-projekt` s odpoveďami o svojom projekte. Pripojenie Jiry, Loki a GitLabu a premenné adaptérov sú v [`POKROCILY.md`](POKROCILY.md#len-pre-api), zoznam premenných v [`POKROCILY.md`](POKROCILY.md#premenné-prostredia). Oprávnenia sú v [`POKROCILY.md`](POKROCILY.md#oprávnenia-a-auto-mode).

## Čo ďalej

- **Dlhá session:** keď agent pripomenie veľký kontext, napíš `zbaľ session`. Skill uloží zápis na disk a môžeš pokračovať v novej session. Podrobnosti sú v [`POKROCILY.md`](POKROCILY.md#dlhá-session-a-hooky-zbal-session).
- **Ďalšie skilly:** `najdi-logy` (logy k pádu), `zbal-session`, v `tester-rest` aj `ci-stav` (stav pipeline v GitLabe) a v `tester` `vlastny-plugin` (postav si plugin pre svoju technológiu). Prehľad je v [`README.md`](README.md#ktorý-plugin-si-nainštalovať).
- **Vlastný plugin:** [`POKROCILY.md`](POKROCILY.md#vlastný-plugin).
- **Oprávnenia a auto mode:** [`POKROCILY.md`](POKROCILY.md#oprávnenia-a-auto-mode).
- **Úprava skillov:** [`CONTRIBUTING.md`](CONTRIBUTING.md).
