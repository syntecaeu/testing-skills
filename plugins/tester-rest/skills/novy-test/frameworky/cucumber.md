# Vrstva Cucumber pre novy-test

Načítaj, keď profil v sekcii `Testy` uvádza Cucumber. Scenáre sú v Gherkine (jazyk scenárov v tvare Given/When/Then, ktorého kľúčové slová majú preklady do mnohých jazykov; jazyk súboru určuje riadok `# language:`). Sú tu len vlastnosti frameworku, ktoré tím zažil. Vlastnosti konkrétneho projektu (runner, kroky, dáta) patria do profilu, do sekcií `Testy`, `Spúšťanie` a `Pasce`.

## Kľúčové slovo z iného jazyka Gherkinu ticho zmaže blok krokov

- **Čo sa stane:** súbor je v jednom jazyku (napríklad `# language: sk`), ale hlavička bloku je z iného: české `Kontext:` alebo anglické `Background:` namiesto slovenského `Pozadie:`. Parser ju nespozná. Keď je na mieste pozadia (pod hlavičkou `Požiadavka:` alebo pravidla), zoberie ju aj s krokmi pod ňou ako voľný popis a celý blok krokov ticho zmizne. Nič nespadne a dry-run hlási rovnaký počet scenárov. Scenáre potom bežia bez prípravy (bez prihlásenia, bez dát) a pád vyzerá ako chyba systému.
- **Ako to rozoznať:** v teste je každá hlavička bloku (pozadie, scenár, osnova scenára, príklady) kľúčové slovo jazyka súboru; over ho v zozname jazykov Gherkinu (aj s veľkými písmenami, kľúčové slovo je presný text), nie odhadom, lebo blízke jazyky sa ľahko zamenia. V dôkaze pádu prvé volanie nepatrí prípravnému bloku.
- **Čo robiť:** hlavičky blokov kopíruj zo susedného súboru v tom istom jazyku. Pred ukázaním obsahu v checkpointe 4 prejdi každý riadok končiaci dvojbodkou a porovnaj ho s jazykom súboru.

## Jeden tag na viacerých scenároch

- **Čo sa stane:** tag s ID požiadavky už nesie iný scenár (skopírovaný súbor, variant pre inú verziu) alebo ho nesie celá `Požiadavka:` (tag nad ňou platí pre všetky jej scenáre). Beh „jedného testu“ podľa tagu potom pustí viac scenárov a ich výsledky a dôkazy sa zmiešajú.
- **Ako to rozoznať:** hľadanie podľa ID (uhol 4) nájde viac zásahov, aj nad `Požiadavka:` a nad tabuľkou príkladov; dry-run s tým istým výrazom `--tags` ukáže, koľko scenárov vyberie.
- **Čo robiť:** v checkpointe 1 povedz, koľko scenárov tag nesie a kde. Pri novom scenári navrhni rozlíšenie podľa konvencie z `Testy`, nevymýšľaj vlastnú.

## Overenie bez behu a jeho hranice

- **Príkaz:** dry-run podľa `Spúšťanie` v profile (cucumber-js `--dry-run`, Cucumber-JVM `cucumber.execution.dry-run=true`), zúžený tým istým výrazom `--tags` ako beh testu.
- **Čo nájde:** chybu syntaxe vo featuri, krok bez definície (*undefined*), krok s viacerými definíciami (*ambiguous*) a počet scenárov, ktoré výraz `--tags` vyberie.
- **Čo nenájde (ukáže sa až pri behu):** telo žiadneho kroku sa nevykoná a nič sa nevolá, takže obsah requestu (URL, hlavičky, telo, hodnoty dosadené v krokoch), šablóny a dáta ostanú neoverené. Nenájde ani blok krokov, ktorý parser ticho nezobral (prvá pasca vyššie), ani to, či existujú dáta a identity v prostredí.
- **Aj dry-run je beh:** formáty reportu sa zapíšu (napríklad JSON report do priečinka výsledkov), takže pred ním odlož dôkaz posledného behu alebo použi izolovaný priečinok podľa `Spúšťanie`.
