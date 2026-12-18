---
name: zaved-projekt
description: Použi, keď sa projekt zavádza pre testovacieho agenta prvýkrát, keď chýba alebo je neúplný profil projektu `.claude/profil-projektu.md`, alebo keď iný skill hlási, že profil alebo jeho sekcia chýba. Spúšťajú ho napríklad „zaveď projekt“, „zaveď tento projekt pre testovacieho agenta“, „priprav profil projektu“, „nemám profil“, „skontroluj profil“, „nastav skilly pre tento projekt“, „over pripojenia“, „profil chýba“, „doplň chýbajúcu sekciu“.
---

# Zavedenie projektu

Vytvorí alebo doplní profil projektu `.claude/profil-projektu.md`. Z neho ostatné skilly čítajú, čo je pre projekt špecifické: kde je zadanie, ako sa spúšťajú testy, kde ostane dôkaz pádu, kde sú logy, aký je bug tracker. Šablóna je `assets/profil-sablona.md` v adresári tohto skillu. Profil je jeden súbor s deviatimi sekciami, nie definícia agenta ani `CLAUDE.md`.

**Nehádaj.** Hodnota, ktorú si nevyčítal z repa ani nedostal od používateľa, ostane v profile ako zástupné `<…>`. Vymyslený host, projektový kľúč alebo názov systému je horší než prázdna sekcia: ďalší skill sa na ňu spolahne. Ak používateľ chce „len to nejak vyplniť“, vysvetli to jednou vetou a vyplň len vyčítané.

**Profil zapíš až po súhlase** s celým návrhom. Do profilu nepatria heslá ani tokeny, len názvy premenných a identít. Ak zápis nemôžeš urobiť, povedz to; nikdy nepredstieraj, že sa stal.

## Kde profil leží

