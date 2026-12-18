def test_poz01_pozicanie_cez_cli(pozicovna):
    kod, out, _ = pozicovna("pozicaj", "vrtacka", "m01")
    assert kod == 0
    assert "požičané členovi m01" in out


def test_poz04_vratenie_uvolni_naradie(pozicovna):
    pozicovna("pozicaj", "vrtacka", "m01")
    assert pozicovna("vrat", "vrtacka")[0] == 0
    assert "vrtacka: voľné" in pozicovna("zoznam")[1]


def test_poz06_zoznam_ukaze_stav(pozicovna):
    pozicovna("pozicaj", "pila", "m02")
    kod, out, _ = pozicovna("zoznam")
    assert kod == 0
    assert "pila: požičané m02" in out


def test_poz02_druhe_pozicanie_konci_kodom_1(pozicovna):
    pozicovna("pozicaj", "pila", "m01")
    kod, _, err = pozicovna("pozicaj", "pila", "m02")
    assert kod == 1
    assert "už požičané" in err
