#!/usr/bin/env bash
## rofipaper-wallhaven: rofi script mode, Wallhaven search (SFW only, no API key)
## Dependencies: curl, jq, awww, matugen

set -uo pipefail

# shellcheck source=/dev/null
source "$(dirname "$(readlink -f "${BASH_SOURCE[0]}")")/rofipaper-helpers.sh"

API="https://wallhaven.cc/api/v1/search"
CACHE="$cache_dir/wallhaven"
THUMBS="$CACHE/thumbs"
STATE="$CACHE/state"
RESULTS="$CACHE/results.json"
STALE="$CACHE/stale"
DL_DIR="${ROFIPAPER_DL_DIR:-$ROFI_WALLHAVEN_DIR}"

# Colors of active badges (adapt to your @accent / @bg)
BADGE_BG="${ROFIPAPER_ACCENT:-#89b4fa}"
BADGE_FG="${ROFIPAPER_ON_ACCENT:-#1e1e2e}"

export THUMBS
mkdir -p "$THUMBS"

notify() { command -v notify-send >/dev/null 2>&1 && notify-send -a rofipaper "$@"; return 0; }

# Notification with an "Open folder" button: clicking opens the folder in the file manager.
# (`-A` implies --wait: blocking, so run in a detached subshell.)
notify_open_folder() {   # notify_open_folder <summary> <body> <folder>
    command -v notify-send >/dev/null 2>&1 || return 0
    (
        action=$(notify-send -a rofipaper -A "open=$(t "Open folder")" "$1" "$2" 2>/dev/null)
        if [[ $action == open ]]; then
            command -v xdg-open >/dev/null 2>&1 && xdg-open "$3" >/dev/null 2>&1
        fi
    ) >/dev/null 2>&1 &
    return 0
}

fetch_file() {
    curl -fsSL --max-time 120 -o "$2.part" "$1" && mv -f "$2.part" "$2" || { rm -f "$2.part"; return 1; }
}