Skill ho hľadá od aktuálneho adresára nahor, prvý nájdený vyhráva (rovnako ako `CLAUDE.md`); env `TEST_PROFIL` ho prebije. Zisti to presne týmto príkazom (`<base>` je adresár tohto skillu): `pwsh -NoProfile -File "<base>/scripts/najdi-profil.ps1"`, alebo s názvom sekcie `pwsh -NoProfile -File "<base>/scripts/najdi-profil.ps1" -Sekcia <názov>`, ktorý vypíše aj obsah sekcie. Exit 0 = nájdený, 2 = nenájdený, 3 = sekcia chýba alebo je len zástupná, 4 = zlý `TEST_PROFIL`. V ceste použi len lomky `/` (ak má `<base>` spätné lomky `\`, zameň ich). Príkaz spúšťaj nástrojom Bash, ak ho máš (nástroj PowerShell vnorený `pwsh` odmieta), nespájaj ho s ničím iným (`;`, `&&`, rúra) a nemeň jeho tvar.

- Projekt z jedného repa: profil v repe testov, verzovaný.
- Projekt z viacerých repozitárov: profil v spoločnom nadradenom adresári, aby sa ho skill volaný z ktoréhokoľvek repa dostal k tomu istému. Do verejného repa ho nedávaj.

Ak existuje viac možností, spýtaj sa, kam ho uložiť; návrh vyčítaj z rozloženia adresárov.

## Postup pri novom profile

1. **Prieskum repa skôr než prvá otázka.** Prečítaj README, konfiguráciu buildu a závislostí, adresáre s testami, konfiguráciu CI a `.gitignore`. Hľadaj, ako sa spúšťa jeden test a čo po behu ostane ako **úplný dôkaz pádu** (súbory s výsledkami, výstup, logy, snímky). Zisti aj, ako dlho dôkaz žije a čo ho prepíše; keď to z repa nevidno, je to otázka, nie odhad.
2. **Otázky po jednej.** Sekcie profilu majú v šablóne 2–4 otázky. Opýtaj sa na jednu vec, počkaj na odpoveď, až potom na ďalšiu. Pri každej ponúkni návrh odpovede vyčítaný z repa („v repe vidím X, sedí to?“); nepýtaj sa na to, čo repo jasne hovorí, len si to dať potvrdiť. Nepýtaj sa na nástroje, ktoré v repe nie sú (tracker, systém logov, CI): spýtaj sa raz, aký používajú, a ak žiadny, zapíš to ako odpoveď.
3. **Návrh profilu.** Sekcie presne podľa `assets/profil-sablona.md` v tomto poradí: `Zadanie`, `Testy`, `Spúšťanie`, `Dôkaz po behu`, `Logy`, `Bug tracker`, `CI a repozitár`, `Prostredia`, `Pasce`. Názvy sekcií sa nemenia a nepridávajú sa iné (napríklad `Artefakty behu` nie je sekcia). Ukáž návrh používateľovi celý, nevyplnené hodnoty nechaj ako `<…>`. Zapíš až po súhlase.
4. **Kontrola pripojení.** Zle nastavené pripojenie sa prejaví ako iná chyba (401, timeout, „tiket neexistuje“), preto sa overuje hneď, nie pri prvom použití. Kontroluj len systémy, ktoré profil používa.
   - Env premenné, ktoré profil spomína, existujú (len či sú nastavené, hodnotu nevypisuj a nečítaj).
   - Pri systéme, ktorý má v plugine adaptér alebo pripojený konektor (MCP; `claude mcp list`), jedno **čítacie** volanie, nič nezapisuj.
   - **Logy v Loki (cez Grafanu):** over jedným príkazom adaptéra `pwsh -NoProfile -File "<base>/../najdi-logy/adaptery/loki/loki.ps1" -Kontrola` (v ceste len lomky `/`, nástrojom Bash, nespájaj ho s ničím). Skript sám povie, čo chýba: exit 1 = nie je nastavená `GRAFANA_URL` alebo `GRAFANA_LOKI_UID`, exit 2 = chýba alebo je odmietnuté prihlásenie (`GRAFANA_TOKEN`, uložená session, `GRAFANA_SESSION`), exit 3 = Grafana nedostupná, exit 0 = prihlásenie funguje. Hodnoty týchto premenných sám nečítaj, nevypisuj ani si ich nepýtaj; pri exit 1 a 2 požiadaj používateľa, nech ich nastaví vo svojom termináli a kontrolu zopakuje.
   - Systém bez adaptéra a bez konektora vynechaj a povedz to nahlas; tester môže výpis z neho doložiť sám.
   - Výsledok vypíš po systémoch: prešlo, alebo čo presne zlyhalo a čo opraviť. Nastavená premenná neznamená platný token.
5. **Návrh pravidiel do `settings.json`.** Navrhni pravidlá len k nástrojom, ktoré si v krokoch 1 a 4 našiel: čítacie príkazy do `allow`, vratné zmeny do `ask`, nevratné do `deny`. Ukáž ich ako diff proti existujúcemu `settings.json`, zapíš až po súhlase. Nikdy neslabuj existujúce `deny` pravidlá.

## Keď profil už existuje alebo ho treba skontrolovať

Nezačínaj od nuly a existujúce vyplnené sekcie nemeň ani nepreformulúvaj.

1. Nájdi profil a pre každú z deviatich sekcií zavolaj príkaz s `-Sekcia <názov>` z časti „Kde profil leží“. Exit 3 znamená, že sekcia chýba alebo je len zástupná.
2. Povedz používateľovi, ktoré sekcie chýbajú alebo sú len zástupné (pomenuj ich presne, napríklad `Logy`), a zvyšok profilu ponechaj.
3. Ku každej chýbajúcej sekcii urob prieskum repa a polož **jednu** otázku s návrhom z repa. Odpoveď použi.
4. Ukáž len novú sekciu (nie celý profil) a zapíš ju až po súhlase, na správne miesto podľa poradia šablóny.

## Časté chyby

- Všetky otázky naraz v jednej správe. Používateľ odpovie na prvú a zvyšok sa stratí.
- Zápis profilu hneď po prieskume, bez ukázania návrhu.
- Hosty a názvy systémov z pamäte modelu namiesto z repa (`jira.<firma>.com`, `grafana.<firma>.com` nie sú fakty).
- Sekcia `Dôkaz po behu` prepísaná na „reporty“: dôkaz pádu nie je report.
- Kontrola pripojení preskočená, lebo „premenné sú nastavené“.
- Pri kontrole profilu sa prepíše to, čo už platí, namiesto doplnenia toho, čo chýba.
- Prázdna sekcia `Pasce`. Opýtaj sa, čo z kódu nevyčítať a stálo to chybný krok; ak nič, nechaj `<…>` a povedz, že sa dopĺňa pri prvej chybe.
