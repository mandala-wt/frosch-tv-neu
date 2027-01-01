# FroschTV

Native Twitch-App für iPhone und iPad. Die Apple-TV-Oberfläche kommt später dazu. Die Oberfläche ist Deutsch.

Der gemeinsame Kern liegt in `FroschKit`. Die iOS-App liegt in `Apps/iOS`. Hinweise für weitere Arbeit stehen in [AGENTS.md](AGENTS.md).

## Funktionen

- Live-Streams, Aufzeichnungen und Highlights
- Live-Chat und Chat-Replay
- Twitch-Anmeldung mit Sitzung in der Keychain
- Favoriten, Folgen und Suche
- Archiv über die bestehende Server-Schnittstelle zum Raspberry Pi
- Fehler melden mit technischem Ringpuffer

## Bauen

```bash
swift test --package-path FroschKit
xcodegen generate
bash scripts/build-ipa.sh
```

Zugangsdaten gehören nicht ins Repo. Client-IDs und die Archiv-URL trägst du in der App unter Mehr ein oder lokal in `Config/Secrets.xcconfig`.

## Hinweis zum alten Design

Farben, Tabs und das Frosch-Icon folgen der bisherigen FroschTV-App. Das alte Repository war lesbar. Die Live-Seite `https://frosch-tv.apps.grok.bot` hat den Abruf mit 403 abgelehnt.
