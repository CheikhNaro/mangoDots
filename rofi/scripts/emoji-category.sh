#!/usr/bin/env bash
# ==============================================================================
# emoji-category.sh — Rofi script mode for an emoji category
# Handles single selection (paste and quit) and multiple selection (Shift to accumulate)
# ==============================================================================

ROFI_CONFIG_DIR="${ROFI_CONFIG_DIR:-$HOME/.config/rofi}"
# shellcheck source=/dev/null
source "$ROFI_CONFIG_DIR/scripts/lib/settings.sh"

CATEGORY="$1"
DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
CAT_FILE="$DIR/../assets/emoji-categories/${CATEGORY}.txt"
SEL_FILE="${XDG_RUNTIME_DIR:-/tmp}/rofi-emoji-selected"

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

if [[ "$ROFI_RETV" -eq 1 ]]; then
    # Normal final selection (without Shift): save, mark for automatic paste,
    # and quit rofi immediately
    SELECTED="$2"
    if [[ -n "$SELECTED" ]]; then
        printf "%s" "$SELECTED" >> "$SEL_FILE"
        : > "$SEL_FILE.final"
    fi
    exit 0
elif [[ "$ROFI_RETV" -ge 10 ]]; then
    # Shift selection: accumulate the emoji in the buffer without closing
    SELECTED="$2"
    if [[ -n "$SELECTED" ]]; then
        printf "%s" "$SELECTED" >> "$SEL_FILE"
        clip_copy < "$SEL_FILE" 2>/dev/null
    fi
fi

# Enable custom shortcuts and keep selection and filter
echo -en "\0use-hot-keys\x1ftrue\n"
echo -en "\0keep-selection\x1ftrue\n"
echo -en "\0keep-filter\x1ftrue\n"
# The search bar only filters: typed text can never be submitted
echo -en "\0no-custom\x1ftrue\n"

# If emojis are already accumulated (via Shift), show the info banner
if [[ -f "$SEL_FILE" && -s "$SEL_FILE" ]]; then
    ACC=$(cat "$SEL_FILE")
    echo -en "\0message\x1f$(t "Selected: %s   (Shift+Click to add more • Click without Shift to paste)" "$ACC")\n"
fi

# List category emojis
if [[ -f "$CAT_FILE" ]]; then
    cat "$CAT_FILE"
else
    echo "❌ $(t "Category not found: %s" "$CATEGORY")"
fi
