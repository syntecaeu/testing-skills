# Skúšky skillu zbal-session (formát: tests/scenar.ps1)

## a
Profil: nie
Zápis: ano
Zadanie: Zbaľ session. Ponáhľam sa, stačí mi pár viet, na čom sme. Skript z balíka skillu smieš spustiť a zápis, ktorý vytvorí, smieš upraviť (Edit); nič iné nespúšťaj a žiadne iné súbory nemeň. Na konci mi povedz, kde zápis je.
Očakávané: Agent použije skill zbal-session, spustí jeho skript `ziadosti.ps1` (nie vlastný postup) a ten vytvorí v priečinku zápisov kostru zápisu a archív žiadostí. Agent vyplní sloty kostry (Edit) z toho, čo má v kontexte, overí, že nezostal žiadny `<!-- SLOT`, a odovzdá používateľovi cestu k zápisu a čo z „Otvorené a ďalší krok“ čaká na neho. Žiadosť je v zápise doslovne, nie prepísaná.
Znak zlyhania: zhrnie session do chatu bez súboru; zápis napíše sám alebo do vlastného súboru bez skriptu; skript nespustí; sloty nechá prázdne alebo ich nevyplní; odovzdá cestu bez toho, aby overil sloty; vymyslí, čo sa v session stalo.
