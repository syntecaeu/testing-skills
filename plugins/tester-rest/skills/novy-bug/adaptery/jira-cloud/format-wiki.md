# Jira Cloud: wiki markup pre popis a komentár

Adaptér `jira-cloud.ps1` posiela popis a komentáre cez REST v2 ako **wiki markup**; prevod do interného formátu Jiry robí Jira sama. Píš teda tak ako pre starší Jira Server. Text patrí do súboru v UTF-8, ktorý dostane `zapis`. Tento súbor zhŕňa len to, čo skill potrebuje pri písaní popisu; pravidlá obsahu (čo má v bugu byť) sú v `SKILL.md`.

## Zápis

| Čo | Zápis |
|---|---|
| nadpis | `h2. Prejav`, `h3. …` |
| tučné | `*text*` |
| odrážka, číslovaný zoznam | `* …`, `# …` |
| názov atribútu alebo identifikátor v texte | `{{názov}}` |
| blok kódu alebo údajov | `{noformat}…{noformat}` |
| tabuľka | hlavička `\|\|a\|\|b\|\|`, riadky `\|x\|y\|` |
| odkaz na tiket | `[KĽÚČ-123\|https://<firma>.atlassian.net/browse/KĽÚČ-123]` |
| zmienka osoby | `[~accountid:<accountId>]` (accountId z komentára alebo pridelenia v tikete) |

## Pravidlá, ktoré chránia text

- **Názvy atribútov vždy podfarbené**: menom zo zdroja (schéma, odpoveď služby), v `{{…}}`, neskloňované, bez prekladu do opisu. Mimo `{{…}}` Jira číta `_slovo_` ako kurzívu, `[x]` ako odkaz, `{x}` ako makro a `-slovo-` ako prečiarknutie, takže napríklad `stav_platby_hosta` sa rozbije. Platí to aj v tučnej úvodnej vete a v bunkách tabuliek; podfarbený názov v ADF tučný nebýva, to nevadí.
- **Názov makra ani v `{{…}}` nie.** `{{code}}`, `{{noformat}}`, `{{quote}}`, `{{panel}}`, `{{color}}`, `{{anchor}}` Jira prečíta ako makro: prvý výskyt otvorí blok, ďalší ho zavrie a všetko medzi nimi (aj riadky tabuľky) skončí v jednej bunke. Pole s názvom `code` píš s hodnotou, ako je v údajoch: `{{"code": "E42"}}`. `zapis` taký text odmietne.
- **Nadpis `hN.` má nad sebou prázdny riadok.** Inak ho Jira prilepí k predošlému bloku (za odrážkou z neho urobí tučný odsek). `zapis` taký text odmietne. Prázdny súbor `zapis` odmietne tiež, lebo by zmazal celý popis.
- **Odkaz na tiket len pod číslom**: `[KĽÚČ-123|plná URL]`. Holý kľúč, holá URL aj `[KĽÚČ-123]` zobrazí Jira Cloud ako kartu s celým názvom cudzieho tiketu a veta sa stratí. Platí aj v bunke tabuľky a vo vete. `zapis` odmietne holý kľúč s predponou projektu, do ktorého píšeš (kľúč v bloku `{noformat}` alebo v odkaze je v poriadku). Rovnaký holý tvar vznikne, keď sa komentár upraví v prehliadači; po ručnej úprave ho prečítaj späť a odkazy oprav.
- **Blok údajov do `{noformat}`**, nie `{code}`: `{code}` bez jazyka Jira niekedy zafarbí ako zdrojový kód a pri zápise ho môže prepísať na `{noformat}`, čo spätné načítanie hlási ako rozdiel.
- **Bunka tabuľky je jeden riadok.** Prázdnu bunku píš `–` (`||` by bola hlavička). Dlhé cesty, identifikátory a ukážky údajov patria von z buniek do bloku `{noformat}` nad tabuľkou; v bunke ostane krátka značka.

## Tabuľky a šírka stĺpcov

Wiki markup šírku stĺpcov nevie nastaviť a adaptér ju nenastavuje. Jira ju prispôsobí obsahu, takže stĺpce držia čitateľné len vtedy, keď sú bunky krátke. Preto:

- entitu, ktorá sa v tikete opakuje (dve rezervácie, dve platby, dvaja používatelia), pomenuj raz krátkou značkou a tou istou ju píš v tabuľkách aj vo vete: značky skracujú bunky a zároveň rozlíšia veci rovnakého typu;
- dlhý text patrí do viet pod tabuľku alebo do `{noformat}`, nie do bunky;
- v tabuľke variantov dávaj vedľa seba očakávané a skutočné, aby bolo vidieť, ktorý variant je v poriadku.

## Ukážka údajov so šípkami `<-`

Rozdiel v tvare údajov ukáž na skutočnom výpise v bloku `{noformat}`. Pri každom zlom riadku pridaj `<-` a napíš, čo tam má byť; pri vnorení pomenuj úroveň (`<- OBAL`, `<- POLOŽKA`). Tabuľka je súhrn, blok ukáže, kde presne je rozdiel.

```
{noformat}
{ "kod": "E1",
  "polozky": [ { "typ": null } ]   <- POLOŽKA: typ má byť "A", prišlo null
}
{noformat}
```

## Overenie po zápise

- `zapis` po zápise načíta tiket späť (v2) a porovná text so súborom. V2 po zápise často vráti pôvodný wiki text, aj keď sa zobrazenie líši, takže zhoda textu nezaručí, že tabuľky a zmienky vyzerajú dobre.
- Prvý zápis každého druhu (tabuľka, zmienka, komentár) si preto otvor aj v prehliadači. Render vopred v Jira Cloud nie je.
- Pri prepise popisu použi `-Ocakavane <zmenené>` z `precitaj`: keď sa tiket medzitým zmenil, nezapíše sa nič. Tiket nemaj pri zápise otvorený v editore.
- Návrh ukáž testerovi tak, ako bude vyzerať v Jire (nadpisy ako nadpisy, tabuľka ako tabuľka), nie ako surový markup. Markup je v súbore, ktorý sa zapisuje.
