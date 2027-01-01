# AGENTS.md

FroschTV ist eine native Twitch-App für Simon Wolf. Die Oberfläche ist Deutsch.

## Architektur

- `FroschKit/`: gemeinsamer Swift-Kern für iPhone, iPad und später Apple TV.
- `Apps/iOS/`: iPhone- und iPad-Oberfläche.
- `Apps/tvOS/`: Platzhalter für die Apple-TV-Oberfläche.
- `project.yml`: XcodeGen-Projekt mit den Targets `FroschTV` und `FroschTVTV`.

`FroschKit` enthält Twitch-Katalog, Wiedergabezugang, Sitzung, Keychain, Live-Chat, Chat-Replay, Favoriten, Suche, Pi-Archiv-Client, Player-Wiederherstellung und den Diagnose-Ringpuffer. UI-Code gehört nicht in den Kern.

## Wer besitzt was

- Gemeinsamer Kern und iOS/iPadOS: FroschTV Grok Bot
- tvOS-App: Claude Code
- Änderungen von Claude Code am gemeinsamen Kern gehören in einen eigenen Pull Request und müssen dort beschrieben werden.

## Branches und Pull Requests

- Nie direkt auf `main` pushen.
- Auf Feature-Branches arbeiten.
- Änderungen kommen per Pull Request nach `main`.
- Pull Requests nicht selbst mergen, außer Simon verlangt das ausdrücklich.

## Bauen und testen

```bash
swift test --package-path FroschKit
xcodegen generate
xcodebuild -project FroschTV.xcodeproj -scheme FroschTV -destination 'generic/platform=iOS Simulator' -configuration Debug CODE_SIGNING_ALLOWED=NO build
```

Zugangsdaten gehören nicht ins Repo. Öffentliche Client-IDs können lokal in `Config/Secrets.xcconfig` oder später in den App-Einstellungen stehen. Secrets gehören in die Keychain der App, nicht in Git.

## IPA

```bash
bash scripts/build-ipa.sh
```

Das erzeugt eine unsignierte IPA unter `dist/FroschTV-<version>-unsigned.ipa`. Simon lässt sie vom Sideload-Anbieter neu signieren.

## Pi-Archiv

Die App spricht dieselbe HTTP-Schnittstelle wie die bisherige Web-App:

- `GET/POST /api/archive`
- `GET/DELETE /api/archive/:id`
- `GET /api/archive/:id/video`
- `GET /api/archive/:id/chat`
- `GET /api/archive/:id/emotes`
- `GET /api/archive/:id/chapters`
- `GET /api/archive/search?q=`

Der Raspberry Pi bleibt unverändert. Er holt Aufträge weiter vom bestehenden Archiv-Server. Die native App spricht diesen Server, nicht den Pi direkt.
