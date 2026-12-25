#!/usr/bin/env bash
# rofi-calc.sh — launches the rofi calculator (rofi-calc) with the dedicated theme.
#   Ctrl+Enter .... copies the current result
#   Enter / click .. copies the result of the chosen (history) entry

ROFI_CONFIG_DIR="${ROFI_CONFIG_DIR:-$HOME/.config/rofi}"
# shellcheck source=/dev/null
source "$ROFI_CONFIG_DIR/scripts/lib/rofi-toggle.sh"

# Toggle / switch: close this menu or another open rofi
rofi_toggle 'calculator.rasi'

out=$(rofi -show calc -modi calc -no-show-match -no-sort \
        -theme "$HOME/.config/rofi/modules/calculator.rasi" \
        -terse -hint-result "" \
        -calc-command "printf %s '{result}' | wl-copy" 2>/dev/null)

# Entry selected with the mouse or with Return (rofi writes it to stdout).
[ -n "$out" ] && printf '%s' "${out##* = }" | wl-copy
