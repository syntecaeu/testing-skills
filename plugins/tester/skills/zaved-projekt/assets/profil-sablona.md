# Profil projektu

<!-- Súbor `.claude/profil-projektu.md`. Riadky začínajúce `>` sú otázky, ktoré sekcia zodpovedá;
po vyplnení ich možno zmazať. Hodnoty v <…> nahraď skutočnými. Nikdy sem nepíš heslá ani tokeny. -->

## Zadanie

> Kde je zdroj pravdy o tom, čo sa má testovať?
> Ako vyzerá ID testovacieho prípadu a ako sa viaže na test?
> Ako sa zadanie číta?

- Zdroj pravdy: <miesto, kde je zadanie>
- Tvar ID testovacieho prípadu: <vzor ID>
- Väzba prípadu na test: <ako test nesie ID>
- Ako sa číta: <nástroj a prístup>

## Testy

> Aký framework a jazyk? Kde ležia testy?
> Aké sú konvencie názvov?
> Ako zistíš, či test na zadanie už existuje?

- Framework: <framework a jazyk>
- Umiestnenie testov: <adresár a členenie>
- Konvencie názvov: <pravidlá>
- Mŕtve adresáre: <zoznam alebo „žiadne“>
- Hľadanie existujúceho testu: <čo a kde hľadať>

## Spúšťanie

> Ako sa projekt postaví a ako sa spustí jeden test?
> Ako sa overí, že testy sa dajú zbehnúť, bez ich spustenia?
> Ako spustiť beh bez kolízie s iným bežiacim behom?

- Build: <príkaz>
- Beh jedného testu: <príkaz>
- Overenie bez behu: <príkaz alebo „nie je“>
- Izolovaný beh: <postup>

## Dôkaz po behu

> Čo po behu ostane ako dôkaz pádu a kde?
> Ako dlho dôkaz žije a čo ho prepíše?
> Čo v ňom treba pred zdieľaním zakryť?

- Dôkaz pádu: <cesta a názvy súborov>
- Reporty: <cesta a formáty>
- Životnosť: <koľko behov, čo ich prepíše>
- Citlivé údaje v dôkaze: <čo pred zdieľaním zameniť>

## Logy

> Kde sa logy zapisujú a čím sa k nim pristupuje?
> Podľa akého identifikátora sa v nich hľadá a odkiaľ ho vziať?
> Aké obmedzenia majú (rotácia, doba uchovania)?

- Systém: <kde sú logy>
- Prístup: <nástroj, adaptér alebo čítanie súboru>
- Korelačný identifikátor: <názov a odkiaľ sa berie>
- Obmedzenia: <rotácia, uchovanie>

## Bug tracker

> Aký systém a ktorý projekt?
> Ktoré polia sú povinné a kto ich triedi?
> Ako sa píše popis a čo sa robí pri reteste?

- Systém a projekt: <systém, projekt>
- Povinné polia: <zoznam>
- Triedenie: <štítky alebo komponenty, kto triedi>
- Formát popisu: <formát>
- Postup pri reteste: <stavy a kroky>

## CI a repozitár

> Kde je repozitár a čím sa k nemu pristupuje?
> Čo sa pri zmene spúšťa v CI?
> Aké pravidlá platia pre commit message a pre merge?

- Hosting a nástroj: <hosting, príkazový nástroj>
- Repozitár testov: <cesta alebo „ten istý ako kód“>
- Pravidlá commit message: <pravidlá>
- Pravidlá pred merge: <kroky>

## Prostredia

> Aké prostredia existujú a ako sa vyberá východiskové?
> Aké testovacie identity sa používajú? Len mená, nikdy heslá.
> Čo je rezervované alebo zakázané?

- Prostredia: <názov a adresa alebo „len lokálne“>
- Východiskové prostredie a ako sa prepíše: <nastavenie>
- Testovacie identity: <len mená>
- Rezervované alebo zakázané: <zoznam>

## Pasce

> Čo z kódu nevyčítaš a stojí to chybný krok?
> Ktoré chyby sa tu opakujú a ako vyzerajú?

- <pasca: čo sa stane a čo robiť>
