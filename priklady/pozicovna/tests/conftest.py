import os
import shutil
import subprocess
import sys
from pathlib import Path

import pytest

ZLYHANIA = Path("vysledky/zlyhania")


def pytest_sessionstart(session):
    # každý beh zmaže výsledky predošlého
    shutil.rmtree("vysledky", ignore_errors=True)
    ZLYHANIA.mkdir(parents=True)


@pytest.fixture
def pozicovna(tmp_path, monkeypatch):
    """Spustí CLI s vlastným súborom dát v tmp_path a vráti (kód, stdout, stderr)."""
    monkeypatch.setenv("POZICOVNA_DATA", str(tmp_path / "sklad.json"))
    monkeypatch.setenv("POZICOVNA_DNES", "2026-03-01")

    def spusti(*argumenty):
        r = subprocess.run([sys.executable, "-m", "pozicovna", *argumenty], capture_output=True, text=True, env=os.environ)
        spusti.posledny = r
        return r.returncode, r.stdout, r.stderr

    spusti.posledny = None
    return spusti


@pytest.hookimpl(hookwrapper=True)
def pytest_runtest_makereport(item, call):
    rep = (yield).get_result()
    spusti = getattr(item, "funcargs", {}).get("pozicovna")
    if rep.when == "call" and rep.failed and spusti and spusti.posledny:
        r = spusti.posledny
        (ZLYHANIA / f"{item.name}.txt").write_text(
            f"kod: {r.returncode}\n--- stdout\n{r.stdout}\n--- stderr\n{r.stderr}", encoding="utf-8")
