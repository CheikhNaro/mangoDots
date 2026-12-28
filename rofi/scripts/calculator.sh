#!/usr/bin/env bash
# calculator.sh — calculatrice rofi : grille de touches (rofi-blocks + qalc).
#   = / Entrée .... calcule        Ctrl+Entrée .. copie le résultat et ferme
#   Ctrl+H ........ historique <-> touches
#   Historique : Entrée / clic copie le résultat, Maj+Suppr efface la ligne

ROFI_CONFIG_DIR="${ROFI_CONFIG_DIR:-$HOME/.config/rofi}"
# shellcheck source=/dev/null
source "$ROFI_CONFIG_DIR/scripts/lib/settings.sh"

# Toggle / switch: close this menu or another open rofi
rofi_toggle 'calculator.rasi'

CALC_STATE=$(mktemp "${XDG_RUNTIME_DIR:-/tmp}/calc.XXXXXX") || exit 1
export CALC_STATE
trap 'rm -f "$CALC_STATE"' EXIT

view=grid
while :; do
    placeholder="$(t "Operation")"
    extra=(-theme-str "entry { placeholder: \"$placeholder\"; }")
    if [ "$view" = grid ]; then
        extra=(-theme-str "$(cat "$ROFI_CONFIG_DIR/modules/calculator-grid.rasi") entry { placeholder: \"$placeholder\"; }")
    fi
    : > "$CALC_STATE"

    CALC_VIEW=$view rofi -modi blocks -show blocks \
        -blocks-wrap "$ROFI_CONFIG_DIR/scripts/calc-grid.py" \
        -no-sort -no-show-match \
        -theme "$ROFI_CONFIG_DIR/modules/calculator.rasi" "${extra[@]}" \
        -kb-remove-char-back "BackSpace,Shift+BackSpace" \
        -kb-custom-1 "Control+h" \
        -me-select-entry "" -me-accept-entry "MousePrimary" 2>/dev/null

    # Le script Python demande une réouverture uniquement pour Ctrl+H
    next=$(head -n1 "$CALC_STATE")
    [ -n "$next" ] || break
    view=$next
done