#!/usr/bin/env bash
# Baut den ATA-PIO-Boottest und startet ihn unter QEMU 11.1.
# Unter WSL Ubuntu-22.04 starten. Es wird nur eine eigene Testdatei benutzt.
# Es werden keine Dateien geloescht.
set -euo pipefail

ROOT="$(cd "$(dirname "$0")" && pwd)"
BUILD="$ROOT/build/ata-test"
# QEMU_SYSTEM_X86_64 setzt den Pfad zu QEMU 11.1, z. B. ein Windows-QEMU unter /mnt/c/...
QEMU="${QEMU_SYSTEM_X86_64:-qemu-system-x86_64}"
DISK="$BUILD/ata-test.img"
ISO="$BUILD/ata-test.iso"

for tool in nasm ld objcopy grub-mkrescue qemu-img python3 timeout wslpath sha256sum; do
    command -v "$tool" >/dev/null || {
        echo "FEHLER: $tool fehlt" >&2
        exit 1
    }
done

QEMU_VERSION="$($QEMU --version | sed -n '1p')"
case "$QEMU_VERSION" in
    "QEMU emulator version 11.1."*) ;;
    *)
        echo "FEHLER: QEMU 11.1 erwartet, gefunden: $QEMU_VERSION" >&2
        exit 1
        ;;
esac

mkdir -p "$BUILD/iso-root/boot/grub"

nasm -f elf32 -g -F dwarf "$ROOT/ata.asm" -o "$BUILD/ata.o"
nasm -f elf32 -g -F dwarf "$ROOT/ata-test.asm" -o "$BUILD/ata-test.o"
nasm -f elf32 -g -F dwarf "$ROOT/pnp.asm" -o "$BUILD/pnp-raw.o"
# pnp.asm bleibt unveraendert. Nur die vorhandenen lokalen PCI-Funktionen
# werden fuer den ATA-Ruefall als externe Symbole sichtbar gemacht.
objcopy \
    --globalize-symbol=pci_config_read32 \
    --globalize-symbol=pci_config_write32 \
    "$BUILD/pnp-raw.o" "$BUILD/pnp.o"
ld -m elf_i386 -T "$ROOT/linker.ld" -o "$BUILD/ata-test.elf" \
    "$BUILD/ata-test.o" "$BUILD/ata.o" "$BUILD/pnp.o"
cp "$BUILD/ata-test.elf" "$BUILD/iso-root/boot/ata-test.elf"

cat > "$BUILD/iso-root/boot/grub/grub.cfg" <<'GRUB'
set timeout=0
set default=0
serial --unit=0 --speed=115200
terminal_input serial
terminal_output serial
menuentry "ATA PIO read-only test" {
    multiboot /boot/ata-test.elf
    boot
}
GRUB

grub-mkrescue --modules="multiboot serial terminal" -o "$ISO" \
    "$BUILD/iso-root" > "$BUILD/grub.log" 2>&1

qemu-img create -f raw "$DISK" 8M > "$BUILD/disk-create.log"
python3 - "$DISK" <<'PY'
import sys

path = sys.argv[1]
with open(path, "r+b") as disk:
    disk.truncate(8 * 1024 * 1024)
    patterns = {
        0: bytes((index * 37 + 11) & 0xFF for index in range(512)),
        1: bytes((index ^ 0xA5) & 0xFF for index in range(512)),
        256: bytes((index * 13 + 0xC3) & 0xFF for index in range(512)),
    }
    for lba, data in patterns.items():
        disk.seek(lba * 512)
        disk.write(data)
PY

sha256sum "$DISK" > "$BUILD/disk-before.sha256"
DISK_WIN="$(wslpath -w "$DISK")"
ISO_WIN="$(wslpath -w "$ISO")"

LOG="$BUILD/qemu-pc.log"
set +e
timeout 30s "$QEMU" \
    -machine pc,accel=tcg \
    -cpu max \
    -m 64M \
    -smp 1 \
    -display none \
    -serial stdio \
    -monitor none \
    -no-reboot \
    -nic none \
    -boot d \
    -cdrom "$ISO_WIN" \
    -drive "file=$DISK_WIN,format=raw,if=none,id=atatestdisk" \
    -device "ide-hd,drive=atatestdisk,bus=ide.0,unit=0" \
    -device "isa-debug-exit,iobase=0xf4,iosize=0x04" \
    > "$LOG" 2>&1
STATUS=$?
set -e

cat "$LOG"
if ! grep -q 'ATA_TEST_PASS devices=1' "$LOG"; then
    echo "FEHLER: ATA-Testmarker fehlt" >&2
    exit 1
fi
# isa-debug-exit mit 0x10 liefert bei diesem Windows-QEMU Status 33.
if [ "$STATUS" -ne 33 ]; then
    echo "FEHLER: QEMU endete mit Status $STATUS statt 33" >&2
    exit 1
fi
echo "PASS: ATA PIO auf pc/PIIX"

sha256sum -c "$BUILD/disk-before.sha256"
echo "$QEMU_VERSION"
echo "PASS: IDE-Lesetest mit PIIX, Testimage unveraendert"
