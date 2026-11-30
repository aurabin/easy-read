# Lizenzen

## llm.asm

Quelle: <https://github.com/alesha-pro/llm.asm>

Lizenz: MIT

Geprüft am 30. November 2026: Die GitHub-Seite zeigt „MIT license“.
Die Datei LICENSE im Quellstand `677cd6c` beginnt mit „MIT License“
und nennt „Copyright (c) 2026 Alexey Fateev (alesha-pro)“.
Dieser Hinweis muss bei jeder Weitergabe bleiben.

Der Installer verwendet diese Quellversion:

`677cd6c893ae884842c21d3776f44d4b0663148d`

Er kopiert die Lizenz nach dem Bau in den Ausgabeordner.

## Qwen3-0.6B

Quelle: <https://huggingface.co/Qwen/Qwen3-0.6B>

Lizenz: Apache-2.0

Geprüft am 30. November 2026: Die Modellseite auf Hugging Face zeigt „License: apache-2.0“.
Die Lizenzdatei aus dem Installer (Hash geprüft) wurde nicht separat geöffnet.

Der Installer verwendet diese Modellversion:

`c1899de289a04d12100db370d81485cdf75e47ca`

Er kopiert die Lizenz nach dem Bau in den Ausgabeordner.

## Der leise Start

Die Skripte stehen unter der MIT-Lizenz.
Der Quellcode von llm.asm und das Modell behalten ihre eigenen Lizenzen.

## Unsicherheiten (offen)

- **GRUB:** Die ISO enthält GRUB-Bausteine. GRUB steht unter der GPL.
  Im Projekt steht dazu keine Lizenzangabe. Vor einer Weitergabe der ISO klären: offen.
- **Modelldatei:** Die `.asmbin`-Datei ist eine umgewandelte Fassung des Modells.
  Ob die Apache-2.0-Lizenz für diese Datei unverändert gilt, ist nicht geprüft.
- **ram-fallback.patch:** Der Patch ändert llm.asm (MIT). Er hat keinen eigenen Lizenzhinweis.
  Sein Status steht in `PATCH-STATUS.md`.
- **GRUB:** Die ISO enthält GRUB 2.06-Bausteine. GNU GRUB steht unter der GNU GPL v3 oder später.
  Die Projektseite https://www.gnu.org/software/grub/ bestätigt das.
  Vor der Weitergabe der ISO: GPL-Texte und Quelltextangabe klären.
- **NASM:** Bauwerkzeug, nicht im Produkt. Netwide Assembler ist 2-Klausel-BSD (GitHub-Seite, https://github.com/netwide-assembler/nasm).
- **xorriso:** Bauwerkzeug, nicht im Produkt. GNU xorriso ist GPL v3 oder später (Projektseite, https://www.gnu.org/software/xorriso/).
- **OVMF:** UEFI-Firmware für den Test. TianoCore EDK II ist BSD-2-Clause Plus Patent (GitHub-Seite, https://github.com/tianocore/edk2).
  OVMF hat eigene Lizenzhinweise. Offen: exakter Inhalt der `OVMF.fd`.
- **QEMU:** Bauwerkzeug, nicht im Produkt. Lizenz nicht in diesem Projekt gesammelt. Offen.
- **binutils, make:** Bauwerkzeuge. Lizenz nicht in diesem Projekt gesammelt. Offen.

Das ist keine Rechtsberatung.
