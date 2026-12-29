# Pomodoro für macOS (Catalina-Port für macOS 10.15+)

Eine native macOS-App in Swift (**AppKit + SQLite3**) nach dem Vorbild von [paperless-mac](https://github.com/CVLgithub/paperless-mac) für das [Pomodoro-Projekt](https://github.com/CVLgithub/pomodoro), gezielt entwickelt für **macOS Catalina 10.15 (Intel `x86_64`)** und neuer – ohne SwiftUI, ohne Swift Concurrency (`libswift_Concurrency`), ohne SF Symbols und ohne macOS-11+-Pflicht-APIs.

## Schwerpunkt: Menüleisten- & Dock-Integration (Taskleiste)

- **Live-Symbol in der Menüleiste (`NSStatusItem`):**
  - Dynamischer Fortschrittsring als scharfes Template-Symbol (Fokus-Ring, Pausen-Ring, Pausiert-Symbol, Stoppuhr-Symbol oder minimalistisches Pomodoro-Symbol im Leerlauf).
  - Tabellarische Ziffern (`monospacedDigitSystemFont`), damit die laufende Rest- oder Stoppuhrzeit niemals seitlich wackelt.
  - Vier Anzeigemodi unter **Einstellungen → Menüleiste & Dock** (oder per Rechtsklick auf das Symbol):
    - **Mit Aufgabe / Tag:** z. B. `24:18 · Analysis II`
    - **Kompakt:** Symbol + laufende Zeit
    - **Mit Tagesfokuszeit:** zeigt im Leerlauf die heutige Lernzeit (z. B. `1:45/3:00`)
    - **Nur Symbol**
- **Interaktives Menüleisten-Popover (Linksklick):**
  - Direkter Umschalter zwischen **Timer** und **Stoppuhr**, Fortschrittsring, große Restzeit und Ein-Klick-Steuerung (**Start / Pause / Weiter**, **+5 Min.**, **Fertig / Überspringen**, **Zurücksetzen**).
  - Direkte Zuordnung von Aufgabe oder Tag, Tagesziel-Fortschrittsbalken mit Fokus-Serie.
  - **Heute fällig:** Aufgaben direkt abhaken oder per `▶` sofort eine Fokus-Session darauf starten.
  - **Schnelleingabe:** Neue Aufgabe direkt im Popover anlegen (`Enter`), ohne das Hauptfenster zu öffnen.
- **Rechtsklick-Schnellmenü:** Blitzschneller Zugriff auf Start/Pause, +5 Min., Beenden, Moduswechsel, Stoppuhr, Tagesaufgaben-Untermenü, Anzeigemodus, Sync und Fenster.
- **Weiterlaufen ohne Fenster & optionaler Reiner Menüleisten-Betrieb:**
  - Beim Schließen des Hauptfensters läuft die App in der Menüleiste weiter (Timer, Stoppuhr, Live-Sync und Benachrichtigungen laufen ungestört weiter; `⌘Q` beendet sie).
  - Optional lässt sich das **Dock-Symbol bei geschlossenem Fenster ausblenden** (*Einstellungen → Menüleiste & Dock*).
- **Dock-Integration:**
  - Live-**Dock-Badge** (wahlweise *Laufende Zeit*, *Heutige Fokuszeit* oder *Aus*).
  - Dynamisches **Dock-Kontextmenü** (Rechtsklick auf das Dock-Symbol) mit Timer-/Stoppuhr-Steuerung, heutiger Fokuszeit und Direktzugriff auf alle Ansichten.
- **Globale Tastenkürzel (systemweit, ohne Bedienungshilfen-Freigabe):**
  - `⌃⌥⌘P` — Menüleisten-Popover aus jeder App öffnen/schließen
  - `⌃⌥⌘S` — Aktiven Timer (oder laufende Stoppuhr) aus jeder App starten/pausieren

## Enthaltene Funktionen

### Timer & Stoppuhr
- **Pomodoro-Timer:** Fokus, Kurze Pause und Lange Pause (nach 4 Fokus-Runden), intelligente Dauer-Schritte (unter 10 Min. in 1er-, darüber in 5er-Schritten), `+5 Min.`-Verlängerung im Lauf, vorzeitiges Beenden mit Nachfrage (*Speichern / Verwerfen*), Aufgaben- & Tag-Zuordnung.
- **Stoppuhr:** Trennt aktive Fokuszeit und Pausenzeit sauber durch Phasenwechsel (*Aktiv* ↔ *Pause*). Messungen unter 30 Sekunden werden nicht gespeichert.

### Aufgaben & Monatskalender
- **Gruppierte Aufgabenliste:** *Überfällig*, *Heute*, *Demnächst*, *Wiederkehrend*, *Ohne Datum* und *Erledigt*, mit Tag-Filter-Chips und Schnelleingabe (`⌘N`).
- **Wöchentliche Wiederholungen:** Wochentage (`Mo–So`) mit taggenauen Erledigt-Markierungen (`task_occurrence_completions`).
- **Monatskalender:** Monatsnavigation, Tageszähler je Datum und direkte Tagesaufgaben-Liste zum Abhaken oder Starten im Timer.

### Statistik & Sessions
- **Zeiträume:** *Tag*, *Woche*, *Monat* und *Gesamt* mit Vor-/Zurück-Navigation.
- **Kennzahlen:** Gesamtzeit mit anteiligem Periodenvergleich (*Vortag / Vorwoche / Vormonat*), Ø pro aktivem Tag, Fokus-Serie (Streak).
- **Interaktives Balkendiagramm & Tag-Verteilung:** Balken anklickbar für Tagesdetails, farbige Balken pro Tag.
- **Sessions verwalten:** Vergangene Sessions nachtragen (`+`), bestehende Sessions bearbeiten (inkl. getrennter Lernzeit & Pause) sowie Papierkorb zum Wiederherstellen gelöschter Sessions.

### Local-First SQLite, Backend-Sync & Sicherheit
- **SQLite3 (`~/Library/Application Support/PomodoroMac/pomodoro.db`):** Vollständig lokal lauffähig mit derselben Struktur wie die mobile Pomodoro-App.
- **100 % Backend-kompatibel:**
  - Push über Sync-Queue: `POST /push/tag`, `POST /push/tag-group`, `POST /push/task`, `POST /push/session` (inkl. Tombstones).
  - Downsync: `GET /entries` mit `updatedAt`-Merge.
  - **Live-Sync (`GET` / `PUT /timer/live`):** Alle 3 Sekunden mit Revisionsprüfung, Cross-Domain-Konfliktauflösung (Timer vs. Stoppuhr) und `timerWriterDeviceId`-Schutz gegen doppelte Sessions.
  - **LaMetric-Hook:** Optional `POST /learned-time/lametric` beim erstmaligen Erreichen des Tagesziels.
- **Schlüsselbund:** Die Benutzer-ID (`X-User-Id` UUID) und Geräte-ID werden ausschließlich im macOS-Schlüsselbund gespeichert.
- **Fünf Farbwelten:** **Nebel**, **Graphit**, **Schwarz**, **Glut** und **Wald** plus umschaltbare Glas-Effekte (`⌥⌘G`, respektiert *Transparenz reduzieren* und *Kontrast erhöhen*).
- **Lokaler Demo-Modus:** Vollständig erfundene deutsche Beispieldaten im Arbeitsspeicher zum Testen ohne Server oder Änderung eigener Daten.

## Tastenkürzel (Auswahl)

- `⌃⌥⌘P` — Menüleisten-Popover öffnen/schließen (global)
- `⌃⌥⌘S` — Timer / Stoppuhr starten oder pausieren (global)
- `⌘⏎` — Timer starten / pausieren / fortsetzen
- `⌥⌘+` — Laufenden Timer um +5 Minuten verlängern
- `⇧⌘.` — Laufenden Timer beenden & speichern / Pause überspringen
- `⌘1` bis `⌘5` — Timer / Stoppuhr / Aufgaben / Statistik / Einstellungen
- `⌘N` — Neue Aufgabe anlegen
- `⌘R` — Jetzt synchronisieren
- `⌥⌘0` — Hauptfenster nach vorn holen
- `⌥⌘G` — Glas-Effekte umschalten
- `⌘,` — Einstellungen

## Download & erster Start (Gatekeeper-Hinweis)

1. Öffne im GitHub-Repository die [neueste Veröffentlichung](https://github.com/CVLgithub/pomodoro-mac/releases/latest) und lade die ZIP-Datei **`PomodoroMac-v…-macos10.15-x86_64.zip`** herunter.
2. Entpacke die ZIP-Datei und ziehe **`PomodoroMac.app`** in `/Programme`.
3. Da die App ohne Apple-Developer-ID **ad-hoc signiert** ist, beim ersten Start Gatekeeper freigeben:
   - **Finder:** **Rechtsklick** auf `PomodoroMac.app` → **Öffnen** → erneut **Öffnen** bestätigen.
   - **Terminal:**
     ```bash
     xattr -dr com.apple.quarantine /Applications/PomodoroMac.app
     open /Applications/PomodoroMac.app
     ```

## Updates (Sparkle 2.9.6)

Die App unterstützt automatische, EdDSA-signierte Updates über [Sparkle](https://sparkle-project.org) 2.9.6 (die letzte Reihe für macOS 10.15 Catalina). Um signierte Releases zu aktivieren:
1. Einmalig Schlüsselpaar erzeugen: `swift scripts/update_key.swift new`
2. Privaten Schlüssel als Repository-Secret `SPARKLE_PRIVATE_KEY` hinterlegen.
3. Öffentlichen Schlüssel in `scripts/package_app.sh` bei `UPDATE_PUBLIC_KEY` eintragen.
4. Release-Notizen in `docs/releases/v<Version>.md` anlegen und Tag `v<Version>` pushen.

## Catalina-Kompatibilität & CI-Prüfungen

Jeder CI-Lauf auf `macos-15` (Xcode 16.4) prüft automatisch:
- `python3 scripts/check_catalina.py` (keine macOS-11+-APIs, kein SwiftUI, kein Swift Concurrency, keine SF Symbols),
- `swift test` für alle `PomodoroCoreTests` (Timer/Stoppuhr-Engine, Wiederholungen, Statistik, Eingabevalidierung, SQLite-CRUD & Downsync, Live-Sync, Menüleisten-Präsentation),
- `swift build -c release --arch x86_64`,
- `lipo -info` (`x86_64`), `vtool -show-build` (`minos 10.15`), `otool -L` (nur Catalina-Systembibliotheken und Sparkle, kein `libswift_Concurrency`), `codesign --verify --deep --strict`,
- automatische Demo-UI-Screenshots inkl. Menüleisten-Popover (ausschließlich mit erfundenen Daten),
- echter Sparkle-Selbstupdate-Test auf dem Runner (`scripts/test_update.sh`).
