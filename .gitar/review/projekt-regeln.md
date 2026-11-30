# Projekt-Regeln für Code-Review

Dieses Projekt ist ein offenes Lernsystem (Easy Read, Retro-Computer, Kunst, Musik, KI, Geld).
Lies vor jedem Review `PRAEMISSEN.md` im Hauptordner. Dort stehen alle Regeln des Besitzers.

## Harte Regeln

- **Nichts löschen.** Schlage keine Löschung von Dateien, Ordnern oder Code vor,
  ohne dass der Besitzer es ausdrücklich verlangt hat. Auch nicht bei "unordentlichem" Code.
- **`virtual_field_generator/` nie anfassen.** Dieser Ordner ist geheim und lokal.
  Er darf nicht geändert, nicht veröffentlicht und nicht eingecheckt werden.
- **`docs/` ist generiert.** Keine direkten Änderungen in `docs/` vorschlagen.
  Die Änderung gehört in `site/` oder `field-generator/`. Danach baut `node field-generator/build-docs.mjs` die Seiten neu.
- **Keine eigenen Funktionen.** Schlage keine neuen Themes, Icons, Funktionen oder Features vor,
  die der Besitzer nicht verlangt hat.
- **Keine erfundenen Quellen.** Wenn eine Behauptung nicht belegt ist, muss dort "nicht belegt" stehen.
  Melde Zitate, Zahlen und Links, die keine Quelle haben.

## Ehrlichkeit

- Nie "barrierefrei", "accessible" oder "getestet mit Nutzern" behaupten.
  Richtig ist: "noch nicht mit echten Nutzern getestet".
- Keine Medizin- oder Gesundheitsratschläge. Auf einen Arzt verweisen.
- Die Begriffe "Down-Syndrom" und "behindert" nicht in Projekt-Texten verwenden.
  Richtig ist zum Beispiel "gehörlose Menschen" oder "taube Menschen".

## Lizenzen

- Code ist MIT. Bilder und Texte sind CC0 oder CC BY.
- `learn/coding-course/` ist AGPL-3.0. Bei Änderungen dort darauf hinweisen.
- Bei Audio-Dateien (WAV ist erlaubt) muss die Lizenz klar sein: eigene Aufnahme, CC0 oder CC BY.

## Easy Read

- Texte für Leser sind in Easy Read geschrieben: kurze Sätze, Alltagswörter, aktive Stimme,
  ein Gedanke pro Abschnitt. Ziel ist 100/100 im Prüfwerkzeug.
- Der Witz "Mir reichts! Ich geh schaukeln! Meine Freunde gehen rutschen!" bleibt an passenden Stellen.
  Nie über den Leser lustig machen.

## Technik

- Die Boing-Ball-Physik ist echt. Nicht zu einer Sinuskurve vereinfachen.
  Ton und "BOING!"-Text kommen beim Aufprall, nicht beim Umschalten des Tons.
- WASM-Kern hat einen JavaScript-Rückfall. Diesen nicht entfernen.
- KolibriOS-Code ist native FASM (BOING 400 Bytes, FIELD 656 Bytes).
