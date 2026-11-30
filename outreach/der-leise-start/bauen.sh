#!/usr/bin/env bash
# Der leise Start: llm.asm als bootfähiges System bauen.
# Dieses Skript verändert keine echte Festplatte.
set -euo pipefail

REVISION="677cd6c893ae884842c21d3776f44d4b0663148d"
MODELL_REVISION="c1899de289a04d12100db370d81485cdf75e47ca"
QUELLE="https://github.com/alesha-pro/llm.asm.git"
MODELL_BASIS="https://huggingface.co/Qwen/Qwen3-0.6B/resolve/${MODELL_REVISION}"

if [[ $# -ne 1 ]]; then
  echo "Benutzung: bauen.sh <Windows-Ausgabeordner>" >&2
  exit 2
fi

AUSGABE="$1"
BASIS="$HOME/DerLeiseStart"
PROJEKT="$BASIS/llm.asm-$REVISION"
MODELL_ORDNER="$PROJEKT/models/qwen3-0.6b-bf16"
MODELL_DATEI="$PROJEKT/models/qwen3-0.6b-q8_0.asmbin"
ISO="$PROJEKT/build/asm-llm-usb.iso"
ZIEL_ISO="$AUSGABE/asm-llm-usb.iso"

mkdir -p "$AUSGABE" "$BASIS"

pruefe_hash() {
  local datei="$1"
  local erwartet="$2"
  local ist
  ist="$(sha256sum "$datei" | awk '{print $1}')"
  [[ "$ist" == "$erwartet" ]]
}

lade_datei() {
  local url="$1"
  local ziel="$2"
  local groesse="$3"
  local hash="$4"
  local teil="$ziel.part"

  if [[ -f "$ziel" ]]; then
    if pruefe_hash "$ziel" "$hash"; then
      echo "Bereits vorhanden: $ziel"
      return 0
    fi
    echo "Fehler: Die vorhandene Datei hat den falschen Hash: $ziel" >&2
    exit 1
  fi

  if [[ -f "$teil" ]] && pruefe_hash "$teil" "$hash"; then
    mv "$teil" "$ziel"
    return 0
  fi

  echo "Lade herunter: $ziel"
  curl -fL --retry 3 --continue-at - --output "$teil" "$url"

  local ist_groesse
  ist_groesse="$(stat -c %s "$teil")"
  if [[ "$ist_groesse" -ne "$groesse" ]]; then
    echo "Fehler: Falsche Dateigroesse bei $ziel" >&2
    exit 1
  fi
  if ! pruefe_hash "$teil" "$hash"; then
    echo "Fehler: Falscher Hash bei $ziel" >&2
    exit 1
  fi
  mv "$teil" "$ziel"
}

if [[ ! -d "$PROJEKT/.git" ]]; then
  if [[ -e "$PROJEKT" ]]; then
    echo "Fehler: Der Ordner ist kein Git-Projekt: $PROJEKT" >&2
    exit 1
  fi
  git clone --no-checkout "$QUELLE" "$PROJEKT"
  git -C "$PROJEKT" fetch --depth 1 origin "$REVISION"
  git -C "$PROJEKT" checkout --detach FETCH_HEAD
fi

IST_REVISION="$(git -C "$PROJEKT" rev-parse HEAD)"
if [[ "$IST_REVISION" != "$REVISION" ]]; then
  echo "Fehler: Falsche Quellversion: $IST_REVISION" >&2
  exit 1
fi
if [[ -n "$(git -C "$PROJEKT" status --porcelain)" ]]; then
  echo "Fehler: Im Quellordner gibt es eigene Änderungen." >&2
  echo "Der Installer überschreibt sie nicht: $PROJEKT" >&2
  exit 1
fi

mkdir -p "$MODELL_ORDNER"
lade_datei "$MODELL_BASIS/config.json" "$MODELL_ORDNER/config.json" \
  726 "660db3b73d788119c04535e48cf9be5f55bc3100841a718637ae695b442f27dd"
lade_datei "$MODELL_BASIS/tokenizer.json" "$MODELL_ORDNER/tokenizer.json" \
  11422654 "aeb13307a71acd8fe81861d94ad54ab689df773318809eed3cbe794b4492dae4"
lade_datei "$MODELL_BASIS/model.safetensors?download=true" "$MODELL_ORDNER/model.safetensors" \
  1503300328 "f47f71177f32bcd101b7573ec9171e6a57f4f4d31148d38e382306f42996874b"
lade_datei "$MODELL_BASIS/LICENSE" "$MODELL_ORDNER/LICENSE" \
  11343 "832dd9e00a68dd83b3c3fb9f5588dad7dcf337a0db50f7d9483f310cd292e92e"

echo "Baue das Betriebssystem."
make -C "$PROJEKT" os FAST_Q8=1

echo "Wandle die Modelldaten um."
python3 "$PROJEKT/scripts/export_weights.py" \
  --model-dir "$MODELL_ORDNER" \
  --out "$MODELL_DATEI" \
  --scale-dtype fp16

echo "Baue die BIOS- und UEFI-USB-ISO."
for befehl in grub-mkimage python3 xorriso; do
  if ! command -v "$befehl" >/dev/null 2>&1; then
    echo "Fehler: Befehl fehlt: $befehl" >&2
    exit 1
  fi
done
if [[ ! -f /usr/lib/grub/i386-pc/boot.img ]]; then
  echo "Fehler: GRUB-BIOS fehlt. Installiere grub-pc-bin." >&2
  exit 1
fi

mkdir -p "$(dirname "$ISO")"
BAU_ARBEIT="$(mktemp -d "$(dirname "$ISO")/asm-llm-usb.XXXXXX")"
ISO_NEU="$BAU_ARBEIT/asm-llm-usb.iso"
ISO_BAUM="$BAU_ARBEIT/iso"
mkdir -p "$ISO_BAUM/boot/grub" "$BAU_ARBEIT/efi/EFI/BOOT"
cp "$PROJEKT/build/asm-llm-os.elf" "$ISO_BAUM/boot/asm-llm-os.elf"
cp --reflink=auto "$MODELL_DATEI" "$ISO_BAUM/boot/model.asmbin" 2>/dev/null \
  || cp "$MODELL_DATEI" "$ISO_BAUM/boot/model.asmbin"

cat > "$BAU_ARBEIT/grub.cfg" <<'GRUBEOF'
serial --unit=0 --speed=115200 --word=8 --parity=no --stop=1
terminal_input console serial
terminal_output console serial
set timeout=0
set default=0

search --no-floppy --file --set=root /boot/asm-llm-os.elf

menuentry "asm-llm OS (Qwen3 on a bare-metal PC)" {
  multiboot /boot/asm-llm-os.elf
  module /boot/model.asmbin
  boot
}
GRUBEOF
cp "$BAU_ARBEIT/grub.cfg" "$ISO_BAUM/boot/grub/grub.cfg"
cat > "$BAU_ARBEIT/frueh.cfg" <<'GRUBFRUEH'
serial --unit=0 --speed=115200 --word=8 --parity=no --stop=1
terminal_input console serial
terminal_output console serial
search --no-floppy --file --set=root /boot/grub/grub.cfg
set prefix=($root)/boot/grub
configfile ($root)/boot/grub/grub.cfg
GRUBFRUEH

echo "Baue den eigenstaendigen GRUB-BIOS-Kern."
grub-mkimage \
  -O i386-pc-eltorito \
  -c "$BAU_ARBEIT/frueh.cfg" \
  -p '(hd0)/boot/grub' \
  -o "$BAU_ARBEIT/bios-core.img" \
  biosdisk part_msdos part_gpt iso9660 search search_fs_file configfile normal echo multiboot serial terminal

echo "Baue den GRUB-BIOS-Kern fuer die rohe Festplatte."
grub-mkimage \
  -O i386-pc \
  -c "$BAU_ARBEIT/frueh.cfg" \
  -p '(hd0)/boot/grub' \
  -o "$BAU_ARBEIT/bios-core-hdd.img" \
  biosdisk part_msdos part_gpt iso9660 search search_fs_file configfile normal echo multiboot serial terminal

echo "Baue den eigenstaendigen GRUB-UEFI-Kern."
grub-mkimage \
  -O x86_64-efi \
  -c "$BAU_ARBEIT/frueh.cfg" \
  -p '(hd0)/boot/grub' \
  -o "$BAU_ARBEIT/efi/EFI/BOOT/BOOTX64.EFI" \
  part_gpt part_msdos iso9660 fat multiboot normal echo serial terminal search search_fs_file configfile

EFI_IMG="$BAU_ARBEIT/efiboot.img"
python3 - "$BAU_ARBEIT/efi/EFI/BOOT/BOOTX64.EFI" "$EFI_IMG" <<'PYEOF'
import math
import struct
import sys

quelle, ziel = sys.argv[1], sys.argv[2]
daten = open(quelle, "rb").read()
bps = 512
spc = 4
cluster_bytes = bps * spc
reserved = 4
fats = 2
root_entries = 512
root_sectors = (root_entries * 32) // bps
datei_cluster = max(1, math.ceil(len(daten) / cluster_bytes))
total_clusters = max(4120, datei_cluster + 32)
fat_sectors = math.ceil((total_clusters + 2) * 2 / bps)
data_start = reserved + fats * fat_sectors + root_sectors
total_sectors = data_start + total_clusters * spc
image = bytearray(total_sectors * bps)

bpb = struct.pack(
    "<3s8sHBHBHHBHHHIIBBBI11s8s",
    b"\xEB\x3C\x90", b"ASMLLMEFI",
    bps, spc, reserved, fats, root_entries,
    total_sectors if total_sectors < 65536 else 0,
    0xF8, fat_sectors, 32, 64, 0,
    0 if total_sectors < 65536 else total_sectors,
    0x80, 0, 0x29, 0x45464900, b"ASMLLM_EFI ", b"FAT16   ",
)
image[0:len(bpb)] = bpb
image[510:512] = b"\x55\xAA"

fat = bytearray(fat_sectors * bps)
struct.pack_into("<HH", fat, 0, 0xFFF8, 0xFFFF)
struct.pack_into("<HH", fat, 2 * 2, 0xFFFF, 0xFFFF)
for i in range(datei_cluster):
    cluster = 4 + i
    next_cluster = cluster + 1 if i + 1 < datei_cluster else 0xFFFF
    struct.pack_into("<H", fat, cluster * 2, next_cluster)
for nummer in range(fats):
    start = (reserved + nummer * fat_sectors) * bps
    image[start:start + len(fat)] = fat

def eintrag(name, attr, cluster, groesse):
    return struct.pack(
        "<11sBBBHHHHHHHL",
        name, attr, 0, 0, 0, 0, 0, 0, 0, 0, cluster, groesse,
    )

def cluster_offset(cluster):
    return (data_start + (cluster - 2) * spc) * bps

root = (reserved + fats * fat_sectors) * bps
image[root:root + 32] = eintrag(b"EFI        ", 0x10, 2, 0)
c2 = cluster_offset(2)
image[c2:c2 + 32] = eintrag(b".          ", 0x10, 2, 0)
image[c2 + 32:c2 + 64] = eintrag(b"..         ", 0x10, 0, 0)
image[c2 + 64:c2 + 96] = eintrag(b"BOOT       ", 0x10, 3, 0)
c3 = cluster_offset(3)
image[c3:c3 + 32] = eintrag(b".          ", 0x10, 3, 0)
image[c3 + 32:c3 + 64] = eintrag(b"..         ", 0x10, 2, 0)
image[c3 + 64:c3 + 96] = eintrag(b"BOOTX64 EFI", 0x20, 4, len(daten))
c4 = cluster_offset(4)
image[c4:c4 + len(daten)] = daten
with open(ziel, "wb") as datei:
    datei.write(image)
PYEOF

cp "$BAU_ARBEIT/bios-core.img" "$ISO_BAUM/boot/bios-core.img"
cp "$BAU_ARBEIT/bios-core-hdd.img" "$ISO_BAUM/boot/bios-core-hdd.img"
cp "$EFI_IMG" "$ISO_BAUM/boot/efiboot.img"

echo "Baue die USB-ISO mit BIOS, UEFI und Hybrid-MBR."
xorriso -as mkisofs \
  -R -J -V ASM_LLM_USB \
  -b boot/bios-core.img \
  -c boot/boot.catalog \
  -no-emul-boot -boot-load-size 4 -boot-info-table \
  -eltorito-alt-boot \
  -e boot/efiboot.img -no-emul-boot \
  --protective-msdos-label \
  -efi-boot-part --efi-boot-image \
  -o "$ISO_NEU" \
  "$ISO_BAUM"

# Der normale GRUB-MBR laedt den eigenen BIOS-Kern fuer die rohe Festplatte.
# Die Partitionstabelle und der El-Torito-Kern fuer CDs bleiben unangetastet.
python3 - "$ISO_NEU" "$BAU_ARBEIT/bios-core-hdd.img" /usr/lib/grub/i386-pc/boot.img <<'PYEOF'
import mmap
import os
import struct
import sys

pfad, kernpfad, mbr = sys.argv[1], sys.argv[2], sys.argv[3]
kern = open(kernpfad, "rb").read()
boot = open(mbr, "rb").read(440)
kern_sektoren = (len(kern) + 511) // 512
with open(pfad, "r+b") as datei:
    with mmap.mmap(datei.fileno(), 0, access=mmap.ACCESS_WRITE) as image:
        position = image.find(kern[:64])
        while position >= 0 and (position % 2048 != 0 or position + len(kern) > len(image)):
            position = image.find(kern[:64], position + 1)
        if position < 0:
            raise SystemExit("Fehler: Der BIOS-Kern wurde in der ISO nicht gefunden.")
        sektor = position // 512
        struct.pack_into("<IIHH", image, position + 0x5F4, sektor + 1, 0, kern_sektoren - 1, 0x0820)
        image[0:440] = boot
        struct.pack_into("<H", image, 0x5A, 0x8000)
        struct.pack_into("<II", image, 0x5C, sektor, 0)
        image.flush()
    datei.flush()
    os.fsync(datei.fileno())
    datei.seek(0x5A)
    sprung = struct.unpack("<H", datei.read(2))[0]
    datei.seek(0x5C)
    adresse = struct.unpack("<II", datei.read(8))
    if sprung != 0x8000 or adresse != (sektor, 0):
        raise SystemExit("Fehler: Der BIOS-MBR konnte nicht gepatcht werden.")
PYEOF

ISO_HASH="$(sha256sum "$ISO_NEU" | awk '{print $1}')"
ISO_BYTES="$(stat -c %s "$ISO_NEU")"
if [[ -f "$ZIEL_ISO" ]]; then
  if ! pruefe_hash "$ZIEL_ISO" "$ISO_HASH"; then
    echo "Fehler: Eine andere ISO-Datei liegt bereits im Ausgabeordner." >&2
    echo "Sie wird nicht überschrieben: $ZIEL_ISO" >&2
    exit 1
  fi
else
  cp "$ISO_NEU" "$ZIEL_ISO"
fi

xorriso -indev "$ZIEL_ISO" -report_el_torito plain -report_system_area plain \
  > "$AUSGABE/startmedium-info.txt" 2>&1
(
  cd "$AUSGABE"
  sha256sum asm-llm-usb.iso > asm-llm-usb.iso.sha256
)

cp "$PROJEKT/LICENSE" "$AUSGABE/llm.asm-LICENSE.txt"
cp "$MODELL_ORDNER/LICENSE" "$AUSGABE/Qwen-LICENSE.txt"

cat > "$AUSGABE/bau-bericht.txt" <<BERICHT
Der leise Start
Quellcode: $REVISION
Modell: Qwen/Qwen3-0.6B @ $MODELL_REVISION
ISO: BIOS und UEFI, eigener GRUB-BIOS-Kern, Hybrid-MBR und EFI-Partition
ISO-Groesse: $ISO_BYTES Bytes
ISO-SHA256: $ISO_HASH
BERICHT

echo "Fertig: $ZIEL_ISO"
echo "Prüfe die USB-ISO jetzt mit Menüpunkt 2."
