#!/usr/bin/env bash
## "Local" mode for rofipaper (Rofi script mode)

set -uo pipefail

# shellcheck source=/dev/null
source "$(dirname "$(readlink -f "${BASH_SOURCE[0]}")")/rofipaper-helpers.sh"

wallpaper_dir="$ROFI_WALLPAPER_DIR"
thumb_dir="$cache_dir/thumbs"

thumb_size=400
thumb_radius=36

# --- Actions triggered by rofi ---
case "${ROFI_RETV:-0}" in
    1)  # click / Enter on a thumbnail: apply then close rofi
    orig="${ROFI_INFO:-}"
    exec >/dev/null 2>&1
    pkill -x rofi || true
    if [[ -n "$orig" && -r "$orig" ]]; then
        apply_wallpaper "$orig"
    fi
    exit 0
    ;;
    22) # "Wallhaven" button
        relaunch wallhaven
        exit 0
        ;;
esac

# --- Otherwise: build the list ---
[[ -d "$wallpaper_dir" ]] || { printf 'rofipaper: folder not found: %s\n' "$wallpaper_dir" >&2; exit 1; }

mapfile -d '' -t wallpapers < <(
    find "$wallpaper_dir" -maxdepth 1 -type f \
        \( -iname '*.jpg' -o -iname '*.jpeg' -o -iname '*.png' \
        -o -iname '*.webp' -o -iname '*.avif' \) -print0 |
        sort -z -f
)

((${#wallpapers[@]} == 0)) && exit 0

mkdir -p "$thumb_dir" || exit 1

im="$(command -v magick || command -v convert || true)"

mapfile -t _stats < <(stat -c '%Y-%s' -- "${wallpapers[@]}" 2>/dev/null)
if ((${#_stats[@]} != ${#wallpapers[@]})); then
    exit 0
fi

thumbs=()
for i in "${!wallpapers[@]}"; do
    base="${wallpapers[i]##*/}"
    key="${_stats[i]}-${base//[^A-Za-z0-9._-]/_}"
    thumbs[i]="$thumb_dir/${key:0:200}.png"
done

make_thumb() {
    local src="$1" dst="$2" tmp s r
    s=$thumb_size; r=$thumb_radius
    tmp="$dst.tmp.$$"
    if "$im" "${src}[0]" -auto-orient -thumbnail "${s}x${s}^" -gravity center -extent "${s}x${s}" \
        \( +clone -alpha extract -fill black -colorize 100 \
           -fill white -draw "roundrectangle 0,0 $((s - 1)),$((s - 1)) $r,$r" \) \
        -alpha off -compose CopyOpacity -composite -strip "PNG32:$tmp" 2>/dev/null &&
        [[ -s "$tmp" ]]; then
        mv -f -- "$tmp" "$dst"
    else
        rm -f -- "$tmp"
        : > "$dst.fail"
    fi
}

if [[ -n "$im" ]]; then
    missing=0
    for i in "${!wallpapers[@]}"; do
        [[ -s "${thumbs[i]}" || -e "${thumbs[i]}.fail" ]] || missing=$((missing + 1))
    done
    if ((missing > 0)); then
        max_jobs="$(nproc 2>/dev/null || echo 4)"
        for i in "${!wallpapers[@]}"; do
            [[ -s "${thumbs[i]}" || -e "${thumbs[i]}.fail" ]] && continue
            make_thumb "${wallpapers[i]}" "${thumbs[i]}" &
            (($(jobs -rp | wc -l) >= max_jobs)) && wait -n
        done
        wait
    fi
fi

current_wallpaper="$(get_current_wallpaper)"

# Required so buttons (kb-custom-N) call this script
# Index of the current wallpaper, to place the selection there on open
selected=-1
if [[ -n "$current_wallpaper" ]]; then
    for i in "${!wallpapers[@]}"; do
        if [[ "${wallpapers[i]}" == "$current_wallpaper" ]]; then
            selected=$i
            break
        fi
    done
fi

# Required so buttons (kb-custom-N) call this script
printf '\0use-hot-keys\x1ftrue\n'
printf '\0markup-rows\x1ftrue\n'
((selected >= 0)) && printf '\0selected-row\x1f%d\n' "$selected"

for i in "${!wallpapers[@]}"; do
    orig="${wallpapers[i]}"
    name="${orig##*/}"
    name="${name%.*}"
    name="${name//[-_]/ }"
    if [[ "$name" =~ ^[0-9]{2}\  ]]; then
        name="${name:3}"
    fi
    name="${name//$'\n'/ }"
    name="${name//$'\r'/ }"
    name="${name//$'\t'/ }"
    name="${name//&/&amp;}"
    name="${name//</&lt;}"
    name="${name//>/&gt;}"

    thumbnail="${thumbs[i]}"
    [[ -s "$thumbnail" ]] || thumbnail="$orig"

    # Options on a line are separated by \x1f (a single \0 after the text)
    if [[ "$orig" == "$current_wallpaper" ]]; then
        printf '%s\0icon\x1f%s\x1finfo\x1f%s\x1factive\x1ftrue\n' "$name" "$thumbnail" "$orig"
    else
        printf '%s\0icon\x1f%s\x1finfo\x1f%s\n' "$name" "$thumbnail" "$orig"
    fi
done