#!/usr/bin/env bash
# ==============================================================================
# rofi-emoji.sh — Rofi emoji picker in a wide grid with categories
# ==============================================================================

ROFI_CONFIG_DIR="${ROFI_CONFIG_DIR:-$HOME/.config/rofi}"
# shellcheck source=/dev/null
source "$ROFI_CONFIG_DIR/scripts/lib/rofi-toggle.sh"

# Toggle / switch: close this menu or another open rofi
rofi_toggle 'emoji.rasi'

DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
SCRIPT="$DIR/emoji-category.sh"
THEME="$DIR/../modules/emoji.rasi"
SEL_FILE="${XDG_RUNTIME_DIR:-/tmp}/rofi-emoji-selected"
SEL_FINAL="$SEL_FILE.final"

# Copy to clipboard: wl-copy (wl-clipboard), with xclip fallback
clip_copy() {
    if command -v wl-copy >/dev/null 2>&1; then
        wl-copy
    elif command -v xclip >/dev/null 2>&1; then
        xclip -selection clipboard -in
    else
        return 1
    fi
}

rm -f "$SEL_FILE" "$SEL_FINAL"

# Active window before rofi opens (target for automatic paste)
PREV_ID=$(mmsg get focusing-client 2>/dev/null | jq -r '.id // empty' 2>/dev/null)
FOCUS_BACK=mango
if [[ -z "$PREV_ID" ]] && command -v umbriel >/dev/null 2>&1; then
    PREV_ID=$(umbriel windows --json 2>/dev/null | jq -r '[.[] | select(.active == true)][0].id // empty')
    FOCUS_BACK=umbriel
fi

# Launch rofi
rofi \
    -modes ":${SCRIPT} people,󰏩:${SCRIPT} animals,󰾢:${SCRIPT} nature,󰶟:${SCRIPT} food,󰒸:${SCRIPT} activity,󰄋:${SCRIPT} travel,󰌵:${SCRIPT} objects,:${SCRIPT} symbols,:${SCRIPT} flags,󰍉:${SCRIPT} all" \
    -show "" \
    -theme "$THEME" \
    -click-to-exit \
    -p ""

# Post-close handling
if [[ -f "$SEL_FILE" ]]; then
    CHOSEN=$(cat "$SEL_FILE")
    rm -f "$SEL_FILE"
    if [[ -n "$CHOSEN" ]]; then
        if printf "%s" "$CHOSEN" | clip_copy; then
            if [[ -f "$SEL_FINAL" && -n "${PREV_ID:-}" ]]; then
                sleep 0.15
                if [[ "$FOCUS_BACK" == mango ]]; then
                    mmsg dispatch "focusid client,$PREV_ID" >/dev/null 2>&1
                elif umbriel windows --json 2>/dev/null | jq -e --arg w "$PREV_ID" 'any(.[]; .id == $w)' >/dev/null; then
                    umbriel msg window-focus "$PREV_ID" 2>/dev/null
                fi
                sleep 0.05
                wtype -M ctrl -k v -m ctrl >/dev/null 2>&1
            fi
        fi
    fi
fi
rm -f "$SEL_FINAL"
