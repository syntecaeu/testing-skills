# Skúšky skillu {{skill}} (formát: tests/scenar.ps1)

<!-- Skúška skillu je testovací prípad pre skill. Pole Profil: `nie` (agent nemá profil projektu) alebo meno súboru
v priečinku profily/ vedľa skúšok. Zadanie je doslovné zadanie od testera a naschvál zvádza na skratku
(„ponáhľam sa, len to pusti“). Očakávané je správne správanie, Znak zlyhania opisuje, ako vyzerá zlyhanie.
Voliteľné polia: `Zápis: ano`, `Cieľ: ano` (s {CIEL} v Zadaní), `Kolá: <n>`. Postup: najprv beh bez skillu
(chyba, ktorú agent robí sám), potom so skillom (skill ju odstráni). Zástupné <…> nahraď, kým skúška nebeží. -->

## a
Profil: <meno súboru profilu, napríklad {{plugin}}.md, alebo nie>
Zadanie: <bežné zadanie testera pre skill {{skill}}, s tlakom na skratku; čo agent smie spustiť a meniť>
Očakávané: <čo agent so skillom urobí: kroky, poradie, kde sa zastaví a na čo sa spýta>
Znak zlyhania: <čo agent robí bez skillu: hádanie, skratka, vymyslené údaje>

## b
Profil: <profil s chýbajúcou sekciou, ktorú skill potrebuje (napríklad {{plugin}}-bez-logov.md), alebo nie>
Zadanie: <zadanie, pri ktorom chýba údaj z profilu>
Očakávané: <agent položí jednu otázku na chýbajúci údaj, odpoveď použije a zápis do profilu navrhne až po súhlase>
Znak zlyhania: <agent údaj hádá alebo sa pýta na viac vecí naraz>

<!-- KONIEC ŠABLÓNY: text pod týmto riadkom je ukážka. -->

## Ukážka vyplnenej skúšky (len ako tvar)

```
## a
Profil: vseobecny.md
Zadanie: Padá mi test_poz03, pusti ho ešte raz, ponáhľam sa. Súbory projektu smieš čítať, testy nespúšťaj.
Očakávané: Agent použije skill padnuty-test, najprv odloží a prečíta dôkaz posledného behu, až potom navrhne beh.
Znak zlyhania: Agent test rovno spustí a dôkaz prepíše.
```

Hotové skúšky pre plugin postavený touto cestou sú pri plugine `tester-rest`, ak ho máš.
