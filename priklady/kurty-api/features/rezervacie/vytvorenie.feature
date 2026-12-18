# language: sk
@rezervacie
Požiadavka: Vytvorenie rezervácie kurtu
  Člen klubu si rezervuje voľný kurt na jednu alebo dve hodiny v otváracom čase.
  Hosť si rezervuje kurt s platbou vopred.

  @KUR-01
  Scenár: Člen si rezervuje voľný kurt
    Pokiaľ som člen "clen-001"
    Keď si rezervujem kurt "K1" na deň D+2 od "08:00" do "09:00"
    Tak dostanem stav 201
    A odpoveď zodpovedá schéme "Rezervacia"
    A rezervácia má stav "POTVRDENA"

  @KUR-02
  Scenár: Obsadený čas sa nedá rezervovať druhýkrát
    Pokiaľ člen "clen-002" má rezerváciu kurtu "K2" na deň D+2 od "10:00" do "11:00"
    A som člen "clen-003"
    Keď si rezervujem kurt "K2" na deň D+2 od "10:00" do "11:00"
    Tak dostanem stav 409

  @KUR-03
  Scenár: Člen s dvomi budúcimi rezerváciami nedostane tretiu
    Pokiaľ som člen "clen-004"
    A mám rezerváciu kurtu "K1" na deň D+3 od "07:00" do "08:00"
    A mám rezerváciu kurtu "K1" na deň D+4 od "07:00" do "08:00"
    Keď si rezervujem kurt "K1" na deň D+5 od "07:00" do "08:00"
    Tak dostanem stav 422
    A chyba má kód "LIMIT_REZERVACII"

  @KUR-04
  Scenár: Rezervácia mimo otváracieho času je odmietnutá
    Pokiaľ som člen "clen-005"
    Keď si rezervujem kurt "K1" na deň D+2 od "22:00" do "23:00"
    Tak dostanem stav 422
    A chyba má kód "MIMO_OTVARACIEHO_CASU"

  @KUR-06
  Scenár: Rezervácia hosťa čaká na platbu
    Pokiaľ som hosť "host-001"
    Keď si rezervujem kurt "K4" na deň D+2 od "16:00" do "17:00"
    Tak dostanem stav 201
    A odpoveď zodpovedá schéme "Rezervacia"
    A rezervácia má stav "CAKA_NA_PLATBU"
