# Zusammenarbeit mit ChatGPT über GitHub

Stand: 30. November 2026.
Dieses Dokument enthält keine Zugangsdaten.

## Wichtig zuerst

Diese Verbindung ist noch nicht getestet.
Das GitHub-Token fehlt noch.
Die Verbindung wurde noch nicht mit echten Nutzern geprüft.

## Ziel

- ChatGPT kann Dateien lesen.
- ChatGPT kann Vorschläge machen.
- Änderungen kommen nur über einen Pull Request.
- Ein Mensch prüft jede Änderung.
- Erst dann kommt sie in den Hauptstand.

## Die fünf Schritte

1. Token erstellen.
   Gehen Sie auf GitHub zu den Einstellungen für Tokens.
   Wählen Sie einen Token mit engem Zugriff.
   Wählen Sie nur das Repository aurabin/easy-read.
   Geben Sie nur Leserechte für Inhalte, Issues und Pull Requests.
   Setzen Sie ein Ablaufdatum von 30 bis 90 Tagen.

2. Token speichern.
   Legen Sie eine Variable an.
   Der Name ist GITHUB_PERSONAL_ACCESS_TOKEN.
   Schreiben Sie das Token nie in eine Datei.
   Kopieren Sie es nie in den Chat.

3. OpenCode neu starten.
   Prüfen Sie danach mit dem Befehl opencode mcp list.
   Der Server github soll „connected“ zeigen.

4. Arbeiten.
   ChatGPT liest das öffentliche Repository.
   Oder Sie geben Auszüge im Chat ein.
   Vorschläge kommen als Branch und Pull Request.

5. Prüfen und zusammenführen.
   Sie lesen den Pull Request.
   Sie entscheiden, ob er gilt.

## Regeln

- Niemals direkt auf master schreiben.
- Keine Zugangsdaten in Dateien, Commits oder Chats.
- Nichts löschen ohne Ihre Erlaubnis.
- Den Ordner docs nicht von Hand ändern.
  Er wird mit einem Befehl neu erstellt.
- Den Ordner virtual_field_generator nicht anfassen.
  Er bleibt privat.
- Keine bezahlten Dienste einschalten.
  Suno und OpenCode Go bleiben aus, bis Sie sie wollen.

## Prüfliste vor jedem Pull Request

- [ ] Die Änderung ist klein.
- [ ] Sie hat ein klares Ziel.
- [ ] Im Diff stehen keine Zugangsdaten.
- [ ] Der Text ist leicht zu lesen.
- [ ] Das Wort barrierefrei steht nicht im Text.
- [ ] Der Satz „mit echten Nutzern getestet“ steht nicht im Text.
- [ ] Der Prüfbefehl des Projekts ist gelaufen.

## Offene Punkte

- Ob ChatGPT in Ihrem Tarif eine Verbindung mit GitHub hat: nicht geprüft.
- Ob OpenCode Go Kosten verursacht: nicht geprüft.
- Die Datei service.json im Benutzerordner hat einen Schlüssel.
  Sie darf nicht in Git landen.
- Im Repository liegen Dateien ohne Git.
  Dazu gehören .gitar, GITAR.md und eine Log-Datei.
  Ich habe sie nicht verändert.
