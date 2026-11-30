# Gitar: KI-Code-Review

Gitar ist ein KI-Werkzeug. Es prüft Pull Requests. Es sucht Fehler und Lücken.
Es kann auch Verbesserungen vorschlagen. Die Firma heißt Gitar, Inc. Webseite: https://gitar.ai

**Noch nicht mit echten Nutzern getestet.**

## Was schon da ist

- Die Datei `.gitar/review/projekt-regeln.md` sagt Gitar die Regeln.
- Gitar liest zum Beispiel: Nichts löschen. Den Ordner `docs/` nicht von Hand ändern.
- Diese Seite erklärt die Einrichtung.

## Was du selbst tun musst

1. Geh auf https://app.gitar.ai. Melde dich an.
2. Installiere die GitHub-App für das Projekt `aurabin/easy-read`.
   Nur du kannst das in deinem GitHub-Konto tun.
3. Lies die Preise auf https://gitar.ai/pricing.
   Nach der Testzeit kostet Core 20 $ im Monat pro Person.
   Für freie Projekte gibt es einen kostenlosen Plan.
   Dafür gibt es ein Formular.
4. Prüfe die Regeln in `.gitar/review/`. Erst danach schalte den Review ein.

## Wichtig

- Gitar kann Änderungen in deinen Branch schreiben. Das ist standardmäßig aus.
- Gitar speichert Code verschlüsselt. Geheime Schlüssel bleiben dort, bis man sie löscht.
  Schreib deshalb nie Passwörter in den Code.
- Mit dem Label `gitar-skip` schaltest du Gitar für einen Pull Request aus.
- Gitar ersetzt keine Tests. Auch Menschen sollen prüfen.
  Der Befehl `node tools/self-engineer.mjs` bleibt wichtig.

## Quellen

- Gitar-Hilfe: https://docs.gitar.ai
- Gitar-FAQ: https://docs.gitar.ai/resources/faq
