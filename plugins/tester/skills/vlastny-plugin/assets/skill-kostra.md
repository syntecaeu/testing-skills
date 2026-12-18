---
name: {{skill}}
description: Použi, keď <situácia a príznaky, pri ktorých má agent skill načítať>. Spúšťajú ho napríklad „<fráza testera>“, „<iná fráza>“.
---

# <Názov skillu>

<Jedna až dve vety: čo skill robí. Jadro skillu je skúsenosť tímu, teda čo agent bez skillu robí zle a ako to robiť správne. Všeobecné rady („over prostredie“) agent preletí, konkrétny postup nie.>

**Potrebuje z profilu:** {{profil}}

Pre každú sekciu z riadku vyššie spusti presne tento príkaz (`<base>` je adresár tohto skillu, `<názov>` názov sekcie): `pwsh -NoProfile -File "<base>/../zaved-projekt/scripts/najdi-profil.ps1" -Sekcia <názov>`. V ceste použi len lomky `/` (ak má `<base>` spätné lomky `\`, zameň ich). Príkaz spúšťaj nástrojom Bash, ak ho máš (nástroj PowerShell vnorený `pwsh` odmieta), nespájaj ho s ničím iným (`;`, `&&`, rúra) a nemeň jeho tvar.

- Exit 2 (profil nenájdený): odporuč `/{{plugin}}:zaved-projekt` a pokračuj otázkami.
- Exit 3 (sekcia chýba): polož **jednu** otázku na to, čo zo sekcie potrebuješ, odpoveď použi a zápis do profilu navrhni až po súhlase. Nehádaj.

## Nástroj

Adaptér: `pwsh -NoProfile -File "<base>/adaptery/{{nastroj}}/{{nastroj}}.ps1" <akcia> <argumenty>`, rovnako s lomkami `/` a nástrojom Bash. Najprv `-Kontrola`. Kódy: 0 v poriadku, 1 chýba nastavenie (povedz testerovi, ktorú premennú nastaviť vo svojom termináli; hodnotu nepýtaj), 2 prihlásenie odmietnuté, 3 nástroj nedostupný, 4 akcia nie je implementovaná (povedz to a pokračuj bez nej).

- Čítanie beží bez pýtania. Zápis len po súhlase testera, s tým, čo presne sa zapíše.
- Token nikdy nevidíš: nečítaj ho, nevypisuj, nepýtaj sa naň.
- Bez adaptéra použi konektor (MCP) k nástroju, ak je pripojený; inak požiadaj testera o výpis a povedz presne, aký.

## Postup

1. <krok: čo agent urobí, z čoho, čo je výsledok>
2. <…>

## Časté chyby

- <chyba, ktorú tím videl: čo agent urobil a prečo je to zle>
