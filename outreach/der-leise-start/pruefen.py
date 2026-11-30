#!/usr/bin/env python3
"""Der leise Start: ISO auf virtuelle Festplatten schreiben und beide Boot-Wege prüfen."""

import os
import select
import shutil
import subprocess
import sys
import time
from pathlib import Path


QEMU = os.environ.get("QEMU_SYSTEM_X86_64", "qemu-system-x86_64")
OVMF = os.environ.get("OVMF_FD", "/usr/share/ovmf/OVMF.fd")


def pfad_fuer_qemu(pfad: Path) -> str:
    if QEMU.lower().endswith(".exe") and os.name != "nt":
        return subprocess.check_output(["wslpath", "-w", str(pfad)], text=True).strip()
    return str(pfad)


def erstelle_testplatte(iso: Path, platte: Path) -> None:
    groesse = max(1024**3, iso.stat().st_size + 16 * 1024**2)
    with platte.open("wb") as ziel:
        ziel.truncate(groesse)
        with iso.open("rb") as quelle:
            shutil.copyfileobj(quelle, ziel, length=8 * 1024**2)
        ziel.flush()
        os.fsync(ziel.fileno())


def lese_bis(prozess, marke: bytes, ausgabe: bytearray, zeit: int) -> bool:
    ende = time.monotonic() + zeit
    while marke not in ausgabe:
        rest = ende - time.monotonic()
        if rest <= 0:
            return False
        bereit, _, _ = select.select([prozess.stdout], [], [], min(rest, 0.25))
        if not bereit:
            continue
        teil = os.read(prozess.stdout.fileno(), 65536)
        if not teil:
            return False
        ausgabe.extend(teil)
    return True


def teste_boot(iso: Path, platte: Path, protokoll: Path, uefi: bool) -> bool:
    befehl = [
        QEMU,
        "-machine", "pc,accel=tcg",
        "-cpu", "max",
        "-m", "3G",
        "-smp", "4",
        "-vga", "std",
        "-drive", f"file={pfad_fuer_qemu(platte)},format=raw,if=ide",
        "-nographic",
        "-no-reboot",
    ]
    if uefi:
        befehl.extend(["-bios", pfad_fuer_qemu(Path(OVMF))])

    prozess = subprocess.Popen(
        befehl,
        stdin=subprocess.PIPE,
        stdout=subprocess.PIPE,
        stderr=subprocess.STDOUT,
        bufsize=0,
    )
    ausgabe = bytearray()
    gelungen = False
    try:
        if not lese_bis(prozess, b"asm-llm> ", ausgabe, 240):
            raise RuntimeError("Kein llm.asm-Prompt innerhalb von 240 Sekunden.")
        prozess.stdin.write(b"/halt\n")
        prozess.stdin.flush()
        rest, _ = prozess.communicate(timeout=45)
        ausgabe.extend(rest)
        gelungen = (
            prozess.returncode == 0
            and b"Powering off bare-metal VM" in ausgabe
        )
    except (RuntimeError, subprocess.TimeoutExpired) as fehler:
        print(f"Fehler: {fehler}", file=sys.stderr)
    finally:
        if prozess.poll() is None:
            prozess.kill()
            prozess.wait()
        protokoll.write_bytes(ausgabe)

    name = "UEFI" if uefi else "BIOS"
    if gelungen:
        print(f"PASS: {name} bootet von der virtuellen Festplatte und fährt herunter.")
    else:
        print(f"FAIL: {name}. Details stehen in {protokoll}", file=sys.stderr)
    return gelungen


def main() -> int:
    if len(sys.argv) != 3:
        print("Benutzung: pruefen.py <ISO> <Prüfungsordner>", file=sys.stderr)
        return 2

    iso = Path(sys.argv[1]).resolve()
    ordner = Path(sys.argv[2]).resolve()
    if not iso.is_file():
        print(f"Fehler: ISO nicht gefunden: {iso}", file=sys.stderr)
        return 1

    lauf = time.strftime("%Y%m%d-%H%M%S")
    ordner = ordner / f"pruefung-{lauf}-{os.getpid()}"
    ordner.mkdir(parents=True, exist_ok=False)

    ergebnisse = []
    for name, uefi in (("bios", False), ("uefi", True)):
        platte = ordner / f"festplatte-{name}.img"
        protokoll = ordner / f"{name}.log"
        print(f"Schreibe die ISO auf eine virtuelle {name.upper()}-Festplatte.")
        erstelle_testplatte(iso, platte)
        ergebnisse.append(teste_boot(iso, platte, protokoll, uefi))

    if all(ergebnisse):
        print("PASS: BIOS und UEFI sind bereit für eine leere Festplatte.")
        return 0
    print("FAIL: Mindestens ein Boot-Weg hat nicht funktioniert.", file=sys.stderr)
    return 1


if __name__ == "__main__":
    raise SystemExit(main())
