#!/usr/bin/env bash
# Baut eine schlanke llm.asm-ISO: nur die GRUB-Module, die der Start braucht.
# Das Modell bleibt unverändert. Keine Dateien werden gelöscht.
set -euo pipefail

PROJEKT="$1"
AUSGABE="$2"
W="$(mktemp -d)"
trap 'rm -rf "$W"' EXIT

mkdir -p "$W/boot/grub"
cp "$PROJEKT/build/asm-llm-os.elf" "$W/boot/asm-llm-os.elf"
cp "$PROJEKT/models/qwen3-0.6b-q8_0.asmbin" "$W/boot/model.asmbin"

cat > "$W/boot/grub/grub.cfg" <<'EOF'
serial --unit=0 --speed=115200 --word=8 --parity=no --stop=1
terminal_input console serial
terminal_output console serial
set timeout=0
set default=0
set gfxpayload=text

menuentry "asm-llm OS v2.0 (Bare-Metal Qwen3 in Pure x86-64 Assembly)" {
    multiboot /boot/asm-llm-os.elf
    module /boot/model.asmbin
    boot
}
EOF

grub-mkrescue \
  --install-modules="multiboot normal configfile serial terminal iso9660 part_msdos part_gpt search search_fs_file" \
  -o "$AUSGABE" "$W"

ls -l "$AUSGABE"
