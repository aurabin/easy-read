# Der leise Start

Dieser Installer bringt **llm.asm** auf eine leere Festplatte.
Danach startet der PC ohne Windows.
Es ist ein kleines Betriebssystem für Text und KI.

**Achtung:** Der Installer löscht die gewählte Festplatte.
Er schützt die Festplatte mit Windows.
Trotzdem musst du vorher prüfen, ob die Festplatte leer ist.

## Das brauchst du

- Windows 10 oder Windows 11.
- WSL2 mit Ubuntu 22.04.
- Einen 64-Bit-Prozessor mit AVX2, FMA und F16C.
- Mindestens 3 GB RAM. 4 GB sind besser.
- Mindestens 5 GB freier Speicherplatz.
- Internet für den ersten Bau.

Der Installer baut llm.asm aus dem Quellcode.
Er baut eine ISO für CD und USB.
Die ISO startet mit BIOS und mit UEFI.
Es gibt noch keine fertige Datei beim Hersteller.
Der erste Download lädt etwa 1,5 GB an Modelldaten.
Der Bau kann lange dauern.

## So installierst du

1. Öffne `Start.cmd` mit einem Doppelklick.
2. Wähle `1. Startmedium bauen`.
3. Warte, bis `Fertig` erscheint.
4. Wähle `2. BIOS und UEFI pruefen`.
5. Wähle `3. Festplatten pruefen (Trockenlauf)`.
6. Prüfe Nummer, Name und Größe der Festplatte.
7. Tippe die Nummer noch einmal ein.
8. Tippe `ALLE DATEN LOESCHEN`.
9. Fahre den PC nach der Meldung `FERTIG` herunter.
10. Wähle im BIOS die neue Festplatte als Startgerät.

Menüpunkt 3 ist nur ein Trockenlauf. Er zeigt die Festplatten und schreibt nichts.
Die echte Installation startest du nur so:
`DerLeiseStart.ps1 -Installieren -Echt`.
Sie löscht die gewählte Festplatte. Nimm sie erst, wenn du die Nummer sicher kennst.

Die Dateien liegen danach in diesem Ordner:

`C:\Users\DEIN_NAME\DerLeiseStart\asm-llm-usb.iso`

## Secure Boot

Das Startmedium ist nicht signiert.
Secure Boot muss daher aus sein.
Sonst lehnt der PC den Start ab.

Der Installer erkennt Secure Boot.
Er fordert dich dann zu einer Antwort auf.

## Was nach dem Start kommt

Du solltest diese Zeile sehen:

`asm-llm>`

Tippe eine Frage und drücke Enter.
Mit `/halt` fährst du das System herunter.

Das Modell läuft im RAM.
Windows ist nicht nötig.

## Was noch nicht geht

Diese Version enthält nur das aktuelle llm.asm.
Sie enthält keinen Browser.
Sie zeigt keine Bilder.
Sie spielt kein Ton und kein Video.

Der Installer wurde noch nicht mit echten Nutzern getestet.
Ein Start in einer virtuellen Maschine ist vorgesehen (Menüpunkt 2).
Ein Prüfprotokoll dafür liegt im Projekt nicht vor. Das ist nicht belegt.
Der ATA-Lesetest in QEMU hat einen eigenen Testlauf bestanden.
Er prüft nur den Zugriff auf die Festplatte. Er prüft nicht die ganze ISO.
Ein Start auf deiner echten Hardware ist noch nicht bestätigt.

## Prüfungen

Der Menüpunkt 2 schreibt die ISO auf zwei virtuelle Festplatten.
Eine Festplatte startet mit BIOS.
Die andere startet mit UEFI.
Der Installer prüft beide Starts.
Deine echte Festplatte bleibt dabei unberührt.

Die Logs liegen im Ordner `DerLeiseStart`.
Sie haben den Namen `pruefung-...`.

## Quellen und Lizenzen

- llm.asm: <https://github.com/alesha-pro/llm.asm>
- Quellversion: `677cd6c893ae884842c21d3776f44d4b0663148d`
- llm.asm nutzt die MIT-Lizenz.
- Modell: Qwen/Qwen3-0.6B.
- Modellversion: `c1899de289a04d12100db370d81485cdf75e47ca`
- Das Modell nutzt die Apache-2.0-Lizenz.

Der Installer kopiert beide Lizenzen in den Ausgabeordner.

## Was tun als Nächstes?

Starte `Start.cmd`.
Wähle zuerst `1. Startmedium bauen`.
