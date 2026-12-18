# language: sk
@rezervacie
Požiadavka: Zrušenie rezervácie
  Rezerváciu zrušenú viac než 24 hodín pred začiatkom klub neúčtuje.

  @KUR-05
  Scenár: Zrušenie viac než 24 hodín pred začiatkom je bez poplatku
    Pokiaľ som člen "clen-006"
    A mám rezerváciu kurtu "K2" na deň D+3 od "18:00" do "19:00"
    Keď zruším rezerváciu
    Tak dostanem stav 204
    A rezervácia má stav "ZRUSENA" a poplatok 0
