#!/usr/bin/env bash
# Baut und prueft den ISO9660-/FAT32-Leser mit eigenen Testimages.
set -euo pipefail

ROOT="$(cd "$(dirname "$0")" && pwd)"
BUILD="$ROOT/build/fs-test"
mkdir -p "$BUILD/iso-root/NEST"

nasm -f elf32 "$ROOT/fs.asm" -o "$BUILD/fs.o"
nasm -f elf32 "$ROOT/fs-test.asm" -o "$BUILD/fs-test.o"
ld -m elf_i386 "$BUILD/fs.o" "$BUILD/fs-test.o" -o "$BUILD/fs-test"

printf 'NASM_FS_OK\n' > "$BUILD/iso-root/HELLO.TXT"
LC_ALL=C awk 'BEGIN { for (i = 0; i < 5000; i++) printf "%c", (i * 37 + 11) % 256 }' \
    > "$BUILD/iso-root/NEST/CHAIN.BIN"
xorriso -as mkisofs -quiet -V "NASMFS" -o "$BUILD/iso.img" "$BUILD/iso-root"

truncate -s 64M "$BUILD/fat.img"
mkfs.fat -F32 -n "NASMFS" "$BUILD/fat.img" >/dev/null
printf 'NASM_FS_OK\n' > "$BUILD/HELLO.TXT"
LC_ALL=C awk 'BEGIN { for (i = 0; i < 5000; i++) printf "%c", (i * 37 + 11) % 256 }' \
    > "$BUILD/CHAIN.BIN"
if ! mdir -i "$BUILD/fat.img" ::/NEST >/dev/null 2>&1; then
    mmd -i "$BUILD/fat.img" ::/NEST
fi
mcopy -i "$BUILD/fat.img" "$BUILD/HELLO.TXT" ::/HELLO.TXT
mcopy -i "$BUILD/fat.img" "$BUILD/CHAIN.BIN" ::/NEST/CHAIN.BIN

# Die erste Datei bekommt Cluster 3. Ihre FAT-Kette endet zu frueh.
truncate -s 64M "$BUILD/fat-chain.img"
mkfs.fat -F32 -n "NASMFS" "$BUILD/fat-chain.img" >/dev/null
mcopy -i "$BUILD/fat-chain.img" "$BUILD/CHAIN.BIN" ::/CHAIN.BIN
reserved="$(od -An -tu2 -j 14 -N 2 "$BUILD/fat-chain.img")"
printf '\377\377\377\017' | dd of="$BUILD/fat-chain.img" bs=1 \
    seek=$((reserved * 512 + 3 * 4)) conv=notrunc status=none

# Defekte Metadaten: Mount muss sauber scheitern.
dd if="$BUILD/iso.img" of="$BUILD/iso-bad.img" bs=65536 count=1 status=none
printf '\0' | dd of="$BUILD/iso-bad.img" bs=1 seek=32769 conv=notrunc status=none
dd if="$BUILD/fat.img" of="$BUILD/fat-bad.img" bs=512 count=1 status=none
printf '\0\0' | dd of="$BUILD/fat-bad.img" bs=1 seek=510 conv=notrunc status=none

# Abgeschnittene Images: kein SIGSEGV und kein SIGBUS.
dd if="$BUILD/iso.img" of="$BUILD/iso-short.img" bs=512 count=1 status=none
dd if="$BUILD/fat.img" of="$BUILD/fat-short.img" bs=512 count=1 status=none

echo 'Pruefe ISO9660: Inhalt, Clusterketten, Grenzen und Namen'
qemu-i386 -B 0x10000000 "$BUILD/fs-test" "$BUILD/iso.img" iso positive
echo 'Pruefe FAT32: Inhalt, Clusterketten, Grenzen und Namen'
qemu-i386 -B 0x10000000 "$BUILD/fs-test" "$BUILD/fat.img" fat positive
echo 'Pruefe fehlende Dateien'
qemu-i386 -B 0x10000000 "$BUILD/fs-test" "$BUILD/iso.img" iso missing
qemu-i386 -B 0x10000000 "$BUILD/fs-test" "$BUILD/fat.img" fat missing
echo 'Pruefe defekte Images'
qemu-i386 -B 0x10000000 "$BUILD/fs-test" "$BUILD/iso-bad.img" iso bad-mount
qemu-i386 -B 0x10000000 "$BUILD/fs-test" "$BUILD/fat-bad.img" fat bad-mount
echo 'Pruefe abgeschnittene Images'
qemu-i386 -B 0x10000000 "$BUILD/fs-test" "$BUILD/iso-short.img" iso truncated
qemu-i386 -B 0x10000000 "$BUILD/fs-test" "$BUILD/fat-short.img" fat truncated
echo 'Pruefe vorzeitig beendete FAT-Clusterkette'
qemu-i386 -B 0x10000000 "$BUILD/fs-test" "$BUILD/fat-chain.img" fat chain-bad

echo 'PASS: ISO9660 und FAT32 vollstaendig'
