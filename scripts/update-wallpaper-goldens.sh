#!/bin/bash
# Rewrite the wallpaper golden images (Packages/KoppsaWallpaper/Tests/Golden/Wallpaper) from the current renderer,
# then print which files changed. Review the changed images before committing them.
set -euo pipefail
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
DIR="$ROOT/Packages/KoppsaWallpaper/Tests/Golden/Wallpaper"
mkdir -p "$DIR"
BEFORE="$(cd "$DIR" && shasum *.png 2>/dev/null || true)"
cd "$ROOT/Packages/KoppsaWallpaper"
LOG="$(mktemp)"
if ! KOPPSA_UPDATE_GOLDENS=1 swift test --filter WallpaperGoldenTests >"$LOG" 2>&1; then cat "$LOG"; exit 1; fi
AFTER="$(cd "$DIR" && shasum *.png)"
CHANGED="$(diff <(echo "$BEFORE") <(echo "$AFTER") | grep '^>' | awk '{print $3}' || true)"
if [ -z "$CHANGED" ]; then
    echo "No golden changed."
else
    echo "Changed:"
    echo "$CHANGED" | sed 's/^/  /'
fi
