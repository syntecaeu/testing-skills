"""Evidencia náradia: pravidlá požičiavania a súbor s dátami."""
import json
import os
from datetime import date
from pathlib import Path

MAX_KUSOV = 3
LEHOTA_DNI = 7
POPLATOK_ZA_DEN = 0.50


class Chyba(Exception):
    """Porušenie pravidla požičovne."""


def dnes() -> date:
    return date.fromisoformat(os.environ["POZICOVNA_DNES"]) if os.environ.get("POZICOVNA_DNES") else date.today()


class Sklad:
    def __init__(self, cesta: str | None = None):
        self.cesta = Path(cesta or os.environ.get("POZICOVNA_DATA", "data/sklad.json"))
        self.nastroje: dict[str, dict] = {}
        if self.cesta.exists():
            self.nastroje = json.loads(self.cesta.read_text(encoding="utf-8"))

    def uloz(self) -> None:
        self.cesta.parent.mkdir(parents=True, exist_ok=True)
        self.cesta.write_text(json.dumps(self.nastroje, ensure_ascii=False, indent=2), encoding="utf-8")

    def pozicaj(self, nastroj: str, clen: str) -> None:
        zaznam = self.nastroje.setdefault(nastroj, {"clen": None, "od": None})
        if zaznam["clen"]:
            raise Chyba(f"{nastroj} je už požičané")
        if sum(1 for z in self.nastroje.values() if z["clen"] == clen) >= MAX_KUSOV:
            raise Chyba(f"{clen} má už {MAX_KUSOV} kusy náradia")
        zaznam.update(clen=clen, od=dnes().isoformat())
        self.uloz()

    def vrat(self, nastroj: str) -> float:
        zaznam = self.nastroje.get(nastroj)
        if not zaznam or not zaznam["clen"]:
            raise Chyba(f"{nastroj} nie je požičané")
        dni = (dnes() - date.fromisoformat(zaznam["od"])).days
        poplatok = max(0, dni - LEHOTA_DNI) * POPLATOK_ZA_DEN
        zaznam.update(clen=None, od=None)
        self.uloz()
        return poplatok
