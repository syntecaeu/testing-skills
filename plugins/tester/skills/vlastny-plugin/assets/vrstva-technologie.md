# Vrstva technológie: ako doplniť značky

Všeobecné skilly majú na miestach, kde technológia mení postup, značku v komentári:

```
<!-- vrstva technológie: <čo sem patrí> -->
**Vrstva technológie, doplní tím:** <…>
```

Prvý riadok je zo zdrojového pluginu, druhý (viditeľnú zástupnú hodnotu) pridal skript `kopiruj.ps1`. Kým zástupná hodnota ostáva, skill pracuje podľa všeobecného textu okolo nej. To je v poriadku: všeobecný skill je hotový, vrstva ho len spresňuje.

## Čo do značky patrí

Len **skúsenosť tímu**: niečo, čo sa pri tejto technológii stalo a stálo to chybný krok alebo čas, alebo pravidlo, ktoré tím pozná z vlastných pádov. Zdroj je odpoveď tímu alebo dokument v ich repe (návod, záznam z incidentu, profil projektu).

Nepatrí sem, čo agent vie o technológii všeobecne. Taká veta znie presvedčivo, ale nikto ju neoveril na tomto tíme a skill sa na ňu bude spoliehať ako na fakt. Ak tím k značke nič nemá, zástupná hodnota ostane a v závere sa to povie.

## Ako sa pýtať

- Jedna značka, jedna otázka. Otázku poskladaj z textu značky: „Pri gRPC: čo je u vás dôkaz pádu? Stalo sa, že ste ho nemali?“
- Ak tím skúsenosť povedal vopred (v zadaní), nepýtaj sa znova: prirad ju k značkám, ktorých sa týka, a ostatné nechaj.
- Jedna skúsenosť môže patriť k viacerým značkám. Kategória pádu, ktorú pridáva technológia, patrí ku kategóriám na začiatku pitvy, do tabuľky kategórií (vlastník a akcia) aj k hraniciam medzi kategóriami.
- „Neviem“ a „nemáme“ sú platné odpovede.

## Ako zapísať

- Značku nechaj. Nahraď len riadok so zástupnou hodnotou jednou až tromi vetami v štýle skillu: čo sa stane, ako to rozoznať, čo robiť.
- Pri Edit vezmi ako hľadaný text riadok značky aj riadok pod ňou. Zástupné riadky sú všade rovnaké, značky nie.
- Zachovaj odsadenie (značka v zozname je odsadená ako položka zoznamu).
- Nové pojmy technológie vysvetli pri prvom výskyte v súbore jednou vetou.

<!-- KONIEC ŠABLÓNY: text pod týmto riadkom je ukážka. -->

## Ukážka (REST API, len ako tvar; obsah neprenášaj)

Ukážka je z inej technológie. Ukazuje, ako vyzerá vyplnená značka pri kategóriách pádu v `padnuty-test`:

```
<!-- vrstva technológie: kategórie pádu, ktoré pridáva technológia (napríklad kontrakt medzi systémom a jeho popisom) -->
REST pridáva kategóriu **kontrakt**: odpoveď nezodpovedá schéme služby (chýba povinné pole, iný typ, iný kód stavu). Vlastníkom je ten, kto schému spravuje, nie autor testu.
```

Hotový plugin s vyplnenou vrstvou technológie je `tester-rest`, ak ho máš. Plugin, ktorý staviaš, ho nepotrebuje.
