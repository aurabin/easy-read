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

## Nicht getan

- Der Patch ist **nicht** in `bauen.sh` eingebunden. Der Installer wendet ihn nicht an.
- Er wurde **nicht gebaut** und **nicht getestet**. Es gibt keinen Lauf mit wenig RAM.
- Im Projekt wurde llm.asm nicht verändert.

## Entscheidung offen

Der Besitzer entscheidet:
1. Patch nicht verwenden. Dann bleibt diese Datei als Notiz.
2. Patch einbinden. Dann braucht `bauen.sh` einen Schritt mit `git apply`,
   und der Patch muss vorher gebaut und getestet werden.
   Vorher ist die Strict-Prüfung zu klären, weil sie fehlschlägt.
