# Adaptér nástroja: rozhranie

Adaptér je skript `skills/<skill>/adaptery/<nastroj>/<nastroj>.ps1` v plugine tímu. Skill ho volá vždy rovnako, nástroj za ním sa dá vymeniť. Kostru vytvorí `kopiruj.ps1` z `adapter-kostra.ps1`; je spustiteľná, ale akcie hlásia „nie je implementované“, kým ich tím nedopíše.

## Zásada: token nikdy nevidíš

- Prihlasovacie údaje sú len v premenných prostredia alebo v uloženej session v dátovom adresári (`Get-AdresarDat`). Nikdy v repe, v profile, v argumentoch príkazu ani v chate.
- Skript ich nikdy nevypíše, ani v chybe. Všetko, čo ide na výstup alebo na disk, prejde cez `Skry-Tajomstva`.
- Agent sa na token nepýta a nečíta ho. Keď chýba, skript pomenuje premennú a tester ju nastaví vo svojom termináli.
- Mená premenných: nástroj, ktorý už má zaužívané mená, ich dostane v kostre od `kopiruj.ps1` (Jira: `JIRA_SITE`, `JIRA_EMAIL`, `JIRA_API_TOKEN`; GitLab: `GITLAB_TOKEN` a `GITLAB_HOST` (host, na ktorý smie token ísť; volanie dostane host a projekt parametrami `-Server` a `-Projekt` z profilu); Loki cez Grafanu: `GRAFANA_URL`, `GRAFANA_LOKI_UID`, `GRAFANA_TOKEN`). Iný nástroj dostane vzor `<NASTROJ>_URL` (adresa) a `<NASTROJ>_TOKEN` (token), podľa potreby ďalšie s tou istou predponou. Mená si nevymýšľaj nanovo, keď ich nástroj alebo profil projektu už určuje.

## Spoločné pre každý adaptér

- `-Kontrola`: bez siete overí, že nastavenie je úplné (premenné existujú, hodnoty nevypíše). Keď tím dopíše prihlásenie, `-Kontrola` urobí aj jedno **čítacie** volanie.
- Kódy ukončenia: `0` v poriadku, `1` chýba vstup alebo nastavenie, `2` prihlásenie odmietnuté (len HTTP 401 a 403), `3` nástroj nedostupný alebo dotaz zlyhal, `4` akcia nie je implementovaná. **404 pri čítaní konkrétneho záznamu** (tiket, pipeline, job) je `3` s hláškou, že záznam sa nenašiel, nie `2`: agent by inak povedal testerovi, že má zlé prihlásenie. A naopak, pri `2` skill nikdy netvrdí, že záznam neexistuje.
- Čítanie beží bez pýtania. Zápis (založenie, zmena, komentár) len po súhlase testera, so zálohou pôvodného stavu a s kontrolou spätným načítaním.
- **Povinné polia pri založení.** Tracker zvyčajne odmietne založenie bez povinného poľa (projektová verzia, prostredie), takže ho nemožno doplniť až po založení. Akcia `polia` ich vypíše; zápis nového tiketu musí vedieť vziať ľubovoľné ďalšie polia (napríklad `-PoliaJson <súbor>`: súbor UTF-8 s poľami v tvare API trackera, ktorý sa zlúči s poľami adaptéra) a pri odmietnutí vypísať meno poľa. Hodnoty patria do súboru, nie do príkazového riadku: príkaz `pwsh -File` neparsuje čiarkou oddelený zoznam ako pole (`-Komponenty A,B` príde ako jeden text), preto zoznamové parametre rozdeľ v skripte sám.
- **Dátový adresár.** `Get-AdresarDat` prednostne číta premennú `SKILLY_DATA_DIR`. Skúška ju nastaví na čerstvý priečinok, aby zálohy a uložené session nešli do dátového adresára autora.
- **Časy z odpovedí nástroja nekonvertuj.** `Invoke-RestMethod` aj `ConvertFrom-Json` z textu v tvare dátumu urobia `DateTime` v čase počítača. Hodnota, ktorú adaptér vypíše a skill neskôr vráti na porovnanie (napríklad „zmenené“ pri zápise s kontrolou, že sa tiket medzitým nezmenil), potom nesedí s tým, čo vráti nástroj. Čítaj cez `Invoke-WebRequest` a `ConvertFrom-Json -DateKind String` (pwsh 7.5 a novší); v staršom pwsh 7 preveď `DateTime` späť na text s posunom zóny.
- Výstup je text pre agenta: krátky, bez farieb, dlhé riadky orezané, tajomstvá maskované.
- **Parametre podľa druhu nástroja.** Kostra má len parametre svojho druhu: `-Od` a `-Do` adaptér logov, `-Ocakavane` a `-Potvrdene` (bez neho zápis len nanečisto) adaptér trackera. Adaptér CI dostane **host a cestu projektu parametrami** `-Server` a `-Projekt` (hodnoty zo sekcie profilu `CI a repozitár`, skill ich nikdy nehádá ani neberie z premennej prostredia). `-Server` porovná s hostom, ktorý si tester nastavil v premennej, a pri nezhode token nepošle (kód `1`). Ďalšie parametre pridaj podľa akcií, ktoré tím dopíše (napríklad limit, počet riadkov logu), nie podľa iného druhu.
- **CI je len čítanie.** Akcie `zoznam`, `pipeline` a `log` nič nemenia. Zápis (znova spustiť, zrušiť, zlúčiť, komentovať) nie je akcia adaptéra: skill ho spustí priamo príkazom nástroja až po výslovnom súhlase testera. Log jobu adaptér skráti na koniec (počet riadkov je parameter) a hlavička povie, koľko riadkov bolo celkovo.
- **Adaptér nad príkazom (CLI).** Keď je nástroj príkaz v PATH (napríklad `glab`), adaptér ho volá a chýbajúci príkaz je kód `3`. Prihlásenie nástroja ostáva jeho vec (premenná alebo uložené prihlásenie nástroja), adaptér len maskuje výstup. Offline test dá **atrapu príkazu** (skript pod rovnakým menom) na začiatok PATH child procesu a overí, aké argumenty dostala.

