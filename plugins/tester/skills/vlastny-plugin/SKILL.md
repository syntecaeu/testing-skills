---
name: vlastny-plugin
description: Použi, keď si tím chce z tohto pluginu postaviť vlastný plugin pre svoju technológiu, framework a nástroje (logy, bug tracker, CI), alebo keď treba skilly skopírovať do repa tímu či do priečinka v marketplace a prispôsobiť ich. Spúšťajú ho napríklad „chceme si z toho spraviť vlastný plugin“, „sprav nám plugin pre našu technológiu“, „máme iný framework a vlastné nástroje“, „skopíruj skilly do nášho repa“, „postav plugin do priečinka“, „prispôsob skilly nášmu tímu“.
---

# Vlastný plugin z tohto pluginu

Postaví plugin tímu z hotových všeobecných skillov tohto pluginu. Všeobecné skilly fungujú hneď po skopírovaní. Tím do nich dopĺňa len to, čo pozná zo svojich pádov: **vrstvu technológie** (vety pri značkách v skilloch), **vrstvu frameworku** (pasce frameworku), **adaptéry nástrojov** (skript s pevným rozhraním) a **skúšky skillov**. `<base>` je adresár tohto skillu, šablóny sú v `assets/`.

**Kopíruj, nepíš nanovo.** Skilly kopíruje skript, nie ty. Plugin napísaný od nuly stratí postupy, ktoré sú vo všeobecných skilloch vyskúšané, a nemá skúšky.

**Obsah vrstiev nevymýšľaj.** Do značiek a pascí patrí len to, čo povie tím (alebo čo je v ich repe). Tvoja všeobecná znalosť technológie alebo frameworku tam nepatrí, ani keď je správna: skill sa na vetu spoľahne ako na skúsenosť tímu. Kde tím skúsenosť nemá, ostane `<…>` a povieš to. Platí to aj pri „ponáhľame sa“: kopírovanie trvá sekundy, vymyslená pasca je dlh na roky.

## 1. Otázky po jednej

Potrebuješ v tomto poradí: **technológiu** (čo tím testuje), **framework** testov, **nástroj logov**, **bug tracker**, **CI**, **cieľový priečinok** a **meno pluginu**.

- Polož jednu otázku v správe a počkaj na odpoveď. Pri otázke povedz jednou vetou, na čo odpoveď použiješ, a ponúkni návrh, ak ho vieš vyčítať z repa.
- Na to, čo už používateľ povedal, sa nepýtaj znova. Keď má všetko, rovno pokračuj krokom 2.
- Nástroj, ktorý tím nemá, je platná odpoveď: adaptér preň nevznikne.
- Cieľ je priečinok mimo tohto pluginu, neexistujúci alebo prázdny: repo tímu alebo `<repo>/plugins/<meno>` v marketplace. Meno pluginu: malé písmená, číslice a pomlčky, návrh `tester-<technológia>`.

## 2. Kopírovanie skriptom

Spusti presne (`<…>` nahraď odpoveďami, voľby bez odpovede vynechaj):

```
pwsh -NoProfile -File "<base>/scripts/kopiruj.ps1" -Ciel "<cieľ>" -Meno <meno> -Technologia "<technológia>" -Framework "<framework>" -Logy "<nástroj logov>" -Tracker "<tracker>" -Ci "<CI>"
```

