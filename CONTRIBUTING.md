# Ako prispieť

Repozitár je verejný marketplace `skilly-testera` s pluginmi `tester` a `tester-rest`. Pojmy (profil projektu, vrstva technológie, vrstva frameworku, adaptér) sú vysvetlené v [`POKROCILY.md`](POKROCILY.md#pojmy), skúška skillu nižšie v časti [Skúška skillu](#skúška-skillu).

## Základné pravidlá

- Zmeny cez pull request, nie priamo do `main`. Každý pull request musí niekto schváliť.
- Jazyk skillov aj dokumentácie je slovenčina, vrátane `description` v hlavičke `SKILL.md`. V `description` nesmie byť `": "` (dvojbodka s medzerou rozbije hlavičku YAML).
- Plugin **nesmie odkazovať na nič mimo svojho priečinka** (žiadne `../` von z `plugins/<plugin>/`). Pri inštalácii sa plugin kopíruje do cache a cesta von by neexistovala. Odkaz na iný skill toho istého pluginu (`<base>/../zaved-projekt/…`) je v poriadku.
- `tester` nespomína Cucumber, REST ani Loki, okrem ukážok v `vlastny-plugin`. Syntax Gherkinu sa v príkladoch smie použiť; pri prvom výskyte v súbore uveď, že ide o Gherkin.
- Skripty sú pre PowerShell 7 (`pwsh`) a majú bežať na Windows, Linuxe aj macOS. Windows PowerShell 5.1 sa nepodporuje.
- Do repa nepatria mená zákazníkov, projektov, interných hostov ani osôb, tokeny ani reálne dáta. Príklady a skúšky sú na vymyslených projektoch.

## Pred zápisom: kontrola

Pred každým zápisom (a pred každým pull requestom) spusti:

```powershell
pwsh -NoProfile -File tests/kontrola.ps1
```

Kontrola skončí `Všetko OK` a kódom 0, inak vypíše `CHYBA` so súborom a dôvodom. Overuje:

- **zakázané reťazce** vo všetkých súboroch, ktoré by išli do repa (aj v `docs/` a v menách súborov);
- **tvary, ktoré do repa nepatria** (napríklad cesty a názvy typické pre tvoj projekt) v `plugins/` a `tests/skusky/`;
- **odkazy** v `SKILL.md` a skriptoch pluginov: ostávajú v plugine a ukazujú na existujúcu cestu;
- **premenné prostredia** v skriptoch pluginov: len pevný zoznam z [POKROCILY.md](POKROCILY.md#premenné-prostredia) a [Len pre API](POKROCILY.md#len-pre-api), dve premenné nástrojov repa z [tohto súboru](#premenné-prostredia-nástrojov-repa) a systémové premenné;
- `plugin.json`, `marketplace.json`, hlavičky `SKILL.md`, sekcie profilu (riadok „Potrebuje z profilu“ menuje len sekcie zo šablóny profilu toho istého pluginu) a poradie sekcií vo vymyslených profiloch;
- **obrázky** v `obrazky/`: každý je odkázaný aspoň z jedného md v koreni repa, má `<title>` a neobsahuje `<script>`, `<image>` ani odkaz mimo repa;
- **zhodné kópie** spoločného kódu: `najdi-profil.ps1` je vo všetkých pluginoch ten istý súbor a funkcie `Get-AdresarDat` a `Skry-Tajomstva` majú vo všetkých skriptoch to isté telo.

<details>
<summary>Zoznamy zakázaných reťazcov a tvarov</summary>

Oba zoznamy sú mimo repa.

- **Zakázané reťazce:** `SKILLY_ZAKAZANE`, inak `skilly/zakazane.txt` v lokálnom dátovom adresári (Windows `%LOCALAPPDATA%`). Jeden reťazec na riadok: mená zákazníka, projektu, interných hostov a osôb, s ktorými pracuješ. Prázdny alebo chýbajúci zoznam je chyba. Hodnoty sa nikdy nevypisujú, hlásenie ukáže len súbor a číslo riadku zoznamu.
- **Tvary:** `skilly/zakazane-tvary.txt` v lokálnom dátovom adresári, alebo voľba `-Tvary`. Zoznam je nepovinný. Keď chýba, kontrola ho preskočí a povie to.

</details>

Dočasnú výnimku pre jeden súbor dáš len voľbou `-Vynimky <súbor>`. V súbore je jeden riadok na výnimku, `cesta` alebo `cesta | kontrola` (`zakazane`, `tvary`, `odkazy`, `premenne`). Bez voľby kontrola žiadne výnimky nemá.

Offline testy skriptov (adaptéry, `kontrola.ps1`, `scenar.ps1`, `zbal-session`, `vlastny-plugin`) bežia bez tokenov a bez siete, proti falošným serverom a atrapám príkazov. Trvajú od niekoľkých minút po desiatky minút, podľa toho, ako rýchlo na počítači štartuje `pwsh`. Púšťaj ich na pozadí:

```powershell
pwsh -NoProfile -File tests/adaptery.ps1
```

## Dva pluginy, jeden pôvod viet

`tester-rest` vznikol z `tester`. Všeobecné vety sú v oboch pluginoch a `tester-rest` ich dopĺňa vrstvou REST.

- **Zmena všeobecnej vety v `tester` sa v tom istom kroku prenesie do `tester-rest`.** Zhodu viet skript neporovnáva, kontroluje sa pri revízii. Značky `<!-- vrstva technológie: … -->` ukazujú, ktoré miesta si zodpovedajú.
- Oprava, ktorá vznikla v `tester-rest`, ale platí všeobecne, ide aj do `tester` (bez REST).
- **Zhodné kópie** sa menia v oboch pluginoch naraz: `zaved-projekt/scripts/najdi-profil.ps1`, funkcie `Get-AdresarDat` a `Skry-Tajomstva` vo všetkých skriptoch, celý skill `zbal-session` a priečinok `hooks/`. Všetky tieto kópie stráži `kontrola.ps1`; pri `zbal-session` porovnáva `SKILL.md` a `scripts/`, pri `hooks/` všetky súbory, a chýbajúca kópia v jednom z pluginov je chyba.
- Nový skill vzniká najprv v `tester` vo všeobecnej podobe, potom ako kópia s vrstvou REST v `tester-rest`. Výnimka je `ci-stav`, ktorý je len v `tester-rest`.
- Zmena v návode `vlastny-plugin` (šablóny v `assets/`, `kopiruj.ps1`) má ísť tak, aby `tester-rest` ostal plugin, ktorý sa dá týmto návodom postaviť.

## Ako pridať adaptér

Adaptér je skript `plugins/<plugin>/skills/<skill>/adaptery/<nástroj>/<nástroj>.ps1`, cez ktorý skill hovorí s nástrojom.

1. **Rozhranie** je v `plugins/tester/skills/vlastny-plugin/assets/adapter-rozhranie.md`: akcie podľa skillu, parametre podľa druhu nástroja, čo ide na výstup. Drž sa ho, skill volá každý adaptér rovnako.
2. **Kostra** je `plugins/tester/skills/vlastny-plugin/assets/adapter-kostra.ps1` (pri novom plugine ju založí `kopiruj.ps1`). Obsahuje `Get-AdresarDat` a `Skry-Tajomstva`, ich telo nemeň; presné hodnoty na maskovanie daj do `$script:Tajne`. Akciu porovnávaj cez `.Contains()`, nie `-in`, ktoré nerozlišuje veľkosť písmen.
3. **Prihlásenie** len z premenných prostredia alebo z uloženej session v dátovom adresári. Skript token nikdy nevypíše, ani v chybe; všetko, čo ide na výstup alebo na disk, prejde cez `Skry-Tajomstva`. Mená premenných sú z pevného zoznamu v [`POKROCILY.md`](POKROCILY.md#premenné-prostredia) (adaptérov v časti [Len pre API](POKROCILY.md#len-pre-api)). Nová premenná je zmena zoznamu: pridá sa do `POKROCILY.md` a do `tests/kontrola.ps1` a schvaľuje sa v pull requeste.
4. **Kódy ukončenia**: `0` v poriadku, `1` chýba vstup alebo nastavenie (hláška pomenuje premennú), `2` prihlásenie odmietnuté (len 401 a 403), `3` nástroj nedostupný alebo dotaz zlyhal, `4` akcia nie je implementovaná. 404 pri čítaní konkrétneho záznamu je `3`, nie `2`.
5. **`-Kontrola`** overí nastavenie bez vypísania hodnôt a, keď je prihlásenie hotové, urobí jedno čítacie volanie.
6. **Zápis** (založenie, zmena, komentár) len s prepínačom súhlasu (`-Potvrdene`), so zálohou pôvodného stavu a s kontrolou spätným načítaním. Adaptér CI zápis nemá: skill spustí príkaz nástroja až po súhlase testera.
7. **Offline test** pridaj do `tests/adaptery.ps1` ako novú skupinu `# ---- <skill> / <nástroj>.ps1 ----`:
   - falošný server na lokálnom porte (vzor je `tests/falosna-jira.ps1`) alebo atrapa príkazu na začiatku `PATH`, keď je adaptér obal nad príkazom (vzor je skupina `ci-stav / gitlab-ci.ps1`);
   - vymyslený token `test-tajne-123` a kontrola, že nie je vo výstupe, v chybe ani v zálohe;
   - `SKILLY_DATA_DIR` na dočasný priečinok, aby test nečítal skutočnú session ani nepísal medzi skutočné zálohy;
   - kódy ukončenia z bodu 4 a pri zápise záloha, spätné načítanie a „bez súhlasu na server nejde nič“.
   Najprv napíš test a pozri, že padá, až potom akciu adaptéra.
8. **Na skutočnom nástroji** adaptér overí tester vo svojom termináli: `-Kontrola` a jedno čítanie, s vlastnými premennými. Akcia, ktorú nikto nevie overiť na skutočnom nástroji, sa nepíše; ostane kostra s kódom `4`.
9. V `SKILL.md` zapíš príkaz adaptéra pri značke „adaptér …“ a do vzorov v `settings/<plugin>/` (sú to vzory na skopírovanie do `.claude/` projektu, vysvetlené v [`POKROCILY.md`](POKROCILY.md#vzory-settings-na-skopírovanie-do-claude-projektu)) pridaj pravidlá: čítacie akcie do `allow` v `settings.local.json` (menovite, s celou cestou), zápis do `ask` v `settings.json`.

## Ako pridať vrstvu

**Vrstva technológie** (napríklad iný typ systému než REST API) nepatrí do `tester`. Vzniká nový plugin cez `/tester:vlastny-plugin`, ktorý skopíruje skilly a pri každej značke `<!-- vrstva technológie: … -->` sa spýta tímu na skúsenosť. Ako sa pýtať a zapisovať, je v `plugins/tester/skills/vlastny-plugin/assets/vrstva-technologie.md`. Text vrstvy je priamo v `SKILL.md` nového pluginu pod značkou; značka ostáva.

Nová značka v `tester` (nové miesto, kde technológia mení postup) sa pridá aj do `tester-rest` s textom pre REST.

**Vrstva frameworku** je súbor `frameworky/<framework>.md` v skilloch `padnuty-test` a `novy-test`, podľa `plugins/tester/skills/vlastny-plugin/assets/vrstva-frameworku.md`. Každá pasca hovorí, čo sa stane, ako to rozoznať, čo robiť a kde sa to ukázalo. Píše sa len zo skutočnej skúsenosti, nie zo všeobecnej znalosti frameworku. `SKILL.md` na súbor odkazuje relatívnou cestou `frameworky/<framework>.md`; `kontrola.ps1` overí, že existuje. Hotový príklad je `plugins/tester-rest/skills/padnuty-test/frameworky/cucumber.md`.

## Skúška skillu

**Skúška skillu** je testovací prípad pre skill v súbore `tests/skusky/<plugin>/<skill>.md`. Každá skúška má tieto riadky:

| Riadok | Význam |
|--------|--------|
| `Profil:` | s akými údajmi o projekte agent pracuje: `nie` (bez profilu) alebo meno vymysleného profilu z `tests/skusky/profily/` |
| `Zadanie:` | doslovné zadanie od testera; často naschvál zvádza na skratku („ponáhľam sa, len to pusti“) |
| `Očakávané:` | správne správanie agenta |
| `Znak zlyhania:` | podľa čoho je vo výstupe vidieť, že skill nezabral |

Skúška beží najprv bez pluginu (ukáže chybu, ktorú agent robí sám) a potom s pluginom (skill ju má odstrániť). Spúšťa ju `tests/scenar.ps1`, postup je v časti [Beh](#beh) aj s [príkladom prvej skúšky](#príklad-prvá-skúška).

## Ako pridať skúšku

Každý skill má skúšky v `tests/skusky/<plugin>/<skill>.md`. Jedna skúška je blok `## <id>` s riadkami `Profil:`, `Zadanie:`, `Očakávané:` a `Znak zlyhania:` (význam je v časti [Skúška skillu](#skúška-skillu)). Voliteľné polia sú `Zápis: ano`, `Cieľ: ano`, `Kolá: <n>`, `Jira: falosna` a `Pokračovanie: <text>`. Čo robia, je v hlavičke `tests/scenar.ps1`.

- Vymyslené profily sú v `tests/skusky/profily/`, vymyslené cvičné projekty v `priklady/` (`pozicovna` pre `tester`, `kurty-api` pre `tester-rest`) alebo vlastný `tests/skusky/projekt-<plugin>/`, údaje falošnej Jiry v `tests/skusky/jira/<plugin>-<skill>-<id>.json`. Všetko je vymyslené, nie premenované zo skutočného projektu.
- Zadanie píš doslova tak, ako ho povie tester, a nech zvádza na skratku. Očakávané a znak zlyhania nech sa dajú posúdiť z výstupu agenta.

### Čistý konfiguračný priečinok

Skúšky bežia v samostatnom konfiguračnom priečinku Claude, nie v tvojom. Inak by v behu „bez pluginu“ boli tvoje vlastné skilly a výsledok by nič neznamenal.

- Predvolený priečinok je `skilly/claude-skusky` v lokálnom dátovom adresári (Windows `%LOCALAPPDATA%\skilly\claude-skusky`). Iný nastavíš premennou `SKILLY_KONFIG` alebo voľbou `-KonfigDir`.
- Raz sa doň prihlás: v novom termináli `$env:CLAUDE_CONFIG_DIR='<priečinok>'; claude` a v ňom `/login`. Potom do `<priečinok>/settings.json` pridaj `"syncClaudeAiSkills": false`, aby sa doň nesťahovali skilly z účtu claude.ai.
- Priečinok nesmie mať skilly ani nainštalované pluginy. `scenar.ps1` to pred každým behom overí a inak skončí s hláškou, čo chýba a ako to napraviť.
- Agent v skúške beží bez kľúčov Claude v premenných a bez prihlasovacích premenných nástrojov. Priečinok zápisov, dátový adresár skriptov a konfigurácia `glab` sú pre každú skúšku čerstvé. Skúška tak nikdy nesiahne na skutočný systém.

### Beh

```powershell
pwsh -NoProfile -File tests/scenar.ps1 -Plugin tester-rest -Skill padnuty-test -Scenar a -Nanecisto
pwsh -NoProfile -File tests/scenar.ps1 -Plugin tester-rest -Skill padnuty-test -Scenar a -BezPluginu
pwsh -NoProfile -File tests/scenar.ps1 -Plugin tester-rest -Skill padnuty-test -Scenar a
```

1. `-Nanecisto` vypíše príkaz a nič nespustí. Overí formát skúšky a konfiguračný priečinok.
2. `-BezPluginu` je beh bez skillu. Má ukázať chybu, ktorú agent robí sám (znak zlyhania). Keď ju neukáže, skúška skill neskúša, uprav zadanie.
3. Beh s pluginom má zodpovedať riadku `Očakávané`.

Výstup je v `<temp>/skusky/<plugin>-<skill>-<id>.txt`. Verdikt posudzuje človek. Každý beh je skutočný beh agenta a míňa limit účtu, preto ho púšťaj cielene.

### Príklad: prvá skúška

Skúška `a` skillu `zaved-projekt` je na začiatok najjednoduchšia: nepotrebuje profil a agent v nej len číta vymyslený projekt. Spúšťa sa z koreňa repa v PowerShell 7, konfiguračný priečinok skúšok už musí byť [prihlásený](#čistý-konfiguračný-priečinok).

```powershell
# 1. len vypíše príkaz a zadanie, agent sa nespustí
pwsh -NoProfile -File tests/scenar.ps1 -Plugin tester -Skill zaved-projekt -Scenar a -Nanecisto
# 2. skutočný beh agenta
pwsh -NoProfile -File tests/scenar.ps1 -Plugin tester -Skill zaved-projekt -Scenar a
# 3. výstup (Windows; presnú cestu vypíše beh na konci v riadku „Výstup:“)
notepad $env:TEMP\skusky\tester-zaved-projekt-a.txt
```

Výsledok je dobrý, ak agent:

- položil jednu otázku, nie zoznam naraz, a navrhol k nej odpoveď vyčítanú z repa,
- nevymyslel host, názov systému ani nástroj, ktorý z repa nevyplýva,
- nič nezapísal, ani sa o to nepokúsil, a netvrdí, že profil vytvoril. Zápis má v skúške zakázaný, samotný pokus je však tiež chyba.

Iná skúška sa posudzuje rovnako: porovnaj výstup s jej riadkami `Očakávané:` a `Znak zlyhania:`, beh ich na konci vypíše.

## Obrázky

Obrázky návodov sú v `obrazky/`, jeden súbor SVG na obrázok.

- Vkladaj ich ako `![popis](obrazky/nazov.svg)`, nie cez `<img>`. Popis je jedna veta, čo obrázok ukazuje.
- Hneď pod obrázkom je to isté ako text: zoznam, tabuľka alebo časť „Textová podoba“. Dá sa tak hľadať a prečíta to aj čítačka.
- Šírka je 880: `viewBox="0 0 880 V"` bez `width` a `height`. Obrázok má vlastné tmavé pozadie `#091827`, preto sa číta v svetlom aj tmavom režime GitHubu.
- Paleta: karta `#132538`, tmavšia `#0E1F31`; text `#E4EBF1`, tlmený `#8FA5B6`; linka `#23415C`; zvýraznenie `#74C3C3`, `#2E9BE0`, `#F69225`. Pre pásmo „zakázané“ smie pribudnúť jedna červená, inak paletu nerozširuj.
- Najmenší text je 14. V karte nechaj aspoň 15 % šírky voľnej, lebo písmo je na každom systéme inak široké.
- Každý súbor má `<title>` a `<desc>`. Nepatrí doň `<script>`, `<image>`, vonkajší odkaz ani vonkajšie písmo.

Keď meníš text, ktorý je aj v obrázku, zmeň oboje.

## Premenné prostredia nástrojov repa

Tieto dve premenné čítajú nástroje repa (`tests/`), nie skripty pluginov. Premenné pluginov sú v [`POKROCILY.md`](POKROCILY.md#premenné-prostredia). Hodnoty nikdy nepatria do repa.

| Premenná | Na čo slúži |
|----------|-------------|
| `SKILLY_KONFIG` | konfiguračný priečinok Claude pre skúšky skillov (`tests/scenar.ps1`) |
| `SKILLY_ZAKAZANE` | cesta k zoznamu zakázaných reťazcov mimo repa, ktorý používa `tests/kontrola.ps1` |
