# Fehlerbericht

Die App erzeugt beim Tippen auf **Fehler melden** einen technischen Bericht. Der Nutzer schreibt nur eine kurze Beschreibung. Ein Screenshot ist optional. Uhrzeit und App-Version setzt die App selbst.

## Ablauf

1. Die App hält einen Ringpuffer der letzten Ereignisse.
2. Beim Melden hängt sie diesen Puffer an die Beschreibung.
3. Die Datei `fehlerbericht.json` kann geteilt werden. Ein optionaler Screenshot liegt daneben als `screenshot.jpg`.

Es gibt keine Videoaufnahme und keine manuelle Zeiteingabe.

## Was aufgenommen wird

- lokale Zeitstempel
- App-Version und Build
- Plattform und Systemversion
- Benutzeraktionen wie Ansichtswechsel, Chat verschieben, Pause, Spulen, Neu laden
- technische Fehler und Hänger des Players

## Was nicht aufgenommen wird

- Streaminhalt
- Chatnachrichten
- Zugangsdaten, Tokens, Cookies, Client-Secrets
- unnötige personenbezogene Daten

Der Redaktor entfernt unter anderem `Bearer`, `access_token`, `refresh_token`, `client_secret`, `oauth:` und Hostnamen aus URLs.

## Datenformat

`format` ist `froschtv-fehlerbericht`, `formatVersion` ist `1`.

```json
{
  "format": "froschtv-fehlerbericht",
  "formatVersion": 1,
  "createdAt": "2027-01-01T22:00:00Z",
  "appVersion": "1.0.0",
  "build": "1",
  "platform": "iOS",
  "osVersion": "18.0",
  "description": "Bild blieb bei Minute 3 stehen",
  "screenshotAttached": false,
  "events": [
    {
      "timestamp": "2027-01-01T21:59:12Z",
      "category": "player",
      "message": "Player hängt"
    }
  ]
}
```

Zeiten sind ISO-8601. `events` ist aufsteigend sortiert, ältestes Ereignis zuerst. Der Ringpuffer fasst 200 Einträge. Ist er voll, fallen die ältesten Einträge weg.

## Schnittstelle für das Meldeformular

Ein anderes Formular, etwa von ChatGPT, soll diese Datei unverändert annehmen:

- Pflichtfeld für den Nutzer: `description`
- Automatisch enthalten: `createdAt`, `appVersion`, `build`, `platform`, `osVersion`, `events`
- Optional: Screenshot, erkennbar an `screenshotAttached`
- Keine zusätzlichen Pflichtfelder für Uhrzeit oder Version

Das Formular soll den JSON-Inhalt anzeigen oder weiterreichen und keine Chattexte oder Tokens nachfordern.
