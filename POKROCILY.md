# Pokročilý návod

Pre testera, ktorý základy už zvláda, a pre tím, ktorý nastavuje projekt. Prvý projekt krok za krokom aj inštalácia pluginu sú v [`ZACIATOCNIK.md`](ZACIATOCNIK.md), prehľad pluginov v [`README.md`](README.md), úprava skillov v [`CONTRIBUTING.md`](CONTRIBUTING.md).

Všetko tu platí pre oba pluginy. Len posledná časť [Len pre API](#len-pre-api) je pre `tester-rest`.

## Jeden plugin v projekte

V projekte má byť zapnutý **len jeden** z pluginov. Oba obsahujú skoro rovnaké skilly (agent by mal na výber dva skoro rovnaké postupy) a rovnaké hooky (bežali by dvakrát). O tom, ktorý plugin je zapnutý, rozhoduje `enabledPlugins` v `.claude/settings.json` projektu:

```json
{
  "enabledPlugins": {
    "tester-rest@skilly-testera": true,
    "tester@skilly-testera": false
  }
}
```

Hodnota `false` pre druhý plugin ho v projekte vypne aj vtedy, keď ho má niekto z tímu nainštalovaný pre všetky svoje projekty. Pridanie marketplace s `--scope project` zapíše do toho istého súboru aj `extraKnownMarketplaces` so zdrojom marketplace. Claude Code potom ponúkne marketplace a plugin každému, kto projektu dôveruje a otvorí ho. Ak si marketplace pridal z klonu, nahraď tam cestu adresou, ktorú vidí celý tím.

Vzory s oprávneniami na skopírovanie do `.claude/` projektu sú v priečinku `settings/`, vysvetlenie v [Oprávnenia a auto mode](#oprávnenia-a-auto-mode).

## Pojmy

| Pojem | Jednou vetou |
|-------|--------------|
| Profil projektu | súbor `.claude/profil-projektu.md` v repe testovaného projektu s faktami, ktoré skilly potrebujú a ktoré sa nedajú vyčítať z kódu |
| Dôkaz po behu | sekcia profilu: čo po behu testu ostane na disku ako dôkaz pádu, kde to je a čo to prepíše |
| Vrstva technológie | vety, ktoré platia len pre jeden typ systému |
| Vrstva frameworku | pasce konkrétneho testovacieho frameworku, napríklad čo framework robí po páde kroku |
| Adaptér | skript `adaptery/<nástroj>/<nástroj>.ps1`, cez ktorý skill hovorí s nástrojom: so systémom logov, bug trackerom alebo CI |
| Skúška skillu | testovací prípad pre skill |

Kód ukončenia adaptéra povie skillu, čo sa stalo: `0` v poriadku, `1` chýba nastavenie, `2` prihlásenie odmietnuté, `3` nástroj nedostupný alebo záznam sa nenašiel, `4` akcia nie je implementovaná.

<details>
<summary>Podrobnosti k pojmom</summary>

**Profil projektu** je súbor `.claude/profil-projektu.md` v repe testovaného projektu. Sú v ňom fakty, ktoré skilly potrebujú a ktoré sa nedajú vyčítať z kódu: kde je zadanie, kde sú testy, ako sa spúšťajú, kde je dôkaz po behu, logy, bug tracker, CI, prostredia a pasce. Vytvorí ho `zaved-projekt` otázkami po jednej. Skill ho hľadá od aktuálneho priečinka nahor, premenná `TEST_PROFIL` ho prebije. Každý skill na začiatku povie, ktoré sekcie profilu potrebuje. Keď sekcia chýba, skill sa raz spýta, odpoveď použije a zápis do profilu navrhne. Zapíše ho až po súhlase. Nehádá.

**Dôkaz po behu** je sekcia profilu: čo po behu testu ostane na disku ako dôkaz pádu (report, odoslaná požiadavka a odpoveď, snímka), kde to je a čo to prepíše. `padnuty-test` dôkaz najprv odloží mimo pracovného priečinka behu, lebo ďalší beh by ho prepísal.

**Vrstva technológie** sú vety, ktoré platia len pre jeden typ systému. Pri REST API sú to napríklad HTTP kódy, schéma odpovede a kategória pádu „kontrakt“. V `tester` sú na týchto miestach skillov značky `<!-- vrstva technológie: … -->` a skill pracuje podľa všeobecného textu okolo nich. V `tester-rest` je pod značkami text pre REST priamo v `SKILL.md`.

**Vrstva frameworku** sú pasce konkrétneho testovacieho frameworku, napríklad čo framework robí po páde kroku. Sú v samostatnom súbore `frameworky/<framework>.md` v skilloch `padnuty-test` a `novy-test`, aby sa dal framework vymeniť. V `tester-rest` je to Cucumber.

**Adaptér** je skript `adaptery/<nástroj>/<nástroj>.ps1`, cez ktorý skill hovorí s nástrojom: so systémom logov, bug trackerom alebo CI. Skill ho volá vždy rovnako, nástroj za ním sa dá vymeniť. Prihlasovacie údaje berie z premenných prostredia alebo z uloženej session a nikdy ich nevypíše. Keď adaptér chýba, skill použije konektor (MCP) k tomu istému nástroju alebo požiada testera o výpis.

**Skúška skillu** je testovací prípad pre skill. Týka sa toho, kto skilly upravuje, preto je popísaná v [`CONTRIBUTING.md`](CONTRIBUTING.md#skúška-skillu).

</details>

## Príprava

### Tri typy pripojenia

Agent sám vie len čítať a písať súbory. Pomocníkom testera je až vtedy, keď dosiahne na zadanie, kód, bugy a logy.

| Typ | Kto ho používa | Prihlásenie | Na čo |
|-----|----------------|-------------|-------|
| Konektor (MCP) | agent v mene testera | účtom testera, bez tokenu | hľadanie a čítanie; zápis potvrdzuje tester |
| REST API | tester a jeho kód (testy, skripty skillov, CI) | osobný token v premennej prostredia | deterministické volania: stane sa presne to, čo je v kóde |
| Skript (adaptér) | agent aj tester, lokálne | token alebo uložená session | opakované kroky: stiahnutie logov, overenie opravy |

> [!WARNING]
> Zle nastavené pripojenie nezlyhá nahlas. Vyzerá ako chyba niečoho iného: timeout, 401 alebo „neexistujúci tiket“. Každý adaptér má preto `-Kontrola`, ktorá overí nastavenie bez vypísania hodnôt.

- Lokálny MCP server pridaj cez `claude mcp add -s user` a over cez `claude mcp list`. Server pridaný bez `-s user` v inom projekte nevidno.
- Trvalo nastavenú premennú prostredia vidia až nové okná. Po zmene reštartuj terminál aj aplikáciu.

### `CLAUDE.md` – pamäť projektu

Agent ho načíta pri každom štarte. Patria doň pravidlá a pasce, ktoré sa nedajú vyčítať z kódu. Fakty, ktoré potrebujú skilly, patria do profilu projektu.

- Pravidlo (čo má vyjsť) patrí do `CLAUDE.md`, postup (ako) do skillu.
- Každé pravidlo raz; inde naň odkáž. Keď sa niečo zmení, prepíš pôvodný riadok, nepridávaj ďalší.
- Nepatrí tam história, protokoly z behov ani čísla jedného behu.
- Spoločné pravidlá sú v `CLAUDE.md` v repozitári, osobné doplnky v `CLAUDE.local.md` mimo gitu.
- Tá istá chyba dvakrát → riadok do `CLAUDE.md`. Ten istý postup trikrát → skill. Stále to isté povolenie → pravidlo do `settings.json`.

## Oprávnenia a auto mode

### Pásma podľa vratnosti

![Štyri pásma oprávnení pod sebou: čítanie bez pýtania, zápis do repozitára lokálne bez pýtania, von z počítača sa vždy pýta, nezvratné je zakázané.](obrazky/pasma-opravneni.svg)

| Pásmo | Príklady | Režim |
|-------|----------|-------|
| Čítanie | súbory, zadanie, čítanie tiketov a pipeline, `git log`, `git diff` | bez pýtania (`allow`) |
| Zápis do repozitára lokálne | úprava súborov, build, beh testov | bez pýtania; poistkou je `git diff`, nič sa necommituje samo |
| Von z počítača | zápis tiketu, `git commit`, `git push`, opätovné spustenie pipeline, zlúčenie merge requestu | vždy sa pýta (`ask`) |
| Nezvratné (poistka) | `rm -rf`, `git reset --hard`, `git clean`, `git push --force`, mazanie vetiev, čítanie súborov s tajomstvami | zakázané (`deny`) |

V auto mode agent pracuje bez toho, aby sa pýtal na každý krok: akcie, ktoré nepokrýva žiadne pravidlo, posúdi bezpečnostný klasifikátor. Pravidlá v `settings.json` ho dopĺňajú. Určujú, čo prejde vždy, na čo sa agent spýta vždy a čo nesmie nikdy.

| Zoznam | V auto mode | Čo tam patrí |
|--------|-------------|--------------|
| `deny` | zakázané, kým príkaz zodpovedá pravidlu | nezvratné operácie |
| `ask` | **pýta sa aj v auto mode** | všetko, čo ide von z počítača |
| `allow` | prejde **bez klasifikátora** | čítanie a vratné lokálne kroky |
| nič | posúdi klasifikátor | ostatné |

Ako sa rozhodne o jednej akcii agenta:

```mermaid
%%{init: {"htmlLabels": false, "markdownAutoWrap": false, "flowchart": {"htmlLabels": false, "wrappingWidth": 1000, "rankSpacing": 252}}}%%
flowchart LR
    D{"deny?"} -- "nie" --> Q{"ask?"} -- "nie" --> L{"allow?"} -- "nie" --> C{"klasifikátor"}
    D -- "áno" --> X["zakázané"]
    Q -- "áno" --> U["opýta sa"]
    L -- "áno" --> OK["vykoná sa"]
    C -- "bezpečné" --> OK
    C -- "rizikové" --> U

    classDef ok fill:#00a63e,stroke:#00702a,color:#111111
    classDef zle fill:#f44336,stroke:#c62828,color:#111111
    classDef caka fill:#e65100,stroke:#bf360c,color:#111111
    class OK ok
    class X zle
    class U caka
```

Pravidlá, ktoré sa osvedčili:

**Čo kam patrí**

- **Do `allow` nedávaj príkazy, ktoré vedia spúšťať alebo zapisovať čokoľvek**: `sed`, `awk`, `xargs`, `python -c`, `bash -c`. `allow` obíde klasifikátor, takže `xargs rm -rf` by prešiel, hoci `rm -rf *` je v `deny`.
- **Čo musí človek potvrdiť, patrí do `ask`, nie len „mimo `allow`“.** Mimo zoznamov to v auto mode rozhodne klasifikátor. `ask` vynúti otázku vždy a prebije aj širšie `allow`.
- **V `allow` musí byť cesta k skriptu celá.** `*` zastúpi ľubovoľný text aj s medzerami a `..`, takže pravidlo so `*` v ceste pustí aj cudzí skript.

> [!WARNING]
> **`deny` je poistka proti omylu, nie bezpečnostná hranica.** Pravidlo porovnáva text príkazu a ten istý príkaz sa dá napísať viacerými spôsobmi. Čo agent nesmie dosiahnuť nikdy, na to nemá mať účet ani token práva.

**Ako sa pravidlá píšu**

- `*` môže byť aj v strede pravidla: `Bash(find *)` v `allow` a `Bash(find * -exec*)`, `Bash(find * -delete*)` v `ask`.
- Pravidlá píš pre každý shell zvlášť: `Bash(git push*)` aj `PowerShell(git push*)`.
- Pravidlá rozlišujú veľké a malé písmená. Skript PowerShellu ich nerozlišuje, preto sa čítacie akcie adaptéra povoľujú menovite a nie „všetko okrem zápisu“.
- Zmena `settings.json` platí hneď, aj v bežiacej session. Chybné pravidlo Claude Code pri štarte vypíše a preskočí.
- Názvy nástrojov konektorov (MCP) sa líšia podľa inštalácie. Presný názov zistíš z výzvy o povolenie. Čítacie nástroje daj do `allow`, zápisové do `ask`.

### Vzory `settings` na skopírovanie do `.claude/` projektu

Pre každý plugin sú v priečinku `settings/<plugin>/` dva vzory na skopírovanie do `.claude/` projektu, lebo cesta k nainštalovaným skriptom je u každého iná. Názov vzoru je názov súboru v `.claude/`, kam patrí:

| Vzor | Kam patrí | Čo v ňom je |
|------|-----------|-------------|
| `settings/<plugin>/settings.json` | `.claude/settings.json` projektu, verzuje sa | `enabledPlugins`, `deny`, `ask` a čítacie príkazy `git` |
| `settings/<plugin>/settings.local.json` | `.claude/settings.local.json`, osobný, neverzuje sa | `allow` pre skripty pluginu s presnou cestou |

Ak už projekt taký súbor má, prenes doň len pravidlá a celý ho neprepisuj. V osobnom súbore nahraď:

- `<DOMOV>` svojím domovským priečinkom s lomkami `/`, napríklad `C:/Users/meno`,
- `<VERZIA>` verziou pluginu z priečinka `~/.claude/plugins/cache/skilly-testera/<plugin>/`. Po aktualizácii pluginu ju zmeň, inak sa agent začne na skripty pýtať.

JSON nedovolí komentár, preto je vysvetlenie tu:

<details>
<summary>Čo presne je vo vzoroch</summary>

- **`allow`**: čítacie príkazy `git` (`status`, `log`, `diff`, `show`, `blame`, `ls-files`) a v osobnom súbore skripty skillov. V `tester-rest` navyše adaptéry logov a CI (vedia len čítať) a z adaptéra Jira len čítacie akcie `-Kontrola`, `najdi`, `precitaj` a `polia`. Priame príkazy `glab` tam zámerne nie sú: dá sa im podstrčiť cudzia adresa servera, adaptér ju kontroluje.
- **`ask`**: `git commit`, `git push`, zahodenie lokálnych zmien (`git checkout --`, `git restore`) a čítanie `.env` cez `git`. V `tester-rest` navyše zápis adaptérom Jira (`zapis`, aj nanečisto), zápisové príkazy `glab` (`ci run`, `ci retry`, `ci cancel`, `ci trigger`, `mr create`, `mr merge`, `mr approve`, `mr note`, `mr update`, `mr close`, `mr reopen`) a `glab api`.
- **`deny`**: prepísanie a mazanie vzdialenej vetvy, `git reset --hard`, `git clean`, `git branch -D`, prepínače `git --no-index` a `--output` (čítajú a píšu mimo repa), `rm -rf` a `Remove-Item -Recurse` v bežných zápisoch, čítanie `.env` a `~/.ssh/`. V `tester-rest` aj `glab ci delete`, `glab mr delete`, `glab repo delete` a výpis tokenu cez `glab auth status`.

</details>

Na čo myslieť:

- `kopiruj.ps1` zo skillu `vlastny-plugin` zapisuje súbory, preto v `allow` nie je.
- Vzory nepoznajú build ani beh testov tvojho projektu. Príkazy, ktoré len čítajú alebo menia súbory v repe, pridaj do `allow` sám. Príkaz, ktorý vie spustiť čokoľvek (napríklad všeobecný spúšťač skriptov), tam nepatrí.
- Príkazy, ktoré pravidlá nepokrývajú (napríklad aliasy `glab pipe …`), v auto mode posúdi klasifikátor, mimo neho sa agent opýta.

Auto mode nenahrádza kontrolu: agent nič necommituje ani nezapíše do trackera sám, poistkou lokálnych zmien je `git diff`. Keď agent potrebuje schválenie, session čaká. Pri dlhom behu bez dozoru to treba zvážiť (viď [Agent pracuje aj po zamknutí počítača](#agent-pracuje-aj-po-zamknutí-počítača)).

## Dlhá session a hooky (`zbal-session`)

Pri každej otázke agent znova číta celý rozhovor: pamäť, konverzáciu aj všetko, čo doteraz vrátili nástroje. O cene a rýchlosti preto rozhoduje, čo sa do kontextu dostane a ako dlho v ňom zostane, nie dĺžka odpovede.

- krátky `CLAUDE.md`, postupy v skilloch (načítajú sa len pri použití)
- hľadanie pred čítaním: veľký súbor nečítať celý, len nájdenú časť
- tikety čítať bez komentárov, celý až ten, ktorý vyzerá ako tá istá chyba
- nová téma = nová session; `/context` ukáže, čím je kontext zaplnený

Dlhá práca sa do jednej session nezmestí a `/compact` stráca informácie: vložené výpisy skráti a z rozhodnutí ostane čo, nie prečo. Skill `zbal-session` preto zapíše na disk žiadosti doslova, rozhodnutia s dôvodmi, zistenia, slepé uličky a ďalší krok. Tokeny a heslá pri tom maskuje. Zápisy sa reťazia: každý odkazuje na predošlý.

![Pripomienka pri 125 tisíc tokenoch, skill zbal-session a zápis na disku; z neho dve cesty: „pokračuj v novej session“ a „nájdi posledný zápis“.](obrazky/zbal-session-dve-cesty.svg)

| | „pokračuj v novej session“ | „nájdi posledný zápis“ |
|---|---|---|
| Kedy | chcem pokračovať hneď, stará session ešte beží | vraciam sa neskôr, stará session je zavretá |
| Kde to píšem | v starej session | v novej session |
| Ako sa nájde zápis | agent novú session spustí sám a zápis jej odovzdá | agent ponúkne zoznam posledných zápisov, vyberiem číslo |

Oba pluginy majú v priečinku `hooks/` dva hooky, ktoré sa zapnú spolu s pluginom:

- **pripomienka veľkosti kontextu** (pri každej správe): keď kontext prekročí 125 tisíc tokenov, pripomenie agentovi, aby rozrobenú prácu dokončil a session zbalil. Potom sa ozve po každých ďalších 100 tisícoch.
- **zápis po compacte** (pri štarte session po `/compact`): vloží do kontextu cestu k zápisu tejto session, ak zbalenie prebehlo. Pokračovanie tak nezávisí od toho, či si ju zhrnutie compactu zapamätalo.

Hooky potrebujú `pwsh` v `PATH`. Vyskúšané sú s Claude Code 2.1.327, staršie verzie overené nie sú. Keby boli v projekte zapnuté oba pluginy, bežal by každý hook dvakrát, preto [jeden plugin cez `enabledPlugins`](#jeden-plugin-v-projekte).

Zápisy sú v priečinku `ZAPISY_DIR`, inak v `skilly/zapisy` v lokálnom dátovom adresári (Windows `%LOCALAPPDATA%`, inde `$XDG_DATA_HOME` alebo `~/.local/share`). Nie v synchronizovanom priečinku.

> [!WARNING]
> Zápisy, výpisy logov a zálohy tiketov sa samy nemažú a môžu obsahovať citlivé údaje: maskovanie pozná len bežné tvary tokenov a hesiel. Priečinok `skilly` občas prezri a staré súbory zmaž.

Voliteľne: skill po zbalení `/compact` nenúti ani nezakazuje. Kto compact nepoužíva, pokračuje v novej session a zápis si v nej nájde („nájdi posledný zápis“). Agentovi môže dať do `CLAUDE.md` projektu pokyn „po zbalení session `/compact` neponúkaj“.

## Agent pracuje aj po zamknutí počítača

Zamknutie (`Win+L`) rozbehnuté sessions neprerušuje. Zastaví ich až uspatie počítača, výpadok VPN alebo zatvorenie aplikácie.

| Situácia | Čo sa stane |
|----------|-------------|
| zamknutie alebo zatvorené veko, na nabíjačke | práca beží |
| zatvorené veko na batérii, tlačidlo napájania | počítač sa uspí, práca stojí |
| agent potrebuje schválenie alebo odpoveď | session čaká, kým sa vrátim |

Nastavenie napájania vo Windows, raz na stroji (PowerShell ako správca):

```powershell
# aplikácia Claude -> Settings -> Claude Code: zapni "Keep computer awake while Claude works"
powercfg /change standby-timeout-ac 0                              # na nabíjačke nezaspávať
powercfg /setacvalueindex SCHEME_CURRENT SUB_BUTTONS LIDACTION 0   # veko na nabíjačke: nič nerobiť
powercfg /setactive SCHEME_CURRENT
powercfg /requests                                                 # počas práce: claude.exe v sekcii EXECUTION
powercfg /qh SCHEME_CURRENT SUB_BUTTONS                            # LIDACTION je skrytá, /query ju neukáže
```

Nastavenie platí len pre nabíjačku, batériu nechaj na uspatí. Pri balení najprv odpoj nabíjačku a až potom zatvor veko, inak notebook beží v taške ďalej.

## Vlastný plugin

Použi ho, keď tím testuje inú technológiu než REST API alebo má iný framework, nástroj logov, bug tracker či CI. Otvor Claude Code s pluginom `tester` a napíš `/tester:vlastny-plugin`. Agent sa opýta po jednej otázke (technológia, framework, nástroje, cieľový priečinok, meno pluginu) a skilly skopíruje skriptom. Obsah vrstiev nevymýšľa, doplní ho podľa toho, čo povie tím.

Na prispôsobenie inej technológii nekopíruj ručne, použi `/tester:vlastny-plugin`. Skopíruje skilly, doplní značky vrstvy technológie podľa skúseností tímu, založí kostry adaptérov a skúšky.

## Ako si plugin oddeliť

Každý plugin je samostatný priečinok a neodkazuje na nič mimo seba. Ak ho chceš mať vo vlastnom repe bez tohto marketplace:

1. Skopíruj celý priečinok `plugins/<plugin>/` (aj `.claude-plugin/` a `hooks/`) do svojho repa.
2. V repe ho použi ako plugin: priamo cez `claude --plugin-dir <cesta>`, alebo ho zapíš do vlastného `.claude-plugin/marketplace.json`.
3. Ak ho upravuješ, daj mu iné meno v `.claude-plugin/plugin.json`, aby sa nebil s pôvodným a aktualizácia ho neprepísala.

Nástroje repa (`tests/`) nie sú súčasťou pluginu. Skúšky v `tests/skusky/` majú formát `tests/scenar.ps1`, kto ich chce púšťať, vezme si aj spúšťač a `priklady/`.

## Bezpečnosť

Repozitár je verejný. Nepatria doň:

- mená zákazníkov, projektov a osôb,
- interné URL a adresy serverov,
- heslá, API kľúče a tokeny,
- interné dokumenty, osobné údaje ani reálne dáta z testovaných systémov.

> [!IMPORTANT]
> Token je heslo. Patrí len do premennej prostredia, nikdy do konfiguračného súboru, profilu projektu, skillu, chatu ani poznámok.

Adaptér token nikdy nevypíše a agent sa naň nepýta: keď chýba, adaptér pomenuje premennú a tester ju nastaví vo svojom termináli. V skilloch a príkladoch používaj zástupné hodnoty (`<vasa-jira>.atlassian.net`, `<gitlab-host>`). Pri úniku token hneď zneplatni a vytvor nový. Build logy a výpisy z behov pred zdieľaním skontroluj, tokeny a identifikátory sa do nich dostanú aj samy.

## Premenné prostredia

Skripty pluginov čítajú z nastavenia testera len premenné z tejto časti a z časti [Len pre API](#len-pre-api). Dve premenné pre nástroje repa (`SKILLY_KONFIG`, `SKILLY_ZAKAZANE`) sú v [`CONTRIBUTING.md`](CONTRIBUTING.md#premenné-prostredia-nástrojov-repa). Hodnoty nikdy nepatria do repa. Okrem nich čítajú systémové premenné (napríklad `LOCALAPPDATA`, `HOME`, `TEMP`) a dve premenné Claude Code, ktoré netreba nastavovať: `CLAUDE_CODE_SESSION_ID` (číslo bežiacej session) a `CLAUDE_CONFIG_DIR` (konfiguračný priečinok, ak nie je predvolený).

| Premenná | Na čo slúži |
|----------|-------------|
| `TEST_PROFIL` | cesta k profilu projektu, ktorá prebije hľadanie `.claude/profil-projektu.md` |
| `ZAPISY_DIR` | priečinok zápisov `zbal-session` namiesto predvoleného |
| `SKILLY_DATA_DIR` | dátový adresár skriptov (zálohy, uložené session, zápisy) namiesto lokálneho dátového adresára systému; `tests/scenar.ps1` ju nastaví na priečinok skúšky |

## Len pre API

Táto časť platí pre plugin `tester-rest`. Má tri adaptéry. Každý je skript `adaptery/<nástroj>/<nástroj>.ps1` a skill ho volá cez `pwsh`.

**Jira Cloud (`jira-cloud.ps1`)**, skill `novy-bug`

- Vie: hľadať tikety, čítať tiket s komentármi, vypísať povinné polia, založiť tiket, prepísať popis, pridať komentár
- Vždy sa pýta: každý zápis (`zapis`); najprv ho spustí nanečisto a ukáže návrh, naozaj zapíše až po tvojom súhlase (`-Potvrdene`)

**Loki (`loki.ps1`)**, skill `najdi-logy`

- Vie: stiahnuť logy podľa korelačného identifikátora cez Grafanu; maskuje tajomstvá a dlhé riadky skráti
- Vždy sa pýta: nič, len číta

**GitLab CI (`gitlab-ci.ps1`)**, skill `ci-stav`

- Vie: zoznam otvorených merge requestov, stav pipeline podľa ID, merge requestu alebo vetvy, koniec logu jobu
- Vždy sa pýta: zápis adaptér nemá: opätovné spustenie pipeline, zrušenie, zlúčenie ani komentár nespustí bez tvojho súhlasu (priamo príkazom `glab`)

Prechod stavu tiketu, priradenie a prílohy Jira adaptér nemá. Agent ich po tvojom súhlase urobí cez konektor (MCP), ak je pripojený, inak ti povie, čo urobiť ručne.

### Overenie nastavenia

Každý adaptér má voľbu `-Kontrola`. Overí nastavenie a urobí jedno čítacie volanie, hodnoty nevypíše. Spusti ju po každej zmene premenných. Kódy ukončenia sú pri [pojme adaptér](#pojmy).

Príkazy adaptéra Jira Cloud (hľadanie, čítanie, zápis, formát textu) sú v [`pouzitie.md`](plugins/tester-rest/skills/novy-bug/adaptery/jira-cloud/pouzitie.md).

### Premenné adaptérov

Hodnoty nastav vo svojom termináli. Agent sa na ne nepýta.

| Premenná | Na čo slúži |
|----------|-------------|
| `JIRA_SITE` | adresa inštancie Jira Cloud pre adaptér Jira; musí byť `https://` (`http://` len pre `localhost` a `127.0.0.1`) |
| `JIRA_EMAIL` | e-mail účtu, ku ktorému patrí token Jira |
| `JIRA_API_TOKEN` | API token Jira |
| `GITLAB_TOKEN` | token GitLabu; číta ho `glab` |
| `GITLAB_ACCESS_TOKEN`, `OAUTH_TOKEN` | iné mená tokenu, ktoré číta `glab`; platí pre ne to isté ako pre `GITLAB_TOKEN` |
| `GITLAB_HOST` | host GitLabu, ku ktorému patrí token; povinný, keď je token v premennej. Adaptér CI token pošle, len keď sa zhoduje s hostom z profilu projektu |
| `GRAFANA_URL` | adresa Grafany, cez ktorú adaptér číta Loki; musí byť `https://` (`http://` len pre `localhost` a `127.0.0.1`) |
| `GRAFANA_LOKI_UID` | identifikátor zdroja dát Loki v Grafane |
| `GRAFANA_TOKEN` | token Grafany |
| `GRAFANA_SESSION` | session prihlásenia do Grafany, keď token nie je; zadáva ju tester vo svojom termináli |
