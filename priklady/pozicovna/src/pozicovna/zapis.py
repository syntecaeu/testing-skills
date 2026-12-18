"""Textový log aplikácie: logs/pozicovna.log, po 1 MB sa premenuje na pozicovna.log.1 (starší sa zahodí)."""
import os
import uuid
from datetime import datetime
from pathlib import Path

LOG = Path("logs/pozicovna.log")
LIMIT = 1_000_000


def beh_id() -> str:
    return os.environ.get("POZICOVNA_BEH") or uuid.uuid4().hex[:8]


def zapis(beh: str, uroven: str, sprava: str) -> None:
    LOG.parent.mkdir(parents=True, exist_ok=True)
    if LOG.exists() and LOG.stat().st_size > LIMIT:
        LOG.replace(LOG.with_name(LOG.name + ".1"))
    cas = datetime.now().isoformat(timespec="seconds")
    with LOG.open("a", encoding="utf-8") as f:
        f.write(f"{cas} {uroven} beh={beh} {sprava}\n")
