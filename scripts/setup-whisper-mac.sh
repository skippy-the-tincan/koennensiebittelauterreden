#!/usr/bin/env bash
set -euo pipefail

# Ein-Befehl-Setup fuer lokale deutsche Spracherkennung (whisper.cpp + Metal GPU) auf Apple M1 Mac.
# Standardmodell: ggml-small.bin (~466 MB, schnell und genau auf M1).
# Optional fuer maximale Genauigkeit: ./scripts/setup-whisper-mac.sh --medium

MODEL_NAME="small"
if [[ "${1:-}" == "--medium" ]]; then
  MODEL_NAME="medium"
fi

APP_SUPPORT="$HOME/Library/Application Support/KoennenSieBitteLauterReden"
MODEL_DIR="$APP_SUPPORT/models"
MODEL_FILE="$MODEL_DIR/ggml-${MODEL_NAME}.bin"
MODEL_URL="https://huggingface.co/ggerganov/whisper.cpp/resolve/main/ggml-${MODEL_NAME}.bin"

mkdir -p "$MODEL_DIR"

echo "[1/3] Pruefe Homebrew und whisper-cpp..."
if ! command -v brew >/dev/null 2>&1; then
  echo "[!] Homebrew nicht gefunden. Bitte zuerst https://brew.sh installieren."
  exit 1
fi

if ! command -v whisper-stream >/dev/null 2>&1; then
  echo "      Installiere whisper-cpp und sdl2 (fuer Live-Mikrofon-Stream)..."
  brew install whisper-cpp sdl2
fi

echo "[2/3] Lade deutsches Whisper-Modell (ggml-${MODEL_NAME}.bin)..."
if [[ ! -f "$MODEL_FILE" ]]; then
  curl -L --progress-bar "$MODEL_URL" -o "$MODEL_FILE"
else
  echo "      Modell bereits vorhanden: $MODEL_FILE"
fi

echo "[3/3] Kopiere Starter-Woerterbuch (falls noch nicht vorhanden)..."
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
if [[ -f "$ROOT/glossary.txt" && ! -f "$APP_SUPPORT/glossary.txt" ]]; then
  cp "$ROOT/glossary.txt" "$APP_SUPPORT/glossary.txt"
fi

echo ""
echo "[OK] Lokales Whisper-Setup bereit:"
echo "     Binary: $(command -v whisper-stream || echo 'nicht im PATH')"
echo "     Modell: $MODEL_FILE ($(du -h "$MODEL_FILE" | cut -f1))"
echo "     Schnelltest im Terminal:"
echo "     whisper-stream -m \"$MODEL_FILE\" -l de --step 1000 --length 5000"
