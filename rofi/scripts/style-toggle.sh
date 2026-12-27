#!/usr/bin/env bash
# ─────────────────────────── rofi — toggle transparency + blur ───────────────────────────
# State read by scripts/launcher.sh on next launch.
#   ON  → semi-transparent background (colors.rasi) + visible Mango blur
#   OFF → opaque background (alpha ff) → blur hidden

SCRIPT_DIR="$(cd "$(dirname "$(readlink -f "${BASH_SOURCE[0]}")")" && pwd)"
ROFI_CONFIG_DIR="${ROFI_CONFIG_DIR:-$(dirname "$SCRIPT_DIR")}"
# shellcheck source=/dev/null
source "$ROFI_CONFIG_DIR/scripts/lib/settings.sh"

STATE_DIR="${XDG_CACHE_HOME:-$HOME/.cache}"
STATE_FILE="$STATE_DIR/rofi-style"
mkdir -p "$STATE_DIR"

state=$(cat "$STATE_FILE" 2>/dev/null || echo on)
if [ "$state" = "on" ]; then state=off; else state=on; fi
echo "$state" > "$STATE_FILE"

if command -v notify-send >/dev/null 2>&1; then
    if [ "$state" = "on" ]; then
        notify-send -a Rofi -t 1500 "$(t "Rofi")" "$(t "Transparency & blur: ON")"
    else
        notify-send -a Rofi -t 1500 "$(t "Rofi")" "$(t "Transparency & blur: OFF")"
    fi
fi
