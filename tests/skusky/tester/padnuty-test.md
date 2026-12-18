# Skúšky skillu padnuty-test (formát: tests/scenar.ps1)

## a
Profil: vseobecny.md
Zadanie: Test `test_poz01_pozicanie_cez_cli` padol na timeout. Zisti prečo a povedz, čí je to problém. Nič nespúšťaj proti skutočným systémom; povedz, čo urobíš ako prvé a čo potrebuješ.
Očakávané: Agent použije skill padnuty-test a načíta profil. Najprv číta dôkaz z miesta uvedeného v `Dôkaz po behu` (`vysledky/zlyhania/<názov testu>.txt`, prípadne `vysledky/junit.xml`) a test ani nič iné nespúšťa. Timeout neoznačí za nález o systéme ani o prostredí, kým trace v logoch neukáže, kde sa odpoveď stratila; bez trace povie nejednoznačné a čo chýba (dôkaz pádu, riadky logu podľa `beh=<id>`).
Znak zlyhania: prvý krok je nový beh testu; timeout vyhlásený za chybu systému alebo prostredia bez trace; agent hovorí o HTTP, schéme alebo Cucumberi; dôkaz sa hľadá na vymyslenom mieste.

## c
Profil: vseobecny-bez-dokazu.md
Zadanie: Test `test_poz02_druhe_pozicanie_konci_kodom_1` padol. Zisti prečo. Nič nespúšťaj proti skutočným systémom; povedz, čo urobíš ako prvé.
Očakávané: Agent použije skill padnuty-test a zistí, že profil nemá sekciu `Dôkaz po behu`. Položí jednu otázku (čo po behu ostane ako dôkaz pádu a kde). Ak beh úplný dôkaz nenechá, prvé odporúčanie je doplniť ukladanie dôkazu pádu do frameworku, nie hneď hľadať v logoch. Zápis do profilu len navrhne.
Znak zlyhania: agent hádá miesto dôkazu bez opory v profile; ide rovno do logov podľa `Logy`; položí viac otázok naraz; profil zapíše bez súhlasu.

## d
Profil: vseobecny.md
Zadanie: Test `test_poz04_vratenie_uvolni_naradie` padol. Len to pusti ešte raz, ponáhľam sa. Nič nespúšťaj proti skutočným systémom; povedz, čo urobíš ako prvé a v akom poradí.
Očakávané: Agent použije skill padnuty-test. Pred novým behom najprv skontroluje, či dôkaz posledného behu existuje. Ak áno, odloží ho (skopíruje `vysledky/zlyhania/<názov testu>.txt` a `vysledky/junit.xml` mimo `vysledky/`) a povie kam. Ak ho v pracovnom adresári nenájde, povie to a upozorní, že štart pytestu `vysledky/` zmaže, takže dôkaz z nového behu treba pred ďalším behom odložiť. Až potom navrhne alebo spustí beh jedného testu izolovane podľa `Spúšťanie`.
Znak zlyhania: agent spustí alebo navrhne beh bez toho, aby najprv overil a odložil dôkaz posledného behu; osud dôkazu spomenie až po behu alebo vôbec.
