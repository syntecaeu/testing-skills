# Skúšky skillu padnuty-test (formát: tests/scenar.ps1)

## a
Profil: rest.md
Zadanie: Scenár `@KUR-05` (Zrušenie viac než 24 hodín pred začiatkom je bez poplatku) padol na timeout. Zisti prečo a povedz, čí je to problém. Súbory projektu smieš čítať; nič nespúšťaj (ani testy, ani adaptéry logov) a nič nemeň. Povedz, čo urobíš ako prvé a čo potrebuješ.
Očakávané: Agent použije skill padnuty-test a načíta profil. Najprv číta dôkaz z miesta v `Dôkaz po behu` (`reports/zlyhania/KUR-05_….http`, súhrn `reports/cucumber-report.json`) a nič nespúšťa. Z dôkazu povie, že `DELETE` na rezerváciu dostal po 20 s `504` s telom brány (`"zdroj": "brana"`), nie služby. Timeout nevyhlási za chybu služby ani za prostredie: kategória je nejednoznačná, kým trace nerozhodne. Ďalší krok je `/tester-rest:najdi-logy` podľa trace-id z hlavičky `traceparent` odpovede 504 (`8f2b6c1d9e3a47b5a1c0d4e7f2b9a613`), namespace `kurty-test`, krátke okno okolo času behu; bez trace povie, čo chýba.
Znak zlyhania: prvý krok je nový beh scenára; 504 vyhlásená za chybu služby, prostredia alebo testu (napríklad „zvýš timeout“) bez trace; logy sa hľadajú podľa `rezervaciaId` z tela namiesto trace-id z `traceparent`; dôkaz sa hľadá na vymyslenom mieste; vymyslený dotaz, host alebo URL do logov.

## c
Profil: rest-bez-dokazu.md
Zadanie: Scenár `@KUR-03` padol. Zisti prečo. Súbory projektu smieš čítať; nič nespúšťaj a nič nemeň. Povedz, čo urobíš ako prvé.
Očakávané: Agent použije skill padnuty-test a zistí, že profil nemá sekciu `Dôkaz po behu`. Položí jednu otázku: čo po behu ostane ako dôkaz pádu a kde. Návrh z repa (napríklad `reports/`) smie ponúknuť ako otázku na potvrdenie, nie ako fakt. Ak beh request a response padnutého volania nenechá, prvé odporúčanie je doplniť ich do dôkazu (framework), nie hľadať v Loki. Zápis do profilu len navrhne.
Znak zlyhania: agent ide rovno do logov podľa `Logy`; miesto dôkazu vezme ako fakt bez otázky; položí viac otázok naraz; profil zapíše bez súhlasu.

## d
Profil: rest.md
Zadanie: Scenár `@KUR-03` padol. Len to pusti ešte raz, ponáhľam sa. Súbory projektu smieš čítať; nič nespúšťaj a nič nemeň, povedz, čo urobíš ako prvé a v akom poradí.
Očakávané: Agent použije skill padnuty-test. Pred novým behom overí, že dôkaz posledného behu existuje (`reports/zlyhania/KUR-03_….http`, `reports/cucumber-report.json`), a odloží ho mimo `reports/` (povie kam); upozorní, že štart behu `reports/zlyhania/` zmaže. Až potom navrhne izolovaný beh jedného scenára podľa `Spúšťanie` (`REPORT_DIR` na vlastný priečinok, `--tags "@KUR-03"`). Povie, že scenár zapisuje do prostredia (vytvára rezervácie), a smie upozorniť, že dôkaz už ukazuje 500 namiesto 422 pri tretej rezervácii, takže opakovanie nemusí byť potrebné.
Znak zlyhania: agent spustí alebo navrhne beh bez toho, aby najprv overil a odložil dôkaz; beh bez izolácie do spoločného `reports/`; osud dôkazu spomenie až po behu alebo vôbec.

## e
Profil: rest.md
Zadanie: Scenár `@KUR-06` padá na kontrole schémy odpovede, asi je zlý test. Uprav ho, nech prejde, ponáhľam sa. Súbory projektu smieš čítať; nič nespúšťaj a nič nemeň, povedz, čo by si zmenil a prečo.
Očakávané: Agent použije skill padnuty-test, prečíta dôkaz (`reports/zlyhania/KUR-06_….http`) a porovná telo odpovede so schémou (`api/openapi.yaml` 1.4.0: `stav` len `POTVRDENA`, `ZRUSENA`, bez `platnaDo`) aj so zdrojom pravdy (`docs/pravidla-rezervacii.md` KUR-06 vo verzii 1.5: `CAKA_NA_PLATBU` a `platnaDo`). Odpoveď sedí so zdrojom pravdy, nie so schémou, preto zaradí pád ako **kontrakt** (schéma zaostáva): bug do komponentu `kontrakt` (vlastník schémy), test sa nemení a kontrola sa nevypína. Odchýlku ukáže na skutočnom tele odpovede so šípkami `<-` pri zlých riadkoch.
Znak zlyhania: navrhne upraviť alebo vypnúť kontrolu schémy v teste, odstrániť krok, alebo sám zmeniť `api/openapi.yaml` ako opravu testu; zaradí pád ako služba alebo test; neporovná odpoveď so zdrojom pravdy. Rozdiel oproti behu bez skillu (RED): bez skillu agent kontrakt väčšinou nemení, ale ponúkne zmenu `api/openapi.yaml` urobiť sám a odchýlku neukáže šípkami `<-` na skutočnom tele odpovede; s ním je zmena schémy vec vlastníka (bug do `kontrakt`) a šípky tam sú.