## Test adaptéra bez skutočného nástroja

Adaptér sa overuje dvakrát: offline testom, ktorý beží kedykoľvek a bez tokenu, a raz na skutočnom nástroji (tester spustí `-Kontrola` a jedno čítanie vo svojom termináli). Offline test:

- **Falošný server** na lokálnom porte: `System.Net.HttpListener` v `Start-Job`, ktorý na cesty, ktoré adaptér volá, vráti pripravené odpovede (aj 401, 404 a 500) a požiadavky zapíše do súboru, aby test videl, čo adaptér poslal. Po teste job zastav.
- **Základná adresa z premennej** (`<NASTROJ>_URL` alebo zaužívané meno nástroja) ukazuje na falošný server; adaptér nesmie mať adresu napevno.
- **Dočasný dátový adresár**: premenné, z ktorých `Get-AdresarDat` skladá cestu, nastav v teste na dočasný priečinok, aby test nečítal skutočnú uloženú session ani nepísal zálohy medzi skutočné.
- **Vymyslený token** (napríklad `test-tajne-123`) a kontrola, že nie je vo výstupe, v chybe ani v zálohe.
- Čo overiť: chýbajúca premenná → `1` s menom premennej; 401 → `2` a hláška o prihlásení, nie „neexistuje“; 404 pri čítaní → `3`; pri zápise záloha pred zápisom, spätné načítanie a porovnanie; bez súhlasu (`-Potvrdene`) na server nejde nič.

## Rozhranie podľa skillu

| Skill | Nástroj | Volanie | Výstup |
|---|---|---|---|
| `najdi-logy` | systém logov | `<nastroj>.ps1 <identifikátor> -Od <čas> -Do <čas>` | riadky logu k identifikátoru v okne, s maskovanými tajomstvami; počet riadkov a či sa výsledok orezal |
| `novy-bug` | bug tracker | `<nastroj>.ps1 najdi <text>` | zoznam kandidátov na duplicitu (ID, názov, stav) |
| | | `<nastroj>.ps1 precitaj <ID>` | celý tiket: polia, popis, komentáre |
| | | `<nastroj>.ps1 polia <projekt> <typ>` | povinné polia a ich povolené hodnoty |
| | | `<nastroj>.ps1 zapis <ID alebo nový> <súbor>` | zápis po súhlase: záloha pôvodného stavu, zápis, spätné načítanie a porovnanie |
| `ci-stav` | CI a repozitár | `<nastroj>.ps1 zoznam -Server <host> -Projekt <cesta>` | otvorené zmeny (merge requesty), ich stav |
| | | `<nastroj>.ps1 pipeline <ID> -Server <host> -Projekt <cesta>` | stav pipeline a jej jobov |
| | | `<nastroj>.ps1 log <job> -Server <host> -Projekt <cesta>` | koniec logu jobu, s maskovanými tajomstvami |

Čas v `-Od` a `-Do`: počet hodín dozadu alebo dátum a čas.

## Keď adaptér nie je

Skill použije konektor (MCP) k tomu istému nástroju, ak je pripojený. Inak požiada testera o výpis a povie, čo presne potrebuje (identifikátor, okno, filter). Adaptér pre nástroj, ktorý tím nevie overiť na skutočnej inštancii, sa nepíše: ostane kostra a skill to v závere povie.

<!-- KONIEC ŠABLÓNY: text pod týmto riadkom je ukážka. -->

## Ukážka (Grafana Loki, len ako tvar)

```
pwsh -NoProfile -File "<base>/adaptery/loki/loki.ps1" <id> -Od 6 -Do 3
pwsh -NoProfile -File "<base>/adaptery/loki/loki.ps1" -Kontrola
```

Adaptér Loki číta `GRAFANA_URL`, `GRAFANA_LOKI_UID` a token z `GRAFANA_TOKEN` alebo uloženú session. Hotové adaptéry (Loki, Jira Cloud, glab) sú v plugine `tester-rest`, ak ho máš.
