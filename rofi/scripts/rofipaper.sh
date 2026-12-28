#!/usr/bin/env bash
## rofipaper: main launcher
## Usage: rofipaper.sh [local|wallhaven]   (default: local)
##
## One mode = one rofi instance. The rofi theme is static: here we only
## color the active tab button (Local / Wallhaven). Wallhaven filters
## (categories, sorting) are displayed in the rofi message bar,
## updated live without closing the window.
## Switching tabs (Local <-> Wallhaven) restarts rofi (see relaunch()).
 
set -euo pipefail
 
ROFI_CONFIG_DIR="${ROFI_CONFIG_DIR:-$HOME/.config/rofi}"
# shellcheck source=/dev/null
source "$ROFI_CONFIG_DIR/scripts/lib/settings.sh"

SCRIPTS_DIR="$HOME/.config/rofi/scripts/walls"
THEME="$HOME/.config/rofi/modules/rofipaper.rasi"
 
export ROFIPAPER_MAIN
ROFIPAPER_MAIN="$(readlink -f "${BASH_SOURCE[0]}")"
 
MODE="${1:-local}"
case "$MODE" in local|wallhaven) ;; *) MODE=local ;; esac
 
# Ensure the scripts exist and are executable
for f in rofipaper-helpers.sh rofipaper-local.sh rofipaper-wallhaven.sh; do
    [[ -f "$SCRIPTS_DIR/$f" ]] || { printf 'rofipaper: missing: %s\n' "$SCRIPTS_DIR/$f" >&2; exit 1; }
    [[ -x "$SCRIPTS_DIR/$f" ]] || chmod +x "$SCRIPTS_DIR/$f" 2>/dev/null || true
done
 
if [[ "${ROFIPAPER_RELAUNCH:-}" == 1 ]]; then
    # internal relaunch: wait for the old rofi to exit
    unset ROFIPAPER_RELAUNCH
    for _ in $(seq 1 40); do
        pgrep -x rofi >/dev/null 2>&1 || break
        sleep 0.05
    done
else
    # Toggle / switch: close the same wallpaper tab, or another open rofi
    if [[ "$MODE" == local ]]; then
        rofi_toggle 'rofipaper-local.sh'
    else
        rofi_toggle 'rofipaper-wallhaven.sh'
    fi
fi
 
# Flush filesystem (in case an editor just saved)
sync
 
# ---------------------------------------------------------------------------
#  Dynamic theme (-theme-str)
# ---------------------------------------------------------------------------
ON='background-color: @accent; border-color: @accent; text-color: @bg;'
 
# Disable rofi default shortcuts (Alt+1, Alt+2, ...) bound to
# kb-custom-N. Buttons keep their action: only the keyboard is cut.
# (if a button stops responding, remove this block and the "${kb_off[@]}" below)
kb_off=()
for n in $(seq 1 13); do kb_off+=("-kb-custom-$n" ""); done
 
if [[ "$MODE" == local ]]; then
    ts=$'mainbox {\n    children: [ "inputbar", "listview" ];\n}\n'
    ts+=$'inputbar {\n    children: [ "button-local", "button-wallhaven", "entry" ];\n}\n'
    ts+="button-local { $ON }"$'\n'
 
    # Preselect the current wallpaper (same sorting as rofipaper-local.sh)
    # shellcheck source=/dev/null
    source "$SCRIPTS_DIR/rofipaper-helpers.sh"
    mapfile -d '' -t _wps < <(
        find "$ROFI_WALLPAPER_DIR" -maxdepth 1 -type f \
            \( -iname '*.jpg' -o -iname '*.jpeg' -o -iname '*.png' \
            -o -iname '*.webp' -o -iname '*.avif' \) -print0 |
            sort -z -f
    )
    _cur="$(get_current_wallpaper)"
    sel_args=()
    if [[ -n "$_cur" ]]; then
        for i in "${!_wps[@]}"; do
            if [[ "${_wps[i]}" == "$_cur" ]]; then
                sel_args=(-selected-row "$i")
                break
            fi
        done
    fi
 
    ts+="button-local { content: \"$(t "Local")\"; }"$'\n'
    ts+="button-wallhaven { content: \"$(t "Wallhaven")\"; }"$'\n'
    ts+="entry { placeholder: \"$(t "Type a keyword...")\"; }"$'\n'
 
    exec rofi \
        -show "$(t "Local")" \
        -modes "$(t "Local"):$SCRIPTS_DIR/rofipaper-local.sh" \
        -theme "$THEME" \
        -theme-str "$ts" \
        -no-config \
        -show-icons \
        -markup-rows \
        -i \
        -matching normal \
        -me-select-entry '' \
        -me-accept-entry MousePrimary \
        "${kb_off[@]}" \
        "${sel_args[@]}"
fi
 
# --- Wallhaven: only the tab button is colored (static) ---
ts="button-wallhaven { $ON }"$'\n'
 
# A click applies the thumbnail (-me-select-entry '' + MousePrimary = accept)
ts+="button-local { content: \"$(t "Local")\"; }"$'\n'
ts+="button-general { content: \"$(t "General")\"; }"$'\n'
ts+="button-animes { content: \"$(t "Animes")\"; }"$'\n'
ts+="textbox-category { str: \"$(t "Categories")\"; }"$'\n'
ts+="textbox-sorting { str: \"$(t "Sort by")\"; }"$'\n'
ts+="button-relevance { content: \"$(t "Relevance")\"; }"$'\n'
ts+="button-random { content: \"$(t "Random")\"; }"$'\n'
ts+="button-date { content: \"$(t "Date")\"; }"$'\n'
ts+="button-views { content: \"$(t "Views")\"; }"$'\n'
ts+="button-favs { content: \"$(t "Favs")\"; }"$'\n'
ts+="button-toplist { content: \"$(t "Top list")\"; }"$'\n'
ts+="button-download { content: \"$(t "Download")\"; }"$'\n'
ts+="button-apply { content: \"$(t "Apply")\"; }"$'\n'
ts+="button-search { content: \"$(t "Search")\"; }"$'\n'
ts+="entry { placeholder: \"$(t "Type a keyword...")\"; }"$'\n'
 
exec rofi \
    -show "$(t "Wallhaven")" \
    -modes "$(t "Wallhaven"):$SCRIPTS_DIR/rofipaper-wallhaven.sh" \
    -theme "$THEME" \
    -theme-str "$ts" \
    -no-config \
    -show-icons \
    -markup-rows \
    -i \
    -matching normal \
    "${kb_off[@]}" \
    -me-select-entry '' \
    -me-accept-entry MousePrimary
 