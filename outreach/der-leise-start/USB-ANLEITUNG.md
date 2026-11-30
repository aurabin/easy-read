# llm.asm vom USB-Stick starten

Die ISO ist für BIOS und UEFI gedacht.
Secure Boot muss aus sein.

**Achtung:** Das Beschreiben des USB-Sticks löscht seine alten Daten.
Kopiere wichtige Dateien vorher.

## Das brauchst du

- Einen leeren USB-Stick mit mindestens 1 GB.
- Einen PC mit AVX2, FMA und F16C.
- Mindestens 3 GB RAM. 4 GB sind besser.
- Die Datei `asm-llm-usb.iso`.

## Weg 1: Rufus

1. Lade Rufus von der offiziellen Seite.
2. Wähle deinen USB-Stick.
3. Wähle die ISO-Datei.
4. Lass die Einstellung `ISO-Abbild` aktiv.
5. Klicke auf `Start`.
6. Bestätige, dass der USB-Stick gelöscht wird.
7. Warte, bis Rufus fertig ist.

## Weg 2: Ventoy

1. Installiere Ventoy auf dem USB-Stick.
2. Kopiere die ISO-Datei auf den Ventoy-Stick.
3. Starte den PC neu.
4. Wähle im Ventoy-Menü die ISO.

Ventoy löscht den Stick beim ersten Einrichten.
Danach bleiben andere ISO-Dateien erhalten.

## PC starten

1. Stecke den USB-Stick ein.
2. Starte den PC neu.
3. Öffne das Boot-Menü.
4. Wähle den USB-Stick.
5. Schalte Secure Boot im BIOS aus.
6. Starte llm.asm.

Du solltest diese Zeile sehen:

`asm-llm>`

Mit `/halt` fährst du das System herunter.

## Dauer

Für die geprüfte USB-ISO rechne ich mit **1–2 Tagen**.
Der BIOS- und UEFI-Test muss vorher grün sein.

Der Feldgenerator und die Dateisysteme kommen später dazu.
Sie sind nicht Teil dieser ersten ISO.

## Status

Noch nicht auf echter Hardware getestet.
Noch nicht mit echten Nutzern getestet.
