import pytest

from pozicovna.sklad import Chyba, Sklad


def test_poz01_volne_naradie_sa_da_pozicat(tmp_path):
    s = Sklad(str(tmp_path / "s.json"))
    s.pozicaj("vrtacka", "m01")
    assert s.nastroje["vrtacka"]["clen"] == "m01"


def test_poz02_pozicane_naradie_sa_neda_pozicat_znova(tmp_path):
    s = Sklad(str(tmp_path / "s.json"))
    s.pozicaj("vrtacka", "m01")
    with pytest.raises(Chyba):
        s.pozicaj("vrtacka", "m02")


def test_poz03_clen_ma_najviac_tri_kusy(tmp_path):
    s = Sklad(str(tmp_path / "s.json"))
    for n in ("a", "b", "c"):
        s.pozicaj(n, "m01")
    with pytest.raises(Chyba):
        s.pozicaj("d", "m01")


def test_poz05_poplatok_az_po_lehote(tmp_path, monkeypatch):
    s = Sklad(str(tmp_path / "s.json"))
    monkeypatch.setenv("POZICOVNA_DNES", "2026-03-01")
    s.pozicaj("pila", "m01")
    monkeypatch.setenv("POZICOVNA_DNES", "2026-03-08")
    assert s.vrat("pila") == 0
    s.pozicaj("pila", "m01")
    monkeypatch.setenv("POZICOVNA_DNES", "2026-03-18")
    assert s.vrat("pila") == 1.5
