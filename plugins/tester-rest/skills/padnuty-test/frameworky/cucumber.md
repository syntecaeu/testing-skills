# Vrstva Cucumber pre padnuty-test

Načítaj, keď profil v sekcii `Testy` uvádza Cucumber. Sú tu len vlastnosti Cucumberu a Gherkinu; vlastnosti runnera a krokov konkrétneho projektu patria do jeho profilu (`Spúšťanie`, `Pasce`).

## Po páde kroku sa zvyšok scenára preskočí

Cucumber po prvom padnutom kroku ostatné kroky scenára nespustí (stav *skipped*), beží už len `After` hooky.

- Preskočený krok nie je ani úspech, ani pád: o tom, čo meria, nevieš nič. Pri pitve neopisuj ďalšie kontroly scenára ako „prešli“.
- Posledné volanie v dôkaze patrí padnutému kroku, nie poslednému kroku scenára. Keď scenár mal urobiť päť volaní a dôkaz ich má štyri, padol štvrtý krok alebo krok medzi nimi (ak dôkaz zachytáva všetky volania scenára).
- Kontrolný krok (porovnanie A/B, referenčný dotaz) za padajúcim krokom sa v padnutom behu nikdy nespustí. Keď ho pri reprodukcii potrebuješ, daj ho v dočasnej kópii pred padajúci krok.

## `Pozadie:` a zožraté `Kontext:`

Background sa v slovenskom Gherkine (`# language: sk`) píše `Pozadie:`, anglicky `Background:`. **`Kontext:` nie je slovenské kľúčové slovo** (je české). Preklep nespadne: parser zoberie riadok aj kroky pod ním ako voľný popis predošlého `Požiadavka:` alebo `Pravidlo:` a celý blok krokov ticho zmizne.

Scenár potom beží bez prerekvizít: premenné z nich ostanú nerozbalené, prihlási sa iná identita a služba odpovie niečím ako „záznam nenájdený“. Vyzerá to ako nález o službe, pritom sa test len nevykonal. Dry-run to nezachytí, hlási rovnaký počet scenárov.

Ako to odhaliť: prvé volanie alebo prihlásenie v dôkaze musí byť z kroku Background. Ak dôkaz začína rovno krokom scenára, Background nebežal; pozri nadpis bloku vo featuri. To isté platí pre iné jazyky: kľúčové slovo over v zozname jazyka Gherkinu, nie odhadom.

## Dry-run a kontrola syntaxe

Dry-run (Cucumber-JVM `cucumber.execution.dry-run=true` ako systémová property alebo v konfigurácii runnera, cucumber-js `--dry-run`) featury naparsuje a spáruje kroky s definíciami, ale telo žiadneho kroku nespustí. Nájde preklep v syntaxi a krok bez definície (*undefined*).

- Nechytí nič, čo sa ukáže až pri vykonaní: obsah requestu, šablónu, výrazy v krokoch, ani zožraté `Kontext:`.
- Aj dry-run je beh: pri štarte môže upratať miesto dôkazu alebo prepísať report. Dôkaz odlož pred ním (jadro, krok 1).
- Cucumber pri štarte parsuje všetky featury z cesty behu ešte pred filtrovaním podľa tagov. Chyba syntaxe v ktoromkoľvek z nich preto zastaví celý beh aj s tagom, ktorý nič nespĺňa, a nič sa nevolá (Cucumber-JVM hlási `FeatureParserException`, cucumber-js chybu parsovania s menom súboru a riadkom). Pád „všetkého naraz“ hneď po štarte je teda najprv otázka syntaxe niektorého featuru, nie prostredia.

## Tagy v `--tags`

`--tags` (v Cucumber-JVM aj vlastnosť `cucumber.filter.tags`) berie výraz, nie jeden tag: `"@a and not @b"`, `"@a or @b"`, zátvorky. V shelli ho drž v úvodzovkách.

- **Jeden tag môže byť na viacerých scenároch aj featuroch** (skopírovaný feature, varianty verzií). Beh „jedného testu“ potom pustí viac scenárov a ich dôkazy sa zmiešajú. Pred pitvou over, koľko scenárov beh vybral (hlavička behu, report alebo dry-run s tým istým výrazom), a zúž výraz, napr. `"@<ID prípadu> and not @v2"`.
- Tagy sa dedia: tag na `Požiadavka:` platí pre všetky jej scenáre, tag nad `Príklady:` len pre riadky toho bloku. Scenár môže byť vybraný tagom, ktorý v jeho vlastnom riadku nevidno.
