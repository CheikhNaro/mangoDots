#!/bin/bash
# ── tab-launcher side-image.sh ──────────────────────────────────────────
# Generates rofi background images from the current wallpaper provided by awww:
#   - assets/side.jpg → launcher preview panel (modules/launcher.rasi)
#   - assets/powermenu.jpg → powermenu banner (applets powermenu/control-center/...)
#
# Called on wallpaper changes (quickshell quickPaper, rofipaper helpers).
# The result is cached: regenerated only when the wallpaper changes.
#
# Manual usage:  bash ~/.config/rofi/scripts/side-image.sh --force
# ────────────────────────────────────────────────────────────────────────
set -u

SCRIPT_DIR="$(cd "$(dirname "$(readlink -f "${BASH_SOURCE[0]}")")" && pwd)"
ROFI_CONFIG_DIR="${ROFI_CONFIG_DIR:-$(dirname "$SCRIPT_DIR")}"

exec 9>"${XDG_RUNTIME_DIR:-/tmp}/rofi-side-image.lock"
flock 9

STAMP="$ROFI_CONFIG_DIR/assets/.side.src"

# Targets: file:width:height:darkening (in %, 0 = none, 100 = black)
TARGETS=(
    "$ROFI_CONFIG_DIR/assets/side.jpg:346:470:20"
    "$ROFI_CONFIG_DIR/assets/powermenu.jpg:800:238:40"
)

# Area of the image kept when cropping (center, east, west, north…)
GRAVITY=center

# ── 1. Find the current wallpaper ───────────────────────────────────────
# If a valid image path is passed as an argument (e.g. theme hook),
# use it directly; otherwise query awww.
FORCE=0
ARG_SRC=""
for arg in "$@"; do
    case "$arg" in
        --force) FORCE=1 ;;
        *) [ -z "$ARG_SRC" ] && [ -f "$arg" ] && ARG_SRC="$arg" ;;
    esac
done

if [ -n "$ARG_SRC" ]; then
    SRC="$ARG_SRC"
else
    SRC=$(awww query 2>/dev/null | sed -n 's/^.*currently displaying: image: //p' | head -n 1)
fi

if [ -z "$SRC" ] || [ ! -f "$SRC" ]; then
    # Nothing detected: keep the existing images.
    exit 0
fi

# ── 2. Cache: do nothing if the wallpaper has not changed ───────────────
SIG="$SRC|$(stat -c '%Y' "$SRC" 2>/dev/null)"
if [ "$FORCE" != 1 ] && [ "$(cat "$STAMP" 2>/dev/null)" = "$SIG" ]; then
    all_present=1
    for t in "${TARGETS[@]}"; do
        IFS=: read -r out _ <<< "$t"
        [ -f "$out" ] || all_present=0
    done
    [ "$all_present" = 1 ] && exit 0
fi

# ── 3. "Cover" crop in a single decode of the source image ──────────────
CONVERT_CMD=convert
command -v magick >/dev/null 2>&1 && CONVERT_CMD=magick

mkdir -p "$ROFI_CONFIG_DIR/assets"
all_ok=1
ARGS=()
TMPS=()
OUTS=()
last_idx=$(( ${#TARGETS[@]} - 1 ))

for i in "${!TARGETS[@]}"; do
    IFS=: read -r OUT W H DARK <<< "${TARGETS[$i]}"
    TMP=$(mktemp "${TMPDIR:-/tmp}/rofi-bg.XXXXXX.jpg")
    TMPS+=("$TMP")
    OUTS+=("$OUT")
    if [ "$i" -lt "$last_idx" ]; then
        ARGS+=( "(" "+clone" -thumbnail "${W}x${H}^" -gravity "$GRAVITY" -extent "${W}x${H}"
                -fill black -colorize "${DARK}%" -quality 90 -write "$TMP" "+delete" ")" )
    else
        ARGS+=( -thumbnail "${W}x${H}^" -gravity "$GRAVITY" -extent "${W}x${H}"
                -fill black -colorize "${DARK}%" -quality 90 "$TMP" )
    fi
done

if "$CONVERT_CMD" -limit thread 1 -define jpeg:size=800x470 "$SRC" "${ARGS[@]}" 2>/dev/null; then
    for i in "${!TMPS[@]}"; do
        if [ -s "${TMPS[$i]}" ]; then
            mv -f "${TMPS[$i]}" "${OUTS[$i]}"
        else
            rm -f "${TMPS[$i]}"
            all_ok=0
        fi
    done
else
    rm -f "${TMPS[@]}"
    all_ok=0
fi

[ "$all_ok" = 1 ] && printf '%s' "$SIG" > "$STAMP"
