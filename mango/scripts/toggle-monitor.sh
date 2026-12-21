#!/usr/bin/env bash
# Cycle display layout: extended -> mirror -> internal only.

set -euo pipefail

STATE_DIR="${XDG_STATE_HOME:-$HOME/.local/state}/mango"
MODE_FILE="${STATE_DIR}/monitor-mode"
DISPLACED_FILE="${STATE_DIR}/monitor-displaced-windows"
INTERNAL="eDP-1"
MIRROR_X=10000
MIRROR_STEP=5000

mkdir -p "$STATE_DIR"

current_mode="$(cat "$MODE_FILE" 2>/dev/null || printf 'extended')"
case "${1:-}" in
    detect) mode="$current_mode" ;;
    extended|mirror|single) mode="$1" ;;
    "")
        case "$current_mode" in
            extended) mode=mirror ;;
            mirror) mode=single ;;
            *) mode=extended ;;
        esac
        ;;
    *) printf 'Usage: %s [detect|extended|mirror|single]\n' "$0" >&2; exit 2 ;;
esac
if (($# > 1)); then
    printf 'Usage: %s [detect|extended|mirror|single]\n' "$0" >&2
    exit 2
fi

OUTPUTS="$(wlr-randr --json)"
jq -e --arg n "$INTERNAL" 'any(.[]; .name == $n)' <<<"$OUTPUTS" >/dev/null || {
    printf 'Écran interne introuvable : %s\n' "$INTERNAL" >&2
    exit 1
}
mapfile -t EXTERNALS < <(jq -r --arg n "$INTERNAL" '.[] | select(.name != $n) | .name' <<<"$OUTPUTS")

mode_str() {
    local name="$1" width="${2:-0}" height="${3:-0}"
    jq -r --arg n "$name" --argjson w "$width" --argjson h "$height" '
        .[] | select(.name == $n) | .modes
        | (if $w > 0 then map(select(.width == $w and .height == $h)) else . end)
        | if length == 0 then empty
          else max_by([.width * .height, .refresh])
          | "\(.width)x\(.height)@\((.refresh | round))Hz"
          end
    ' <<<"$OUTPUTS"
}

mode_width() {
    local width="${1%%x*}"
    [[ "$width" =~ ^[0-9]+$ ]] || return 1
    printf '%s' "$width"
}

internal_mode="$(mode_str "$INTERNAL")"
[[ -n "$internal_mode" ]] || {
    printf 'Aucun mode vidéo trouvé pour %s\n' "$INTERNAL" >&2
    exit 1
}
internal_width="${internal_mode%%x*}"
internal_height="${internal_mode#*x}"
internal_height="${internal_height%%@*}"
internal_tag="$(mmsg get monitor "$INTERNAL" | jq -r '(.active_tags // [1]) | map(tostring) | join("|")')"
[[ -n "$internal_tag" ]] || internal_tag=1

# Largeur logique actuelle (tient compte du scale et de la rotation).
logical_width() {
    wlr-randr --json | jq -er --arg n "$1" '
        .[] | select(.name == $n)
        | (.modes[] | select(.current)) as $m
        | (if (.transform | test("90|270")) then $m.height else $m.width end) / .scale
        | floor
    '
}

restore_internal() {
    mmsg dispatch "viewcrossmon,$internal_tag,$INTERNAL"
    mmsg dispatch "focusmon,$INTERNAL"
}

save_external_windows() {
    local tmp="${DISPLACED_FILE}.tmp" ext
    : >"$tmp"
    for ext in "${EXTERNALS[@]}"; do
        mmsg get all-clients | jq -r --arg m "$ext" '
            .clients[]
            | select(.monitor == $m)
            | [.id, .monitor, (.tags | map(tostring) | join("|"))]
            | select(.[2] != "")
            | @tsv
        ' >>"$tmp"
    done
    if [[ -s "$tmp" ]]; then
        mv -f "$tmp" "$DISPLACED_FILE"
    else
        rm -f "$tmp"
    fi
}

restore_external_windows() {
    [[ -s "$DISPLACED_FILE" ]] || return 0
    local clients id monitor tags current_monitor
    clients="$(mmsg get all-clients)"
    while IFS=$'\t' read -r id monitor tags; do
        [[ -n "$id" && -n "$monitor" && -n "$tags" ]] || continue
        current_monitor="$(jq -r --arg id "$id" '
            .clients[] | select((.id | tostring) == $id) | .monitor
        ' <<<"$clients")"
        [[ -n "$current_monitor" && "$current_monitor" != "$monitor" ]] || continue
        mmsg dispatch "tagcrossmon,$tags,$monitor" "client,$id"
        clients="$(mmsg get all-clients)"
    done <"$DISPLACED_FILE"
    rm -f "$DISPLACED_FILE"
}

stop_mirror() {
    local id
    while IFS= read -r id; do
        [[ -n "$id" ]] || continue
        mmsg dispatch killclient "client,$id"
    done < <(mmsg get all-clients | jq -r '
        .clients[]
        | select(.appid == "wl-mirror" or .appid == "at.yrlf.wl_mirror")
        | .id
    ')
}

apply_extended() {
    local ext best x
    stop_mirror
    sleep 0.3
    # Toujours replacer l'écran interne : sinon il peut rester loin à droite
    # après le miroir (externes placés à x=10000).
    wlr-randr --output "$INTERNAL" --pos 0,0
    x="$(logical_width "$INTERNAL")"
    for ext in "${EXTERNALS[@]}"; do
        mmsg dispatch "enable_monitor,$ext"
        sleep 0.2
        best="$(mode_str "$ext")"
        [[ -n "$best" ]] || {
            printf 'Aucun mode vidéo trouvé pour %s\n' "$ext" >&2
            return 1
        }
        wlr-randr --output "$ext" --mode "$best" --pos "$x,0"
        x=$((x + $(logical_width "$ext")))
    done
    # Le moniteur réactivé revient sans fond d'écran : le restaurer.
    sleep 0.5
    for ext in "${EXTERNALS[@]}"; do
        awww restore --outputs "$ext" || printf 'Wallpaper non restauré sur %s\n' "$ext" >&2
    done
    restore_external_windows
    restore_internal
}

apply_mirror() {
    local ext best x i=0 tag id last_id=0
    command -v wl-mirror >/dev/null || {
        printf 'wl-mirror introuvable\n' >&2
        return 1
    }
    stop_mirror
    sleep 0.3
    for ext in "${EXTERNALS[@]}"; do
        mmsg dispatch "enable_monitor,$ext"
        sleep 0.2
        best="$(mode_str "$ext" "$internal_width" "$internal_height")"
        best="${best:-$(mode_str "$ext")}"
        [[ -n "$best" ]] || {
            printf 'Aucun mode vidéo trouvé pour %s\n' "$ext" >&2
            return 1
        }
        x=$((MIRROR_X + MIRROR_STEP * i))
        i=$((i + 1))
        wlr-randr --output "$ext" --mode "$best" --pos "$x,0"
        wl-mirror --show-cursor --scaling fit --fullscreen-output "$ext" "$INTERNAL" &
        tag="$(mmsg get monitor "$ext" | jq -r '(.active_tags // [1])[0]')"
        [[ -n "$tag" ]] || tag=1
        id=""
        for _ in {1..30}; do
            sleep 0.1
            id="$(mmsg get all-clients | jq -r --argjson last "$last_id" '
                [.clients[]
                 | select((.appid == "at.yrlf.wl_mirror" or .appid == "wl-mirror") and .id > $last)]
                | max_by(.id) | .id // empty
            ')"
            [[ -n "$id" ]] && break
        done
        [[ -n "$id" ]] || {
            printf 'Fenêtre de miroir introuvable pour %s\n' "$ext" >&2
            return 1
        }
        last_id="$id"
        # Mango ouvre la fenêtre sur l'écran du pointeur : la déplacer sur la sortie visée
        mmsg dispatch "tagcrossmon,$tag,$ext" "client,$id" >/dev/null
        sleep 0.2
        # wl-mirror demande déjà le plein écran (--fullscreen-output) et Mango
        # l'honore : un togglefullscreen inconditionnel le réduisait à 100x100.
        # Ne basculer que si le plein écran n'a pas été appliqué.
        if [[ "$(mmsg get client "$id" | jq -r '.is_fullscreen')" != "true" ]]; then
            mmsg dispatch togglefullscreen "client,$id" >/dev/null
        fi
    done
    restore_internal
}

apply_single() {
    local ext
    stop_mirror
    sleep 0.3
    save_external_windows
    for ext in "${EXTERNALS[@]}"; do
        mmsg dispatch "disable_monitor,$ext"
    done
    restore_internal
}

restore_layout_on_error() {
    local rc=$?
    if (( rc != 0 )) && [[ "${mode:-}" == mirror ]]; then
        set +e
        stop_mirror
        apply_extended >/dev/null 2>&1
        notify-send -u critical "Écrans" "Mode miroir impossible — retour au mode étendu."
    fi
    exit "$rc"
}
trap restore_layout_on_error EXIT

count="${#EXTERNALS[@]}"
[[ "$count" -gt 0 ]] || mode=single

case "$mode" in
    extended) apply_extended; label="Étendu" ;;
    mirror)   apply_mirror; label="Miroir" ;;
    single)   apply_single; label="Interne seul" ;;
esac

printf '%s\n' "$mode" >"$MODE_FILE"
notify-send -u low "Écrans" "Mode : ${label} (${count} externe(s))"