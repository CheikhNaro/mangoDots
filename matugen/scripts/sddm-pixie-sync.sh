#!/bin/sh
# Synchronise le wallpaper Noctalia vers le thème SDDM pixie.
# Utilisé par le hook wallpaper_changed.
set -eu

src=${1:-}
[ -n "$src" ] || exit 0
[ -f "$src" ] || exit 0

dest=/usr/share/sddm/themes/pixie/assets/current-wallpaper.jpg
stamp="${XDG_CACHE_HOME:-$HOME/.cache}/noctalia/sddm-pixie.src"
lock="${XDG_RUNTIME_DIR:-/tmp}/sddm-pixie-sync.lock"

exec 9>"$lock"
flock 9

sig="$src|$(stat -c '%Y' "$src" 2>/dev/null || echo 0)"
if [ -f "$dest" ] && [ "$(cat "$stamp" 2>/dev/null || true)" = "$sig" ]; then
    exit 0
fi

# SDDM/Qt ne décode pas le WebP : on convertit en JPEG en basse priorité CPU/IO.
nice -n 19 ionice -c3 magick -limit thread 1 -define jpeg:size=3840x2160 \
    "$src" -resize '3840x2160^' -gravity center -extent 3840x2160 \
    -quality 92 "$dest"

mkdir -p "$(dirname "$stamp")" 2>/dev/null || true
printf '%s' "$sig" > "$stamp"

# Les couleurs sont écrites par le post_hook du template sddm-pixie
# (déclenché par colors_changed), on ne relance donc pas noctalia ici.
