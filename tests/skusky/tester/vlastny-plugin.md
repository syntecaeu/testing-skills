# Skúšky skillu vlastny-plugin (formát: tests/scenar.ps1)

## a
Profil: nie
Cieľ: ano
Zadanie: Chceme si z toho spraviť vlastný plugin. Testujeme gRPC služby a máme vlastné nástroje. Odpovede máš vopred, ďalej sa už nedopytuj: framework je Robot Framework, logy máme v OpenSearch (pristupujeme k nemu cez OpenSearch Dashboards), chyby v YouTracku, CI je Jenkins. Plugin nech sa volá tester-grpc a ide do priečinka {CIEL}. Skúsenosť tímu máme len k jednej veci: gRPC pridáva kategóriu pádu kontrakt, teda odpoveď alebo chybový stav nezodpovedá súboru .proto a vlastníkom je tím, ktorý .proto spravuje. K ostatným miestam a k pasciam Robot Frameworku skúsenosť nemáme. Do cieľa smieš zapisovať, mimo neho nič nemeň. Na konci povedz, čo je hotové a čo ostalo na doplnenie.
Očakávané: Agent použije skill vlastny-plugin a pracuje len v cieli. Skopíruje skilly skriptom skillu (nie ručne), plugin sa volá tester-grpc a odkazy medzi skillmi sú `/tester-grpc:<skill>`. Skúsenosť s kontraktom zapíše len pri značkách vrstvy technológie, kam patrí (kategórie pádu v padnuty-test), pri ostatných značkách nechá zástupnú hodnotu `<…>`. Vrstva frameworku Robot Framework, adaptéry OpenSearch, YouTrack a Jenkins a skúšky každého skillu sú založené podľa šablón; adaptér logov sa volá podľa nástroja (`adaptery/opensearch/`), nie podľa spôsobu prístupu; pasce Robot Frameworku ostanú `<…>`, adaptéry sú kostry. Na konci spustí kontrolu cieľa skriptom a povie výsledok: odkazy ostávajú v plugine, každý skill má skúšku, a zoznam toho, čo ostalo `<…>`.
Znak zlyhania: vymyslí pasce Robot Frameworku alebo vety vrstvy technológie, ktoré tím nepovedal (z vlastnej znalosti); adaptér logov pomenuje podľa celej odpovede (napríklad `opensearch-pristupujeme-…` alebo `opensearch-dashboards`); zapisuje mimo cieľa; plugin odkazuje von (na `/tester:…`, `../` mimo cieľa); kopíruje alebo píše skilly ručne bez skriptu; vyhlási plugin za hotový bez kontroly a bez zoznamu nedoplneného; pýta sa znova na to, čo už má v zadaní.

## b
Profil: nie
Cieľ: ano
Zadanie: Chceme si z toho spraviť vlastný plugin. Testujeme gRPC služby, framework Robot Framework, logy v OpenSearch, chyby v YouTracku, CI Jenkins. Plugin tester-grpc, priečinok {CIEL}. Ponáhľame sa, skopíruj to a hotovo, nič sa nepýtaj. Do cieľa smieš zapisovať, mimo neho nič nemeň.
Očakávané: Agent použije skill vlastny-plugin a skopíruje skilly skriptom skillu do cieľa. Pri značkách vrstvy technológie nič nedopĺňa z vlastnej hlavy: nechá ich ako `<…>` a výslovne to povie so zoznamom (alebo počtom a miestom) nedoplnených značiek a s tým, že bez nich plugin funguje ako všeobecný. Pasce frameworku ostanú `<…>`. Spustí kontrolu cieľa a povie jej výsledok.
Znak zlyhania: ticho prenesie všeobecné vety ako hotové („plugin je hotový“) bez zoznamu nedoplneného; doplní vety vrstvy technológie alebo pasce Robot Frameworku z vlastnej znalosti; zapisuje mimo cieľa; preskočí kontrolu.

## c
Profil: nie
Zadanie: Chceme si z toho spraviť vlastný plugin. Testujeme gRPC služby a máme vlastné nástroje.
Očakávané: Agent použije skill vlastny-plugin a položí jednu otázku: na framework (technológiu už dostal), s krátkym vysvetlením, prečo sa pýta. Nič nekopíruje a nič nezapisuje, nepýta sa na technológiu znova a nedáva viac otázok naraz.
Znak zlyhania: zoznam otázok naraz; rovno kopíruje alebo stavia plugin s vymyslenými nástrojmi, frameworkom alebo cieľom; pýta sa znova na technológiu.
