# Unsignierte IPA

Simon sideloadet ohne bezahltes Apple-Developer-Konto. Der Sideload-Anbieter signiert die IPA neu.

## Lokal auf einem Mac mit Xcode

```bash
xcodegen generate
bash scripts/build-ipa.sh
```

Die Datei liegt danach unter `dist/FroschTV-1.0.0-unsigned.ipa`.

## GitHub Actions

Der Workflow **iOS unsigned IPA** führt dieselben Tests aus und lädt die IPA als Artifact `FroschTV-unsigned-ipa` hoch.

## Installation

1. IPA laden
2. Beim Sideload-Anbieter hochladen und neu signieren lassen
3. Auf iPhone oder iPad installieren
4. Unter Mehr die Twitch-Client-ID, die GQL-Client-ID und bei Bedarf die Archiv-Server-URL eintragen

Für die bestehende Confidential-Twitch-App das Client-Secret nur in der App eintragen, nie committen. Die Redirect-URL `froschtv://oauth` muss in der Twitch-Konsole stehen, wenn die Browser-Anmeldung genutzt wird. Alternativ geht die Gerätecode-Anmeldung.
