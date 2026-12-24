#!/usr/bin/env bash
set -euo pipefail

# Baut den Blood-Kern fuer Apple Silicon (macos-arm64) als staticlib + C-Header
# und kompiliert direkt die native macOS-App KoennenSieBitteLauterReden.app via swiftc
# (ohne schweres Xcode-Projekt).

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
APP_DIR="$ROOT/releases/KoennenSieBitteLauterReden.app"
BLOOD_BIN="${BLOOD_BIN:-$(command -v blood || echo "$HOME/.blood/bin/blood")}"

if [[ "$(uname -s)" != "Darwin" ]]; then
  echo "[!] Dieses Skript muss auf macOS (Apple Silicon M1/M2/M3/M4) ausgefuehrt werden."
  exit 1
fi

if [[ ! -x "$BLOOD_BIN" ]]; then
  echo "[!] Blood-Compiler nicht gefunden. Bitte blood 0.0.21 installieren oder BLOOD_BIN setzen."
  exit 1
fi

echo "[1/3] Baue Blood-Kern (macos-arm64 staticlib + Header)..."
cd "$ROOT/core"
"$BLOOD_BIN" build ksblr_core \
  --target macos-arm64 \
  --emit staticlib \
  --release --opt z \
  --emit-header "$ROOT/releases/koennensiebittelauterreden.h" \
  -o "$ROOT/releases/libkoennensiebittelauterreden_macos_arm64.a"

echo "[2/3] Erzeuge App-Bundle $APP_DIR ..."
rm -rf "$APP_DIR"
mkdir -p "$APP_DIR/Contents/MacOS" "$APP_DIR/Contents/Resources"
cp "$ROOT/macos/Info.plist" "$APP_DIR/Contents/Info.plist"

echo "[3/3] Kompiliere Swift/AppKit Beamer-Overlay mit swiftc..."
swiftc \
  -O \
  -target arm64-apple-macos13.0 \
  -import-objc-header "$ROOT/macos/Bridging-Header.h" \
  "$ROOT/macos/Sources/BloodSubCore.swift" \
  "$ROOT/macos/Sources/BeamerOverlayWindow.swift" \
  "$ROOT/macos/Sources/WhisperBridge.swift" \
  "$ROOT/macos/Sources/ControlWindow.swift" \
  "$ROOT/macos/Sources/KoennenSieBitteLauterRedenApp.swift" \
  "$ROOT/releases/libkoennensiebittelauterreden_macos_arm64.a" \
  -framework AppKit \
  -framework Foundation \
  -o "$APP_DIR/Contents/MacOS/KoennenSieBitteLauterReden"

echo "[OK] Fertig gebaut: $APP_DIR"
echo "     Starten mit: open \"$APP_DIR\""
