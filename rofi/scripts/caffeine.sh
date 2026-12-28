#!/usr/bin/env bash
# caffeine: prevents sleep by stopping swayidle
# Usage: caffeine [toggle|on|off|status]
STATE="${XDG_RUNTIME_DIR:-/tmp}/caffeine.swayidle"
ROFI_CONFIG_DIR="${ROFI_CONFIG_DIR:-$HOME/.config/rofi}"
# shellcheck source=/dev/null
source "$ROFI_CONFIG_DIR/scripts/lib/settings.sh"

OSD_CLIENT="$ROFI_OSD_CLIENT"
SWAYIDLE_SCRIPT="${XDG_CONFIG_HOME:-$HOME/.config}/mango/scripts/swayidle.sh"

notify() {
    "$OSD_CLIENT" --custom-message "$1" --custom-icon preferences-system-power-management
    command -v notify-send >/dev/null && notify-send "$(t "Caffeine")" "$1"
}

# On = state saved AND swayidle not restarted since
is_on() { [[ -f "$STATE" ]] && ! pgrep -x -u "$UID" swayidle >/dev/null; }

on() {
    is_on && return
    pgrep -x -u "$UID" swayidle >/dev/null || { notify "$(t "swayidle is not running")"; return 1; }
    : > "$STATE"
    pkill -x -u "$UID" swayidle
    notify "$(t "Enabled: no sleep")"
}

off() {
    is_on || { rm -f "$STATE"; return; }
    # relance le script : les délais modifiés sont pris en compte
    [[ -r "$SWAYIDLE_SCRIPT" ]] || { notify "$(t "swayidle.sh not found")"; return 1; }
    setsid -f bash "$SWAYIDLE_SCRIPT" >/dev/null 2>&1
    rm -f "$STATE"
    notify "$(t "Disabled: sleep restored")"
}

case "${1:-toggle}" in
    on)     on ;;
    off)    off ;;
    toggle) if is_on; then off; else on; fi ;;
    status) if is_on; then echo on; else echo off; fi ;;
    *)      echo "Usage: ${0##*/} [toggle|on|off|status]" >&2; exit 2 ;;
esac
