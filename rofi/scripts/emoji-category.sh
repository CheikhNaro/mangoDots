#!/usr/bin/env bash
# ==============================================================================
# emoji-category.sh — Rofi script mode for all the emoji categories
# The tabs are theme buttons: switching only reloads the list, rofi stays open.
# Handles single selection (paste and quit) and multiple selection (Shift to accumulate)
# ==============================================================================

ROFI_CONFIG_DIR="${ROFI_CONFIG_DIR:-$HOME/.config/rofi}"
# shellcheck source=/dev/null
source "$ROFI_CONFIG_DIR/scripts/lib/settings.sh"

TABS=(people animals nature food activity travel objects symbols flags all)
# Current tab, carried from one call to the next by rofi (ROFI_DATA)
CATEGORY="${ROFI_DATA:-people}"
DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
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
    SELECTED="$1"
    if [[ -n "$SELECTED" ]]; then
        printf "%s" "$SELECTED" >> "$SEL_FILE"
        : > "$SEL_FILE.final"
    fi
    exit 0
elif [[ "$ROFI_RETV" -eq 10 || "$ROFI_RETV" -eq 11 ]]; then
    # Shift selection: accumulate the emoji in the buffer without closing
    SELECTED="$1"
    if [[ -n "$SELECTED" ]]; then
        printf "%s" "$SELECTED" >> "$SEL_FILE"
        clip_copy < "$SEL_FILE" 2>/dev/null
    fi
fi

# Tab change: Ctrl+F (12), Tab (13), Shift+Tab (14), click on a tab (15-24)
PREVIOUS="$CATEGORY"
index=0
for i in "${!TABS[@]}"; do
    [[ ${TABS[i]} == "$CATEGORY" ]] && index=$i
done
case "${ROFI_RETV:-0}" in
    12) CATEGORY=all ;;
    13) CATEGORY="${TABS[(index + 1) % ${#TABS[@]}]}" ;;
    14) CATEGORY="${TABS[(index - 1 + ${#TABS[@]}) % ${#TABS[@]}]}" ;;
    1[5-9]|2[0-4]) CATEGORY="${TABS[ROFI_RETV - 15]}" ;;
esac
CAT_FILE="$DIR/../assets/emoji-categories/${CATEGORY}.txt"

echo -en "\0data\x1f${CATEGORY}\n"
# Highlight the current tab
for tab in "${TABS[@]}"; do
    if [[ $tab == "$CATEGORY" ]]; then
        printf '\0theme\x1fbutton-%s { background-color: @selected; border-color: @accent; }\n' "$tab"
    else
        printf '\0theme\x1fbutton-%s { background-color: @bg-alt; border-color: transparent; }\n' "$tab"
    fi
done

# Enable custom shortcuts and keep selection and filter
echo -en "\0use-hot-keys\x1ftrue\n"
echo -en "\0keep-selection\x1ftrue\n"
echo -en "\0keep-filter\x1ftrue\n"
# New tab: back to the first emoji
[[ $CATEGORY != "$PREVIOUS" ]] && echo -en "\0new-selection\x1f0\n"
# The search bar only filters: typed text can never be submitted
echo -en "\0no-custom\x1ftrue\n"

# If emojis are already accumulated (via Shift), show the info banner
if [[ -f "$SEL_FILE" && -s "$SEL_FILE" ]]; then
    ACC=$(cat "$SEL_FILE")
    echo -en "\0message\x1f$(t "Selected: %s   (Shift+Click to add more • Click without Shift to paste)" "$ACC")\n"
fi

printf '\0theme\x1fentry { placeholder: "%s"; }\n' "$(t "Search ...")"

# List category emojis
if [[ -f "$CAT_FILE" ]]; then
    cat "$CAT_FILE"
else
    echo "❌ $(t "Category not found: %s" "$CATEGORY")"
fi