V ceste použi len lomky `/` (ak má `<base>` spätné lomky `\`, zameň ich). Príkaz spúšťaj nástrojom Bash, ak ho máš (nástroj PowerShell vnorený `pwsh` odmieta), nespájaj ho s ničím iným (`;`, `&&`, rúra) a nemeň jeho tvar.

Do `-Logy`, `-Tracker` a `-Ci` daj len meno nástroja, s ktorým adaptér hovorí (napríklad `Loki`, `Jira Cloud`), nie celú odpoveď tímu: z mena vznikne priečinok a skript adaptéra. Spôsob prístupu („cez Grafanu“, adresa inštancie) do mena nepatrí, patrí do premenných adaptéra.

Skript skopíruje všetky skilly okrem tohto a priečinok `hooks/`, vytvorí `plugin.json` (meno, verzia 0.1.0), prepíše odkazy medzi skillmi na `/<meno>:<skill>`, pod každú značku vrstvy technológie vloží zástupnú hodnotu, založí vrstvu frameworku, kostry adaptérov (pri CI aj nový skill `ci-stav`), skúšku pre každý skill a vzorový profil pre skúšky. Vypíše zoznam značiek so súborom a riadkom.

Skúšky a vzorový profil skript zapíše tam, kde ich ukazujú riadky `Skusky:` a `Profil pre skusky:` vo výstupe. Ak je cieľ `<repo>/plugins/<meno>` v repe s `tests/skusky/`, je to mimo cieľa (`tests/skusky/<meno>/`, `tests/skusky/profily/<meno>.md`), inak v `<cieľ>/skusky/`. Je to zámer, nie zápis mimo cieľa bez súhlasu.

- Exit 1: zlý parameter (najčastejšie meno pluginu alebo nástroja). Oprav ho a spusti znova.
- Exit 2: cieľ nie je prázdny alebo je vo vnútri tohto pluginu. Nič nemaž; spýtaj sa na iný priečinok.

## 3. Vrstva technológie

Pri každej značke zo zoznamu skriptu sa tímu spýtaj na skúsenosť, po jednej, otázkou poskladanou z textu značky. Skúsenosť, ktorú tím povedal vopred, prirad k značkám, ktorých sa týka, a na ne sa už nepýtaj. Ako sa pýtať a zapisovať, je v `assets/vrstva-technologie.md`; prečítaj ho, skôr než prvú značku prepíšeš.

- Zapisuješ len v cieli (a v skúškach a profile z výstupu skriptu): riadok so zástupnou hodnotou nahradíš vetou tímu, značku necháš. Pri Edit hľadaj riadok značky spolu s riadkom pod ním.
- Kde tím nič nemá, alebo keď sa ponáhľa a nechce sa pýtať, zástupnú hodnotu nechaj. Nedoplnená značka nie je chyba: skill pracuje podľa všeobecného textu okolo nej.

## 4. Framework, adaptéry, skúšky

- **Vrstva frameworku** (`frameworky/<framework>.md` v `padnuty-test` a `novy-test`): pasce zapíš, len keď ich tím pomenuje (čo sa stalo, ako to rozoznať, čo robiť, kde sa to ukázalo). Spýtaj sa raz, ktorá vlastnosť frameworku ich stála chybný krok. Inak ostane `<…>`.
- **Adaptéry** (`adaptery/<nástroj>/<nástroj>.ps1`): sú to kostry s rozhraním z `assets/adapter-rozhranie.md`. Akciu dopíš, len keď ju tím vie overiť na skutočnom nástroji (tester spustí `-Kontrola` vo svojom termináli s vlastnými premennými). Tokeny nikdy nevidíš ani nepýtaš. K dopísanej akcii patrí offline test proti falošnému serveru (postup a čo overiť je v `assets/adapter-rozhranie.md`, časť *Test adaptéra bez skutočného nástroja*); kódy ukončenia (404 pri čítaní je `3`, nie `2`) a časy bez konverzie sú tam tiež. Keď adaptér funguje, zapíš jeho príkaz pri značke „adaptér …“ v skille. Inak ostane kostra.
- **Skill `ci-stav`** vznikne z `assets/skill-kostra.md` a celý sa dopĺňa s tímom (popis, postup, časté chyby).
- **Skúšky**: každý skill má súbor so skúškami podľa `assets/skuska-vzor.md` a vzorový profil vymysleného projektu podľa `assets/profil-vzor.md`. Zadania a očakávania dopĺňa tím; ty navrhni, nevymýšľaj ich za neho ako hotové. Skúška prevzatá zo zdroja odkazuje na testy a profily vymysleného projektu zdroja, nie tímu: tím k profilu potrebuje vlastný malý vymyslený projekt v svojej technológii s dôkazom pádu, ktorý skúšky čítajú (v repe `skilly-testera` priečinok `tests/skusky/projekt-<meno>/`, ktorý `tests/scenar.ps1` použije namiesto spoločného `priklady/pozicovna/`), a skúšky prepíše na jeho testy.

## 5. Kontrola a záver

Spusti `pwsh -NoProfile -File "<base>/scripts/skontroluj.ps1" -Ciel "<cieľ>"` (rovnaké pravidlá ako v kroku 2). Overí, že plugin neodkazuje mimo seba ani na skilly tohto pluginu, že každý skill má skúšku, a vypíše všetko nedoplnené. Každú `CHYBA` oprav a kontrolu zopakuj. Keď výstup obsahuje `Kontrola repa:`, spusti aj tú a povedz jej výsledok.

Záver pre tím, v tomto poradí:

1. Čo je hotové: cieľ, meno, skilly, výsledok kontroly.
2. Čo ostalo `<…>`: počet nedoplnených značiek a ich zoznam (alebo kde ho nájdu), vrstva frameworku, kostry adaptérov, skúšky (aj prevzaté zo zdroja bez zmeny a že k nim treba vlastný vymyslený projekt). Povedz, že kým sú `<…>`, plugin pracuje ako všeobecný. Výnimka je `ci-stav`, ak vznikol: je to kostra so zástupným popisom, Claude ho načíta ako skutočný skill, preto ho tím nemá používať, kým ho nedoplní.
3. Čo urobí tím: `<cieľ>` pri inštalácii nezapínať spolu s týmto pluginom (hooky by bežali dvakrát, skilly by boli dvakrát); záznam do `marketplace.json`, ak ho skript navrhol, zapíš až po súhlase. Ak sú skúšky v `<cieľ>/skusky/`, povedz, že majú formát `tests/scenar.ps1` z repa `skilly-testera` (pole `Profil:` je súbor v `skusky/profily/`) a spúšťač si tím musí vziať odtiaľ alebo napísať vlastný.

Hotová ukážka pluginu postaveného týmto návodom je `tester-rest` v marketplace `skilly-testera`, ak ho máš. Návod ho nepredpokladá.

## Časté chyby

| Pokušenie | Čo je správne |
|---|---|
| „Framework poznám, pasce doplním sám.“ | Pasca je skúsenosť tímu. Bez nej ostane `<…>`. |
| „Ponáhľajú sa, vyplním značky všeobecne, aby bol plugin hotový.“ | Nechaj `<…>` a povedz zoznam. Všeobecná veta je už v skille nad značkou. |
| „Napíšem plugin nanovo, bude kratší a presne na ich technológiu.“ | Skopíruj skriptom. Nový text nemá vyskúšaný postup ani skúšky. |
| „Opýtam sa na všetko naraz, ušetrím kolo.“ | Jedna otázka v správe. Na zoznam otázok sa odpovedá len na prvú. |
| „Doplním záznam do marketplace.json, nech to funguje.“ | Mimo cieľa nič bez súhlasu (okrem skúšok a profilu, ktoré zapíše skript). Záznam navrhni. |
| „Nástroj logov je ‚Loki cez Grafanu‘, dám to celé do `-Logy`.“ | Len meno nástroja (`Loki`). Z neho je priečinok adaptéra; prístup patrí do premenných. |
| „Kopírovanie prebehlo, je hotovo.“ | Najprv `skontroluj.ps1`, potom záver so zoznamom nedoplneného. |
