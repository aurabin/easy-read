#!/usr/bin/env bash
# Baut den Feldgenerator als BIOS- und UEFI-ISO. Nur NASM und GNU binutils.
set -euo pipefail

ROOT="$(cd "$(dirname "$0")" && pwd)"
BUILD="$ROOT/build"
WORK="$(mktemp -d)"
trap 'rm -rf "$WORK"' EXIT

mkdir -p "$BUILD" "$WORK/boot/grub"

nasm -f elf32 -g -F dwarf "$ROOT/field.asm" -o "$BUILD/field.o"
nasm -f elf32 -g -F dwarf "$ROOT/pnp.asm" -o "$BUILD/pnp.o"
ld -m elf_i386 -T "$ROOT/linker.ld" -s -o "$BUILD/field.elf" "$BUILD/field.o" "$BUILD/pnp.o"
cp "$BUILD/field.elf" "$WORK/boot/field.elf"
cp "$ROOT/grub.cfg" "$WORK/boot/grub/grub.cfg"

grub-mkrescue \
  --modules="part_gpt part_msdos iso9660 search search_fs_file configfile normal multiboot serial terminal" \
  -o "$BUILD/field.iso" \
  "$WORK"

xorriso -indev "$BUILD/field.iso" -report_el_torito plain > "$BUILD/boot-info.txt" 2>&1
sha256sum "$BUILD/field.iso" > "$BUILD/field.iso.sha256"
echo "Fertig: $BUILD/field.iso"
