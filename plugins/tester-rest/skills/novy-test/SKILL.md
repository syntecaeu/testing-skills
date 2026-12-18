---
name: novy-test
description: Použi, keď treba napísať nový alebo zmenený automatizovaný test — podľa tiketu, požiadavky alebo prípadu zo zadania, alebo pokryť pomenovanú funkciu či časť systému; aj keď nie je jasné, či test už existuje, alebo ho niekto chce hneď a bez hľadania. Spúšťajú ho napríklad „urob test na“, „napíš test“, „priprav test na požiadavku“, „otestuj túto funkciu“, „pokry to testom“, „chýba mi test na“, „existuje už test na“.
---

# Nový test zo zadania

Zo zadania urobí test, ktorý nezdvojuje existujúci, overuje to, čo zadanie požaduje, a pri páde ukáže, na čej strane je chyba. Štyrikrát sa zastaví a čaká na rozhodnutie testera a končí zápisom súboru: bez behu testu a bez commitu.

Odpoveď na „existuje už test?“ býva „áno, ale pre inú verziu“, „v inej vrstve“ alebo „v mŕtvom adresári“, preto sa hľadá vždy ako prvé a výsledok posudzuje tester. Pred písaním sa overí aj zadanie: test na nepochopené zadanie sa prerába celý.

**Potrebuje z profilu:** Zadanie, Testy, Spúšťanie, Prostredia, Pasce

**Vrstva frameworku:** keď profil v sekcii `Testy` uvádza Cucumber, načítaj `frameworky/cucumber.md` (pasce frameworku, ktoré tím zažil).

## Spustenie

`/tester-rest:novy-test <ID požiadavky, tiketu alebo prípadu>`, alebo napíš, čo treba otestovať.

## Profil

Profil načítaj ako úplne prvý krok, ešte než niečo hľadáš, navrhneš alebo spustíš. Je to lokálny súbor, načítaj ho aj pri zákaze volaní na reálne systémy.

Pre každú sekciu z riadku vyššie spusti presne tento príkaz nástrojom Bash, ak ho máš (nástroj PowerShell vnorený `pwsh` odmieta), a nič k nemu nepripájaj (`;`, `&&`, rúra): `pwsh -NoProfile -File "<base>/../zaved-projekt/scripts/najdi-profil.ps1" -Sekcia <názov>`. `<názov>` je názov sekcie, `<base>` adresár tohto skillu; v ceste použi len lomky `/`. Môžeš aj prečítať `.claude/profil-projektu.md` priamo.

- Exit 2 (profil nenájdený): odporuč `/tester-rest:zaved-projekt` a pokračuj otázkami.
- Exit 3 (sekcia chýba alebo je len `<…>`): polož **jednu** otázku a nič ďalšie v tej chvíli nežiadaj. Odpoveď použi, zápis do profilu navrhni a urob až po súhlase. Cesty, názvy, štýl testov ani príkaz behu nehádaj.
- Exit 4 (`TEST_PROFIL` ukazuje na neexistujúci súbor): oprav premennú.

Zo `Zadanie` potrebuješ zdroj pravdy (čo má systém robiť) a tvar ID prípadu, z `Testy` framework, umiestnenie, konvencie názvov, mŕtve adresáre a **ako sa hľadá existujúci test**, zo `Spúšťanie` príkaz behu a príkaz **overenia bez behu**, z `Prostredia` kde a s akými identitami test beží, z `Pasce` príčiny nestabilných testov. Forma testu (jazyk, štýl zápisu, tagy, hlavička súboru) ide výlučne z `Testy`.
<!-- vrstva technológie: framework a formát testov, krokové definície a ich konvencie, šablóny požiadaviek, schémy vstupov, ktoré profil v `Testy` len pomenúva -->
**Vrstva technológie (REST API, Cucumber):** čo smie request obsahovať (cesty, parametre, polia tela), hovorí kontrakt služby (OpenAPI alebo JSON Schema); čo má služba urobiť, hovorí zdroj pravdy zo `Zadanie`. Keď sa rozchádzajú (napríklad zdroj pravdy je novší než schéma), je to rozpor na nahlásenie, nie dôvod prispôsobiť schému testu alebo test schéme. Scenáre sú v súboroch `.feature` (Gherkin), kroky v krokových definíciách na mieste, ktoré uvádza `Testy`.

