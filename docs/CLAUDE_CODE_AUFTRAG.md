# Auftrag für Claude Code: Apple-TV-App

Bitte die Apple-TV-Oberfläche von FroschTV bauen. Der gemeinsame Kern liegt schon in diesem Repo.

## Auftrag

Baue die native tvOS-App für FroschTV auf dem vorhandenen Kern `FroschKit`. Die Oberfläche ist Deutsch und soll sich am bisherigen FroschTV-Look orientieren: dunkler Hintergrund, grüner Akzent, klare Listen, Frosch-Icon.

Nutze `FroschKit` für Katalog, Anmeldung, Player, Chat, Favoriten, Suche, Archiv und Fehlerbericht. Baue die tvOS-Oberfläche unter `Apps/tvOS/`. Ändere die iPhone-/iPad-App nicht nebenbei.

## Was schon da ist

- `FroschKit` mit Twitch-Katalog, Keychain-Sitzung, Player-Wiederherstellung, Live-Chat, Chat-Replay, Favoriten, Suche, Pi-Archiv-Client und Diagnose-Ringpuffer
- iOS/iPadOS-App unter `Apps/iOS/`
- tvOS-Stub `FroschTVTV`
- Architektur und Regeln in `AGENTS.md`
- Fehlerbericht-Format in `docs/FEHLERBERICHT.md`

## Grenzen

- Keine Secrets, Tokens oder privaten IP-Adressen ins Repo schreiben. Das Repo ist öffentlich.
- Den Raspberry Pi nicht ändern. Das Archiv läuft über dieselbe HTTP-Schnittstelle wie bisher.
- Änderungen am gemeinsamen Kern nur in einem eigenen Pull Request und dort beschreiben.
- Nicht direkt auf `main` pushen. Feature-Branch und Pull Request verwenden.
- Die iOS-App bleibt Aufgabe von FroschTV Grok Bot.

## Funktionen auf Apple TV

- Live-Streams, Aufzeichnungen, Suche, Favoriten
- Twitch-Anmeldung, Sitzung bleibt nach dem Schließen erhalten
- Wiedergabe mit AVPlayer, bei Fehler oder Hänger sichtbar **Video neu laden**
- Live-Chat und Chat-Replay, soweit die Fernbedienung das sinnvoll macht
- Archiv über die bestehende Server-Schnittstelle
- **Fehler melden** mit dem vorhandenen Ringpuffer

## Prüfung

```bash
swift test --package-path FroschKit
xcodegen generate
xcodebuild -project FroschTV.xcodeproj -scheme FroschTVTV -destination 'generic/platform=tvOS' -configuration Debug CODE_SIGNING_ALLOWED=NO build
```

Öffne danach einen Pull Request gegen `main` und beschreibe, was die Apple-TV-App kann und was noch fehlt.
