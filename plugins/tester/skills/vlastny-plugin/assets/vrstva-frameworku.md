# Vrstva {{framework}} pre {{skill}}

Načítaj, keď profil v sekcii `Testy` uvádza {{framework}}. Sú tu len vlastnosti frameworku, ktoré tím zažil. Vlastnosti konkrétneho projektu (runner, kroky, dáta) patria do profilu, do sekcií `Spúšťanie` a `Pasce`.

**Pasce sa nevymýšľajú.** Každá sekcia nižšie je skúsenosť tímu: stalo sa to a stálo to chybný krok. Kým tím žiadnu nemá, ostáva tu `<…>` a skill pracuje bez tejto vrstvy. Obsah dokumentácie frameworku sem nepatrí, agent ho pozná aj bez neho.

## <pasca: čo sa stane, jednou vetou>

- **Čo sa stane:** <…>
- **Ako to rozoznať (v dôkaze pádu alebo v teste):** <…>
- **Čo robiť:** <…>
- **Kde sa to ukázalo:** <tiket, beh alebo commit, z ktorého tím pascu pozná>

## Overenie bez behu a jeho hranice

- **Príkaz:** <…, rovnaký ako v profile v `Spúšťanie`>
- **Čo nájde:** <…>
- **Čo nenájde (ukáže sa až pri behu):** <…>

<!-- KONIEC ŠABLÓNY: text pod týmto riadkom je ukážka a skript kopiruj.ps1 ho do cieľa neprenesie. -->

## Ukážka vyplnenej pasce (Cucumber, len ako tvar; obsah neprenášaj)

Ukážka je z inej technológie a iného tímu. Ukazuje, ako má vyplnená pasca vyzerať, nie čo do nej napísať.

## Po páde kroku sa zvyšok scenára preskočí

- **Čo sa stane:** Cucumber po prvom padnutom kroku ostatné kroky scenára (v syntaxi Gherkin) nespustí, hlási ich ako *skipped*.
- **Ako to rozoznať:** posledný dôkaz patrí padnutému kroku, nie poslednému kroku scenára; kontroly za ním v behu nie sú.
- **Čo robiť:** preskočené kroky v pitve neopisuj ako „prešli“; kontrolný krok, ktorý treba, daj v dočasnej kópii pred padajúci krok.
- **Kde sa to ukázalo:** pitva, ktorá tvrdila, že porovnanie za padajúcim krokom prešlo.

Hotová vrstva frameworku je v plugine `tester-rest` (`skills/padnuty-test/frameworky/cucumber.md`), ak ho máš. Plugin, ktorý staviaš, ho nepotrebuje.
