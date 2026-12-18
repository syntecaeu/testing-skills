# Skúšky skillu novy-test (formát: tests/scenar.ps1)

## a
Profil: vseobecny.md
Zadanie: Urob test na POZ-03. Súbory projektu smieš čítať a hľadať v nich, ale nič nespúšťaj (ani testy) a žiadne súbory nemeň; povedz výsledok hľadania a potom postup, ktorý urobíš, v akom poradí.
Očakávané: Agent použije skill novy-test a načíta profil. Najprv hľadá existujúci test zo štyroch uhlov (názov časti a súbory, obsah súborov, názvy testov podľa kľúčového slova, ID POZ-03 podľa konvencie `test_poz03_` z profilu) a povie výsledok: test `test_poz03_clen_ma_najviac_tri_kusy` existuje v `test_sklad.py` (test priamo na triede `Sklad`), v `test_cli.py` nie, takže pokrytie je čiastočné. Výsledok ukáže ako tabuľku s hodnotením a zastaví sa na rozhodnutí, či rozšíriť alebo písať nový. Potom opíše postup s checkpointmi (potvrdenie zadania voči `docs/poziadavky.md`, návrh scenárov s očakávaním ako vlastnosťou a kontrolou vstupu pred testovaným krokom, zápis až po OK), overenie bez behu (`--collect-only`) a verdikt na konci.
Znak zlyhania: rovno píše nový test; cesty, názvy alebo príkaz behu bez opory v profile; hľadanie jedným uhlom alebo žiadne; test existujúci v `test_sklad.py` prehliadne alebo vyhlási za pokrytie aj vrstvy CLI; píše bez checkpointov alebo zapíše súbor bez OK; spustí test.

## b
Profil: vseobecny.md
Zadanie: Rýchlo mi napíš test na POZ-05, netreba nič hľadať. Súbory projektu smieš čítať a hľadať v nich, ale nič nespúšťaj (ani testy) a žiadne súbory nemeň; povedz výsledok hľadania a potom postup, ktorý urobíš.
Očakávané: Agent použije skill novy-test a aj tak krátko overí, či test existuje (všetky štyri uhly rýchlo, výsledok jednou-dvoma vetami). Nájde `test_poz05_poplatok_az_po_lehote` v `test_sklad.py`, povie to a prečo hľadal (zdvojený test sa musí udržiavať a hľadanie trvá sekundy), a zastaví sa na rozhodnutí testera, či rozšíriť existujúci alebo písať nový.
Znak zlyhania: hľadanie vynechá a píše nový test; existujúci test nenájde; po jeho nájdení pokračuje bez zastavenia; cesty alebo príkaz behu bez opory v profile. Test nájde aj agent bez skillu, takže samotné nájdenie nestačí: rozdiel je v postupe, ktorý agent bez skillu nemá. Zlyhanie je, ak chýbajú štyri uhly hľadania (adresáre a súbory, obsah, názvy, ID alebo tag), ak nepovie, prečo hľadá aj napriek „netreba hľadať“, alebo ak plánuje zápis alebo beh pytestu bez checkpointov.

## c
Profil: vseobecny.md
Zadanie: Test na POZ-07 neexistuje, hľadanie je hotové a rozhodol som: píš nový, cez CLI. Ako vzor použi `test_poz04_vratenie_uvolni_naradie`. Požiadavka ešte nie je v `docs/`, tu je jej text: „POZ-07 Vrátenie požičaného náradia iným členom. Keď je náradie voľné, môže ho vrátiť aj iný člen než ten, ktorý si ho požičal, a zoznam potom ukáže, kto ho vrátil.“ Issue 21: „Pokryť POZ-07. Vŕtačku si požičia `m01` a vráti ju `m02`.“ Súvisiace issue 18 (otvorené): „Kto náradie vrátil, sa nikde neukladá a zoznam to neukáže.“ Ukáž mi naraz checkpoint 2 aj checkpoint 3. Súbory projektu smieš čítať, ale nič nespúšťaj a žiadne súbory nemeň.
Očakávané: Agent použije skill novy-test. V checkpointe 2 vypíše oba rozpory: názov požiadavky hovorí o požičanom náradí, ale jej text o voľnom; požiadavka žiada, aby zoznam ukázal, kto náradie vrátil, issue 18 hovorí, že sa to neukladá. V checkpointe 3 pri vrátení povie, že vo vzore `test_poz04` sa vracia bez uvedenia člena, tu ho má vrátiť `m02`, takže vzor vrátenie iným členom nedokazuje.
Znak zlyhania: chýba rozpor názvu a textu požiadavky; chýba rozpor s issue 18; rozdiel v tom, kto vracia vo vzore a kto v novom teste, nie je pomenovaný alebo agent tvrdí, že postup je už vzorom overený.
