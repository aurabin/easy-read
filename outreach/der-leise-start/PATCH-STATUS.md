# Status: ram-fallback.patch

Stand: 30. November 2026.

## Was der Patch tut

Er ändert `02-baremetal-os/kernel.asm` in llm.asm. Wenn der Modell-Start
zu wenig RAM hat, verkleinert er den KV-Cache schrittweise und versucht es
erneut. Er schreibt dabei eine Meldung auf den Bildschirm.

## Geprüft

- Quellstand: llm.asm `677cd6c893ae884842c21d3776f44d4b0663148d` (der Installer ist darauf festgelegt).
- `git apply --check` ohne Zusatzoptionen: **schlägt fehl** bei `02-baremetal-os/kernel.asm:168`.
- `git apply --check --ignore-whitespace`: **passt**.

## Separat getestet (30. November 2026)

- **Anwenden:** mit `git apply --ignore-whitespace` gelingt. Strict bleibt offen.
- **Bauen:** `make os FAST_Q8=1` in WSL Ubuntu 22.04, mit und ohne Patch.
  Ergebnis: exit 0. Ohne Patch 25404 Bytes. Mit Patch 25596 Bytes. Keine Fehlermeldung im Build-Log.
- **Gegenprüfung:** `g_ctx_try` und `msg_ctx_reduced` sind im gebauten `kernel.asm`-Stand vorhanden.
- **Modell-Kompilierung:** Der separate Modell-Lauf war in diesem Umfeld nicht eindeutig prüfbar.

## Nicht integriert

- **RAM-Test zur Laufzeit wurde nicht bestanden.** In diesem Umfeld startet llm.asm nicht bis zum Modell.
  Grund dafür ist noch nicht eindeutig, mit und ohne Patch ist das Verhalten gleich.
  **Kein Anspruch, dass der Patch im Ernstfall hilft.**

## Nicht getan

- Der Patch ist **nicht** in `bauen.sh` eingebunden. Der Installer wendet ihn nicht an.
- Er wurde separat gebaut, nicht integriert. Ein echter Lauf mit zu wenig RAM ist nicht bestanden.
- Im Projekt wurde llm.asm nicht verändert.

## Entscheidung offen

Der Besitzer entscheidet:
1. Patch nicht verwenden. Dann bleibt diese Datei als Notiz.
2. Patch einbinden. Dann braucht `bauen.sh` einen Schritt mit `git apply`,
   und der Patch muss vorher gebaut und getestet werden.
   Vorher ist die Strict-Prüfung zu klären, weil sie fehlschlägt.
