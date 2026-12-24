# koennensiebittelauterreden

Lokale deutsche Live-Untertitel fuer den Kirchen-Beamer auf dem Apple M1 Mac, geschrieben in **Blood 0.0.21** (Untertitel-Kern) und **Swift / AppKit** (macOS-Overlay ueber Keynote im Vollbild).

Alles laeuft 100 % lokal auf dem Mac ohne Cloud-Anbindung und ohne Internetpflicht im Gottesdienst.

## Architektur

1. **Blood-Untertitel-Kern (`core/`, Blood 0.0.21):**
   - **Ruhiger Live-Zeilenumbruch (`layout.blood`):** UTF-8-sichere Zeichenzaehlung fuer deutsche Umlaute (`ä, ö, ü, ß`), wortgenauer Umbruch (42 bis 64 Zeichen, 2 oder 3 Zeilen), Whisper-Artefaktfilter (`[Musik]`, `(Musik)`, `(Gesang)`, `[Gesang]`, `(Orgel)`, `[Orgel]`, `♪`, `♫`, `(Stille)`, `[BLANK_AUDIO]`) und Halluzinationsfilter (z. B. Amara.org, „Vielen Dank fuers Zuschauen“).
   - **Kirchen- und Bibel-Woerterbuch (`glossary.blood` + `glossary.txt`):** Eingebaute Regeln fuer Gottesdienst- und Bibelbegriffe (`Neckarwestheim`, `Kyrie`, `Halleluja`, `Epheser`, `Psalmen`, `Abendmahl`, `Lukas`, `Matthäus`, `Paulus`, `Fürbitte`, `Segen`, `ELKW`) sowie einfache Textdatei `glossary.txt` (`falsch=richtig` pro Zeile).
   - **Vorab-Predigtskript (`script_hints.blood`):** Liest ein abgelegtes Predigt- oder Ablaufskript (`.txt` oder `.md`), extrahiert Bibelstellen (z. B. `Epheser 6,10`, `Lukas 2,1-14`), Eigennamen und Fachbegriffe, erzeugt daraus einen kompakten `--prompt` fuer `whisper-stream` und korrigiert knappe Live-Verhoerer per Levenshtein-Abgleich automatisch auf die exakte Schreibweise aus dem Skript.
   - **Zustandsmaschine und Stille-Timer (`engine.blood`):** Startet standardmaessig im Standby-Zustand **`[PAUSE]`** (Overlay unsichtbar), damit vor der Predigt waehrend Liedern und Gesang nichts ueber den Folien erscheint. Ein Klick auf **„Predigt: LIVE einschalten“** (oder `Cmd+Shift+L`) schaltet scharf, ein zweiter Klick blendet sofort wieder aus. Bei Stille (einstellbar 6 bis 15 Sekunden) blendet der Balken automatisch aus, sodass Keynote-Bibelstellen wieder komplett frei stehen. Keine Rot-gegen-Gruen-Kontraste (barrierefrei bei Rot-Gruen-Sehschwaeche).
   - **C-ABI (`cabi.blood`):** Exportiert alle Funktionen als C-Schnittstelle (`koennensiebittelauterreden.h`) fuer macOS (`staticlib`), Linux (`cdylib`) und WebAssembly (`wasm32-unknown`).

2. **Native macOS Beamer-Overlay-App (`macos/`):**
   - **`BeamerOverlayWindow.swift`:** Randloses, klickdurchlaessiges `NSPanel` (`ignoresMouseEvents = true`) mit `level = .screenSaver` und `collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .stationary]`. Dadurch schwebt der Untertitel-Balken zuverlaessig **ueber Keynote im Vollbild-Praesentationsmodus** auf dem Zweitmonitor (Beamer).
   - **`ControlWindow.swift`:** Kompakte Operator-Steuerung auf dem MacBook-Display (Beamer-Auswahl, Ein-Klick-Schalter „Predigt: LIVE“, Predigtskript und Woerterbuch laden, Schriftgroesse, Position oben/unten, Kontrast-Theme, Stille-Timeout, manuelle Einblendung, globale Kurzbefehle).
   - **`WhisperBridge.swift`:** Startet lokales `whisper-stream` aus `whisper.cpp` mit M1-Metal-GPU-Beschleunigung (`-l de --step 1000 --length 5000 --prompt "..."`) und speist den Text-Stream direkt in den Blood-Kern.

