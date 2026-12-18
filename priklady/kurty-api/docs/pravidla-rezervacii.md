# Pravidlá rezervácií kurtov

Zdroj pravdy pre službu Rezervácie kurtov a pre testy. Verzia pravidiel 1.5.

| ID | Pravidlo |
|---|---|
| KUR-01 | Člen si rezervuje voľný kurt na 1 alebo 2 hodiny. Odpoveď `201`, rezervácia má stav `POTVRDENA`. |
| KUR-02 | Kurt, ktorý je v danom čase rezervovaný, sa druhýkrát rezervovať nedá. Odpoveď `409`. |
| KUR-03 | Člen má naraz najviac dve budúce rezervácie. Tretia sa odmietne odpoveďou `422` s kódom `LIMIT_REZERVACII`. |
| KUR-04 | Rezervovať sa dá len v otváracom čase 7:00 – 22:00. Inak `422` s kódom `MIMO_OTVARACIEHO_CASU`. |
| KUR-05 | Rezervácia zrušená viac než 24 hodín pred začiatkom je bez poplatku. Odpoveď `204`, rezervácia má stav `ZRUSENA` a poplatok 0. |
| KUR-06 | Hosť (nečlen) si rezervuje kurt s platbou vopred. Rezervácia má stav `CAKA_NA_PLATBU` a pole `platnaDo` (čas vytvorenia + 15 minút). Nezaplatená rezervácia po `platnaDo` zanikne. Po zaplatení má stav `POTVRDENA`. |

## Stavy rezervácie

| Stav | Význam |
|---|---|
| `POTVRDENA` | rezervácia platí |
| `CAKA_NA_PLATBU` | rezervácia hosťa čaká na platbu, platí do `platnaDo` |
| `ZRUSENA` | rezervácia bola zrušená |

## Zmeny

| Verzia | Dátum | Zmena |
|---|---|---|
| 1.5 | 2026-11-10 | KUR-06: rezervácia hosťa s platbou vopred, stav `CAKA_NA_PLATBU`, pole `platnaDo` |
| 1.4 | 2026-09-02 | KUR-04: otvárací čas predĺžený do 22:00 |
