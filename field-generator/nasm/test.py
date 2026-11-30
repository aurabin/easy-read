#!/usr/bin/env python3
"""Startet den NASM-Feldgenerator in QEMU und prüft die serielle Steuerung."""

import os
import select
import subprocess
import sys
import time
from pathlib import Path


QEMU = os.environ.get("QEMU_SYSTEM_X86_64", "qemu-system-x86_64")


def qemu_path(path: Path) -> str:
    if QEMU.lower().endswith(".exe") and os.name != "nt":
        return subprocess.check_output(["wslpath", "-w", str(path)], text=True).strip()
    return str(path)


def read_until(proc, marker: bytes, data: bytearray, timeout: float) -> bool:
    end = time.monotonic() + timeout
    while marker not in data:
        left = end - time.monotonic()
        if left <= 0:
            return False
        ready, _, _ = select.select([proc.stdout], [], [], min(left, 0.25))
        if not ready:
            continue
        chunk = os.read(proc.stdout.fileno(), 65536)
        if not chunk:
            return False
        data.extend(chunk)
    return True


def main() -> int:
    if len(sys.argv) != 2:
        print("Benutzung: test.py <field.iso>", file=sys.stderr)
        return 2
    iso = Path(sys.argv[1]).resolve()
    if not iso.is_file():
        print(f"ISO fehlt: {iso}", file=sys.stderr)
        return 1

    command = [
        QEMU,
        "-machine", "pc,accel=tcg",
        "-cpu", "max",
        "-m", "512M",
        "-smp", "1",
        "-vga", "std",
        "-cdrom", qemu_path(iso),
        "-device", "isa-debug-exit,iobase=0xf4,iosize=0x04",
        "-nographic",
        "-no-reboot",
    ]
    proc = subprocess.Popen(
        command,
        stdin=subprocess.PIPE,
        stdout=subprocess.PIPE,
        stderr=subprocess.STDOUT,
        bufsize=0,
    )
    output = bytearray()
    try:
        if not read_until(proc, b"PNP_OK", output, 30):
            raise RuntimeError("Keine PCI-Geraete innerhalb von 30 Sekunden.")
        if not read_until(proc, b"FIELD_READY 1", output, 90):
            raise RuntimeError("Kein FIELD_READY innerhalb von 90 Sekunden.")
        for number in range(1, 7):
            proc.stdin.write(str(number).encode("ascii"))
            proc.stdin.flush()
            if not read_until(proc, f"FIELD {number}".encode("ascii"), output, 15):
                raise RuntimeError(f"Feld {number} wurde nicht gewaehlt.")
        proc.stdin.write(b"q")
        proc.stdin.flush()
        if not read_until(proc, b"FIELD_HALT", output, 15):
            raise RuntimeError("Kein FIELD_HALT.")
        proc.wait(timeout=15)
    except (RuntimeError, subprocess.TimeoutExpired) as error:
        print(f"FAIL: {error}", file=sys.stderr)
        return 1
    finally:
        if proc.poll() is None:
            proc.kill()
            proc.wait()
        log = iso.parent / "field-test.log"
        log.write_bytes(output)

    print("PASS: NASM-Feldgenerator bootet und alle 6 Felder reagieren.")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
