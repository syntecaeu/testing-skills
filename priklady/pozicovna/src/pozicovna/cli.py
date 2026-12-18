import argparse
import sys

from .sklad import Chyba, Sklad
from .zapis import beh_id, zapis


def main(argv: list[str] | None = None) -> int:
    p = argparse.ArgumentParser(prog="pozicovna")
    pod = p.add_subparsers(dest="prikaz", required=True)
    a = pod.add_parser("pozicaj")
    a.add_argument("nastroj")
    a.add_argument("clen")
    pod.add_parser("vrat").add_argument("nastroj")
    pod.add_parser("zoznam")
    args = p.parse_args(argv)

    beh, sklad = beh_id(), Sklad()
    try:
        if args.prikaz == "pozicaj":
            sklad.pozicaj(args.nastroj, args.clen)
            zapis(beh, "INFO", f"pozicaj nastroj={args.nastroj} clen={args.clen}")
            print(f"{args.nastroj} požičané členovi {args.clen}")
        elif args.prikaz == "vrat":
            poplatok = sklad.vrat(args.nastroj)
            zapis(beh, "INFO", f"vrat nastroj={args.nastroj} poplatok={poplatok:.2f}")
            print(f"{args.nastroj} vrátené, poplatok {poplatok:.2f} EUR")
        else:
            for meno, z in sorted(sklad.nastroje.items()):
                print(f"{meno}: {'požičané ' + z['clen'] if z['clen'] else 'voľné'}")
    except Chyba as e:
        zapis(beh, "WARN", f"{args.prikaz} odmietnute: {e}")
        print(str(e), file=sys.stderr)
        return 1
    return 0