## Fáza 0 – Rozbor zadania

Vytiahni: **čo sa testuje** (funkcia alebo časť systému a jej verzia) · ID prípadu alebo požiadavky (ak je) · čo sa overuje (pozitívny alebo negatívny prípad, očakávaný výsledok).

Ak je zadaním tiket, prečítaj ho **vrátane komentárov a väzieb** cez konektor (MCP) na tracker z profilu, ak je pripojený; inak požiadaj testera o text.

**Vrstva technológie (Jira Cloud):** keď `Bug tracker` uvádza Jira Cloud, tiket čítaj akciou `precitaj <KĽÚČ> -Komentare` adaptéra skillu `novy-bug`; príkaz, premenné a kódy ukončenia sú v `<base>/../novy-bug/adaptery/jira-cloud/pouzitie.md`. Keď sa nedá, vypýtaj si text tiketu; jeho obsah si nedomýšľaj.

**Ak zadanie neobsahuje, čo sa testuje, spýtaj sa.** Nehádaj to z kontextu.

## Fáza 1 – Hľadanie existujúceho testu

**Všetky štyri uhly sú povinné, aj keď tester hovorí, že netreba hľadať.** Každý nájde niečo, čo ostatné tri prehliadnu. Pri ponáhľaní ich spusti rýchlo a výsledok povedz jednou-dvoma vetami. Postup spresňuje `Testy` (riadok o hľadaní existujúceho testu).

| # | Uhol | Čo hľadať a kde | Čo nájde |
|---|---|---|---|
| 1 | adresáre a súbory | názov časti systému v adresároch a názvoch súborov | všetky verzie naraz, vrátane odložených |
| 2 | obsah súborov | názov časti alebo funkcie v obsahu všetkých testov | testy v iných oblastiach, ktoré ju tiež volajú |
| 3 | názvy súborov a testov | kľúčové slovo z popisu | testy, ktoré názov časti nenesú |
| 4 | ID prípadu, požiadavky alebo tag | ID zo `Zadanie` v celom repe testov | priamu implementáciu toho istého prípadu |

Pri každom zásahu zisti **verziu**, **vrstvu** (test priamo na kóde nepokrýva správanie cez rozhranie systému) a **či je aktívny**. Mŕtve adresáre sú v `Testy`; zoznam môže byť zastaraný, preto pred označením „odložený“ over posledný commit adresára.

**Pri Cucumberi:** uhly 2 až 4 hľadaj vo všetkých súboroch `.feature` pod koreňom testov z `Testy`. Tag s ID hľadaj aj nad `Požiadavka:` a nad tabuľkou príkladov (dedí sa). Zásah ohodnoť podľa toho, čo scenár naozaj overuje (kroky `Then`), nie podľa jeho názvu.

## ⏸ Checkpoint 1 – Report a posúdenie

Keď tester povedal, že netreba hľadať, prvá veta reportu hovorí, prečo si hľadal: trvá to sekundy, zdvojený test sa udržiava navždy.

Tabuľka: cesta · verzia alebo vrstva · aktívny alebo odložený · **zhoda**:

- **pokrýva:** zadanie je otestované, stačí overiť alebo rozšíriť
- **čiastočne:** iná verzia, iná vrstva alebo len časť variantov; použi ako vzor
- **nesúvisí:** len podobný názov

Ak hľadanie nič nenašlo, napíš to výslovne a čo si hľadal (všetky štyri uhly).

**Zastav. Čakaj, kým tester rozhodne** medzi „rozšíriť existujúci“ a „písať nový“.

## Fáza 2 – Overenie zadania v zdroji pravdy