# Background worker for apply/download
if [[ ${1:-} == __apply || ${1:-} == __download ]]; then
    action=$1 id=$2 url=$3
    ext=${url##*.}
    mkdir -p "$DL_DIR"
    dest="$DL_DIR/wallhaven-$id.$ext"

    if [[ ! -s $dest ]]; then
        notify -u low -t 2500 "$(t "Wallhaven")" "$(t "Downloading… (%s)" "$id")"
        if ! fetch_file "$url" "$dest"; then
            notify "$(t "Wallhaven")" "$(t "Download Failed (%s)" "$id")"
            exit 1
        fi
    fi

    if [[ $action == __apply ]]; then
        notify -u low -t 2500 "$(t "Wallhaven")" "$(t "Wallpaper applied (%s)" "$id")"
        apply_wallpaper "$dest"
    else
        notify_open_folder "$(t "Wallhaven")" "$(t "Saved: %s" "$dest")" "$DL_DIR"
    fi
    exit 0
fi

# Persistent state
cat_general=1 cat_anime=1 sort=relevance query="" page=1
# shellcheck disable=SC1090
[[ -f $STATE ]] && source "$STATE"

save_state() {
    printf 'cat_general=%q\ncat_anime=%q\nsort=%q\nquery=%q\npage=%q\n' \
        "$cat_general" "$cat_anime" "$sort" "$query" "$page" > "$STATE"
}

esc() { local s=$1; s=${s//&/&amp;}; s=${s//</&lt;}; s=${s//>/&gt;}; printf '%s' "$s"; }

last_page() { jq -r '.meta.last_page // 1' "$RESULTS" 2>/dev/null || echo 1; }

# Badge: colored when active, plain text otherwise
badge() {   # badge <active 0/1> <label>
    if [[ $1 == 1 ]]; then
        printf "<span background='%s' foreground='%s'> %s </span>" "$BADGE_BG" "$BADGE_FG" "$2"
    else
        printf ' %s ' "$2"
    fi
}

sort_badge() {  # sort_badge <sort value> <label>
    if [[ $sort == "$1" ]]; then badge 1 "$2"; else badge 0 "$2"; fi
}

fetch() {
    local cats="${cat_general}${cat_anime}0" tmp
    local args=(-G -sS --max-time 15 "$API"
        --data-urlencode "q=$query"
        -d "categories=$cats" -d "purity=100"
        -d "sorting=$sort" -d "order=desc" -d "page=$page")
    [[ $sort == toplist ]] && args+=(-d "topRange=1M")

    tmp=$(curl "${args[@]}" 2>/dev/null) || return 1
    jq -e '.data' <<<"$tmp" >/dev/null 2>&1 || return 1
    printf '%s' "$tmp" > "$RESULTS"
}

print_list() {
    local err=${1:-} new_sel=${2:-} msg
    # All on a single line: rofi's script protocol is line-oriented
    msg="<b>$(t "Categories")</b> : $(badge "$cat_general" "$(t "General")")$(badge "$cat_anime" "$(t "Animes")") │ "
    msg+=" <b>$(t "Sorting mode")</b> : $(sort_badge relevance "$(t "Relevance")")$(sort_badge random "$(t "Random")")$(sort_badge date_added "$(t "Date-added")")"
    msg+="$(sort_badge views "$(t "Views")")$(sort_badge favorites "$(t "Favs")")$(sort_badge toplist "$(t "Top list")")"
    msg+=" │  <b>$(t "Keyword")</b> : $(esc "${query:-—}") │ <b>$(t "Pages")</b> : $page/$(last_page)"
    [[ -n $err ]] && msg+="   │   <span foreground='#ff6666'>$(esc "$err")</span>"

    # Pango font: applied to the whole message line
    msg="<span font='JetBrainsMono Nerd Font Bold 11'>${msg}</span>"

    printf '\0markup-rows\x1ftrue\n'
    # Keep the selected row when the list is regenerated (otherwise rofi jumps back to the top).
    printf '\0keep-selection\x1ftrue\n'
    # new-selection: forces a specific row (0 = first item); only works with keep-selection.
    [[ -n $new_sel ]] && printf '\0new-selection\x1f%s\n' "$new_sel"
    printf '\0use-hot-keys\x1ftrue\n'
    printf '\0prompt\x1f%s\n' "$(t "Wallhaven")"
    printf '\0message\x1f%s\n' "$msg"

    # rofi closes if the script returns no line: keep one line
    if ! jq -e '.data | length > 0' "$RESULTS" >/dev/null 2>&1; then
        printf '%s\0permanent\x1ftrue\n' "$(t "No results")"
        return 0
    fi

    jq -r '.data[] | "\(.id)\n\(.thumbs.large)"' "$RESULTS" \
        | while read -r id && read -r url; do
              [[ -s $THUMBS/$id.jpg ]] || printf '%s\n%s\n' "$id" "$url"
          done \
        | xargs -r -n2 -P8 sh -c 'curl -fsS --max-time 20 -o "$THUMBS/$0.jpg" "$1" || rm -f "$THUMBS/$0.jpg"'

    jq -r '.data[] | [.id, .resolution, (.favorites | tostring)] | @tsv' "$RESULTS" \
        | while IFS=$'\t' read -r id res fav; do
              printf '%s\0icon\x1f%s\x1finfo\x1f%s\n' "$res · ♥ $fav" "$THUMBS/$id.jpg" "$id"
          done
    return 0
}

refresh() {
    local err=""
    page=1
    save_state
    fetch || err="$(t "request failed")"
    print_list "$err" 0
}

goto_page() {
    local old=$page
    page=$1
    if (( page > old )); then
        notify -u low -t 2500 "$(t "Wallhaven")" "$(t "Loading next page")"
    else
        notify -u low -t 2500 "$(t "Wallhaven")" "$(t "Loading previous page")"
    fi
    if fetch; then
        save_state
        print_list "" 0
    else
        page=$old
        print_list "$(t "request failed")"
    fi
}

# Filter change: simple refresh, rofi stays open (no relaunch)
restart_with_state() {
    refresh
}

launch() {
    local url
    url=$(jq -r --arg id "$2" '.data[] | select(.id == $id) | .path' "$RESULTS" 2>/dev/null | head -n1)
    if [[ -z $url ]]; then
        print_list "$(t "image not found")"
        return
    fi
    setsid -f "$0" "$1" "$2" "$url" >/dev/null 2>&1 </dev/null
    [[ $1 == __download ]] && print_list
    return 0
}

# Routing
find "$THUMBS" -type f -mtime +14 -delete 2>/dev/null || true

retv=${ROFI_RETV:-0}
sel=${1:-}
info=${ROFI_INFO:-}

case $retv in
    0)
        err=""
        if [[ -f $STALE || ! -s $RESULTS ]]; then
            if fetch; then rm -f "$STALE"; else err="$(t "Failed request")"; fi
        fi
        print_list "$err"
        ;;
    1)
        if [[ -n $info ]]; then launch __apply "$info"; else print_list "$(t "Select an image first")"; fi
        ;;
    2)  query=$sel; refresh ;;
    10) cat_general=$((1 - cat_general)); (( cat_general + cat_anime )) || cat_general=1; restart_with_state ;;
    11) cat_anime=$((1 - cat_anime));     (( cat_general + cat_anime )) || cat_anime=1;   restart_with_state ;;
    12) sort=relevance;  restart_with_state ;;
    13) sort=random;     restart_with_state ;;
    14) sort=date_added; restart_with_state ;;
    15) sort=views;      restart_with_state ;;
    16) sort=favorites;  restart_with_state ;;
    17) sort=toplist;    restart_with_state ;;
    18)
        if [[ -n $info ]]; then launch __download "$info"; else print_list "$(t "Select an image first")"; fi
        ;;
    19)
        if (( page > 1 )); then goto_page $((page - 1)); else print_list "$(t "First page")"; fi
        ;;
    20)
        if (( page < $(last_page) )); then goto_page $((page + 1)); else print_list "$(t "Last page")"; fi
        ;;
    21) relaunch local ;;
    *)  print_list ;;
esac