# Diary App

Flutter MVP fuer eine mobile Tagebuch-App.

## Start

Flutter SDK installieren oder das lokal heruntergeladene SDK verwenden:

```sh
flutter pub get
flutter run
```

## MVP-Fokus

- Stitch-inspirierter Dark-Journal-Look mit `Heute`, `Kalender`, `Schreiben` und `Journal`
- Tagesbasierter Tagebucheintrag mit grosser Schreibflaeche
- Prominente Sprachaufnahme-Aktion mit echter lokaler Audiodatei
- Lokale Speicherung und Bearbeitung bestehender Eintraege
- Kalender- und Journal-Chronik
- KI-Ueberarbeitung als lokale Vorschau, spaeter ueber Backend
- Stimmung und Schlafqualitaet
- Einstellbare Abend-Erinnerung

## Naechste technische Schritte

- Speech-to-Text ueber Backend, z. B. OpenAI Transcription API
- Lokale Speicherung bei wachsendem Datenmodell von `shared_preferences` auf `drift` oder `isar` umstellen
- Biometrische Sperre mit `local_auth`

## Backend-Andockpunkte

- `POST /transcribe`: Audiodatei hochladen, Transkript zurueckgeben.
- `POST /polish`: Originaltext senden, grammatisch verbesserte Version zurueckgeben.
- API-Keys bleiben im Backend, nicht in der App.