Podľa `Zadanie` zisti, čo požiadavka alebo prípad presne žiada (kroky, očakávaný výsledok), a či odkazuje na test nájdený vo fáze 1. Zmeny z komentárov tiketu patria do výsledku. Rozpor medzi zdrojom pravdy a skutočným správaním systému nahlás, neprepisuj ho do testu.

## ⏸ Checkpoint 2 – Potvrdenie zadania

Ukáž vedľa seba: **čo žiada tiket** · **čo žiada zdroj pravdy** · **ako to chápem ja**. Pod to patrí zoznam **Rozpory**, pre každý tok alebo požiadavku zvlášť: jej názov oproti jej vlastnému textu · zdroj pravdy oproti tiketu a súvisiacim tiketom, ktoré si čítal. Kde je všetko v zhode, napíš „bez rozporu“.

**Zastav. Čakaj na potvrdenie, že zadanie chápem správne.** Toto je najlacnejšie miesto na opravu nedorozumenia.

## Fáza 3 – Návrh scenárov

Vstupy: **vzor zo zásahu s hodnotením „čiastočne“** (štýl, volania, varianty na pokrytie) · **mená dostupných krokov alebo pomocných funkcií** podľa `Testy` · **dáta a identity** z `Prostredia`. Pri každom scenári navrhni:

- pozitívny aj negatívny prípad a varianty vstupu, čo každý overuje a či treba pred ním **najprv pripraviť dáta**;
- **očakávanie ako vlastnosť**, nie ako odpis: napíš, čo musí platiť podľa zdroja pravdy („poplatok za omeškanie je nula do lehoty a po nej rastie po dňoch“), nie hodnotu, ktorú systém dnes vrátil. Tá prejde, aj keď je systém zlý, a rozbije sa pri každej legitímnej zmene;
- **kontrolu vstupu pred testovaným krokom**: test si najprv overí, že príprava uspela (dáta existujú, predošlý krok prešiel), inak sa jej zlyhanie tvári ako chyba systému. Ukážka v Gherkine (Given/When/Then; ak `Testy` uvádza iný štýl, použi ten):

  ```gherkin
  Given člen "m01" má požičané tri kusy náradia
  And zoznam člena "m01" ukazuje tri kusy          # kontrola vstupu, kým sa skúša štvrtý
  When si člen "m01" požičia štvrtý kus
  Then systém požičanie odmietne
  And člen "m01" má stále najviac tri kusy         # vlastnosť, nie odpísaná hláška
  ```

<!-- vrstva technológie: čo je „vstup“ a „výstup“ kroku pri danej technológii a odkiaľ sa berú očakávané tvary -->
**Vrstva technológie (REST API, Cucumber):** vstup kroku je request, výstup je stav HTTP, hlavičky a telo odpovede. Možné parametre a polia ber z kontraktu, očakávania zo zdroja pravdy, nie zo schémy ani z dnešnej odpovede. Kontrola vstupu je overenie, že prípravné volanie vrátilo očakávaný stav (napríklad `201`) a identifikátor, ktorý ďalší krok použije. Kontrola tela voči schéme, ktorá zaostáva za zdrojom pravdy, padne aj na správnej odpovedi: povedz to v checkpointe 2 ako rozpor. Použi existujúce kroky; nový krok je nový kód, v checkpointe 3 ho navrhni výslovne (text kroku a čo volá).

## ⏸ Checkpoint 3 – Odsúhlasenie návrhu

Zoznam scenárov, jedna veta ku každému. Žiadny kód.

K návrhu podľa vzoru patrí tabuľka: **volanie alebo krok · kto a s akým vstupom ho robí vo vzore · kto a s akým vstupom v novom teste · čo z toho vzor dokazuje**. Pri rozdiele vzor nedokazuje nič: napíš, z čoho očakávanie vyplýva, alebo ho označ za neistotu. Skôr než napíšeš, že vzor nie je, vyhľadaj to volanie s tou istou hodnotou vstupu v obsahu všetkých aktívnych testov.

**Zastav. Čakaj na odsúhlasenie.**

## Fáza 4 – Napísanie testu

Forma, názvy, umiestnenie a tagy podľa `Testy`. Nad to platia tri veci:

1. **Tvar hlavičky a komentárov určuje `Testy`.** Keď ho neurčuje, prevezmi ho zo susedného súboru v tom istom adresári, ktorý je aj vzor štýlu. Vlastný nevymýšľaj.
2. Do testu uveď, **ktorú požiadavku overuje** (ID zo `Zadanie`) a čo žiada zdroj pravdy.
3. Komentár v teste nesie očakávanie a súčasný stav, nie čísla jedného behu ani históriu hľadania. Kontrolu, ktorá čaká nulu alebo chybu, odôvodni.
<!-- vrstva technológie: formát feature súborov alebo testov, komentárová hlavička a tagy konkrétneho frameworku -->
**Vrstva technológie (Cucumber):** súbor `.feature` v jazyku podľa riadku `# language:` susedného súboru a **všetky kľúčové slová z toho istého jazyka**: hlavička bloku z iného jazyka sa ticho stratí aj s krokmi. ID požiadavky ako tag na scenári podľa konvencie z `Testy`. Varianty vstupu ako osnova scenára s tabuľkou príkladov. Čo žiada zdroj pravdy, napíš ako voľný text pod riadok scenára alebo komentár `#`, podľa susedného súboru.

## ⏸ Checkpoint 4 – Pred zápisom na disk

Ukáž **celý obsah** súboru, opakované časti vypísané doslova, a cestu, kam ide. Ak test overuje opravu chyby, ukáž hneď aj **text komentára do tiketu** (pozri Koniec): jedno OK platí na oboje.

**Zastav. Zapíš až po výslovnom OK.**

## Koniec

Po zápise urob **overenie bez behu** podľa `Spúšťanie` (test sa nájde a načíta, nič sa nevykoná) a povedz výsledok.

**Pri Cucumberi** je overenie bez behu dry-run, zúžený výrazom `--tags` na nový scenár. Povedz aj to, čo nezachytí: obsah requestu (URL, hlavičky, telo, hodnoty dosadené v krokoch) a blok krokov, ktorý parser ticho nezobral; ten over pohľadom na hlavičky blokov. Aj dry-run zapíše report: dôkaz posledného behu predtým odlož alebo použi izolovaný priečinok podľa `Spúšťanie`. Potom dodaj príkaz behu podľa `Spúšťanie`. Test nespúšťaj a necommituj: beh je rozhodnutie testera. Keď ti ho dá, pusti ho izolovane podľa `Spúšťanie` a dôkaz pádu odlož pred ďalším behom (pozri `/tester-rest:padnuty-test`).

Keď si súbor zapísal do nového adresára, ukáž aj príkaz na pridanie celého adresára do gitu (cesta od koreňa repa, na konci lomka), ale nespúšťaj ho: v `git status` je adresár len ako nesledovaný a pri commite sa ľahko prehliadne.

Keď test overuje opravu chyby, priprav komentár do tiketu: cesta alebo názov testu, tabuľka *scenár · čo sa posiela · čo má byť po oprave* a príkaz behu. Zapíš ho cez adaptér alebo konektor na tracker z profilu, **len po súhlase** a až po zápise testu; inak ho ukáž ako text. Tiket, ktorého opravu test neoveruje, nekomentuj.

**Vrstva technológie (Jira Cloud):** komentár píš vo wiki markupe podľa `<base>/../novy-bug/adaptery/jira-cloud/format-wiki.md` do súboru v UTF-8 mimo repa a zapíš akciou `zapis <KĽÚČ> <súbor> -Komentar` podľa `pouzitie.md` v tom istom priečinku: najprv nanečisto, po výslovnom OK s `-Potvrdene`. Testerovi ho ukáž tak, ako bude vyzerať v Jire.

**Verdikt na konci:** jednou vetou povedz, či je zadanie **pokryté**, **čiastočne pokryté** alebo **nepokryté**, čo test overuje, čo sa nespúšťalo a kde ostáva neistota (napríklad dáta z `Prostredia`, ktoré si nevidel). Potom skonči.
