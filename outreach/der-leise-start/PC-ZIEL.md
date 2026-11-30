# Das erste feste Ziel

Dies ist die erste fertige PC-Version.

## Sie soll können

- Von BIOS starten.
- Von UEFI starten.
- Einen Feldgenerator anzeigen.
- Sechs Felder per Tastatur wechseln.
- PCI-Geräte erkennen.
- IDE-Laufwerke lesen.
- ISO9660-Dateien lesen.
- FAT32-Dateien lesen.
- llm.asm mit dem Modell starten.

## So wird sie geprüft

- Der BIOS-Test startet von einer virtuellen Festplatte.
- Der UEFI-Test startet von einer virtuellen Festplatte.
- Der Feldgenerator zeigt `FIELD_READY`.
- Alle sechs Felder reagieren.
- Der Test für Dateisysteme liest eine eigene Datei.
- Der ATA-Test liest einen eigenen Sektor.
- llm.asm zeigt `asm-llm>`.
- `/halt` fährt das System herunter.

## Sie schützt den PC

- Der Installer sperrt die Festplatte mit Windows.
- Er verlangt die Nummer der Zielfestplatte.
- Er verlangt den Satz `ALLE DATEN LOESCHEN`.
- Er schreibt nur auf die bestätigte Festplatte.
- Secure Boot muss aus sein.

## Sie enthält noch nicht

- Keine Bilder, kein Ton und kein Video.
- Keine C64- oder Amiga-Version.
- Keine NTFS-, exFAT- oder ext4-Treiber.
- Keine AHCI-, NVMe- oder USB-Treiber.
- Keine geheimen Generatoren im öffentlichen Image.

## Status

Noch nicht auf echter Hardware getestet.
Noch nicht mit echten Nutzern getestet.
Ein Lauf von `pruefen.py` ist im Projekt nicht dokumentiert.
BIOS und UEFI in der virtuellen Maschine: nicht belegt.
Der ATA-Lesetest in QEMU ist bestanden (`ATA_TEST_PASS devices=1`). Das ist ein eigener Test mit eigenem Testimage.

## Nächster Schritt

Erst alle PC-Tests grün machen.
Danach die Datei für die Festplatte bauen.