3. **CLI und Web-Vorschau (`cli/`, `web/`):**
   - **`cli/`:** Blood-CLI (`ksblr-cli-linux-x64`) zum lokalen Pipen und Testen mit `--script`, `--glossary`, `--width`, `--lines`, `--json` und `--print-prompt`.
   - **`web/`:** Browser-Vorschau und OBS-Lower-Third (`?beamer=1`) auf Basis von `koennensiebittelauterreden.wasm`.

## Ablauf auf dem Apple M1 Mac

### 1. Lokales Whisper einrichten (einmalig)
```bash
./scripts/setup-whisper-mac.sh
# Optional fuer das groessere Modell ggml-medium.bin:
# ./scripts/setup-whisper-mac.sh --medium
```

### 2. Native macOS-App bauen (ohne Xcode-Projekt)
```bash
./macos/build-macos.sh
```
Das Skript kompiliert den Blood-Kern fuer `macos-arm64` als `staticlib` und baut direkt `releases/KoennenSieBitteLauterReden.app` mit `swiftc`.

### 3. Im Gottesdienst starten (mit Keynote im Vollbild)
1. Beamer anschliessen (Erweiterter Schreibtisch, nicht gespiegelt) und **Keynote** mit den Bibelstellen im Vollbild auf dem Beamer starten.
2. `open releases/KoennenSieBitteLauterReden.app` starten (das Operator-Fenster bleibt auf dem MacBook, der Overlay-Balken startet unsichtbar im **Standby `[PAUSE]`**).
3. Vor dem Gottesdienst optional **„Predigtskript laden (.txt / .md)...“** klicken und **„Mikrofon / Whisper starten“** aktivieren.
4. Zu Beginn der Predigt einmal **„Predigt: LIVE einschalten“** (oder `Cmd+Shift+L`) druecken. Nach der Predigt oder vor einem Lied erneut druecken, um den Balken sofort wieder auszublenden.

## Kurzbefehle auf macOS

| Kurzbefehl | Funktion |
| --- | --- |
| `Cmd + Shift + L` | Predigt LIVE / Standby PAUSE umschalten |
| `Cmd + Shift + P` | Sofort auf Standby PAUSE (Overlay ausblenden) |
| `Cmd + Shift + X` | Untertitel-Text sofort leeren |
| `Cmd + Shift + +` / `-` | Schriftgroesse vergroessern / verkleinern |

## Lokale Tests (Linux / macOS)

```bash
# Blood-Typpruefung und Unit-Tests (Core + CLI)
blood check
blood test

# CLI-Smoke-Test mit Beispiel-Predigt
printf "[Musik] Liebe Gemeinde in neckar westheim, Bonnhoefer sprach in der Gregoriuskirch ueber Agrypnountes.\n" \
  | ./releases/ksblr-cli-linux-x64 --script examples/beispiel-predigt.md --glossary glossary.txt --width 48 --lines 2
```

## Hinweis zu Plattform-Builds

- Auf **Linux** kompiliert und getestet: Blood-Kern (`blood check`, 8/8 `blood test`), `koennensiebittelauterreden.wasm`, `libkoennensiebittelauterreden_linux_x64.so`, `koennensiebittelauterreden.h`, `ksblr-cli-linux-x64` sowie `ksblr-web.tar.gz`.
- Auf dem **Apple M1 Mac** gebaut: `libkoennensiebittelauterreden_macos_arm64.a` und `KoennenSieBitteLauterReden.app` ueber `./macos/build-macos.sh` (da Apple AppKit und das macOS-SDK fuer `arm64-apple-darwin` voraussetzt).
