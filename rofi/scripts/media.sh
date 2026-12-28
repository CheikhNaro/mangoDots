#!/usr/bin/env bash

## Rofi: media applet (script mode: window stays open)
## Row 1: add, previous, pause, next, repeat, random
## Row 2: clear, rewind, stop, forward, enqueue, queue

ROFI_CONFIG_DIR="${ROFI_CONFIG_DIR:-$HOME/.config/rofi}"
# shellcheck source=/dev/null
source "$ROFI_CONFIG_DIR/scripts/lib/settings.sh"

theme="$HOME/.config/rofi/modules/media.rasi"
src_icons="$HOME/.config/rofi/assets/feather-icons"
cache_icons="${XDG_CACHE_HOME:-$HOME/.cache}/rofi/media-icons"
colors_file="$HOME/.config/rofi/colors.rasi"
cover_cache="${XDG_CACHE_HOME:-$HOME/.cache}/rofi"
fallback_cover="$HOME/.config/rofi/assets/powermenu.jpg"
track_cover=""

# Player choice: a local player always comes before the browser
last_file="${XDG_RUNTIME_DIR:-/tmp}/rofi-media.player"
PLAYER=""
playerctl() { command playerctl -p "${PLAYER:-%any}" "$@"; }

# The higher the score, the higher the player priority
score_player() {
	local p=$1 score=0
	case "${p,,}" in
		firefox*|chromium*|chrome*|google-chrome*|brave*|vivaldi*|opera*|edge*|msedge*|librewolf*|zen*|floorp*|qutebrowser*|epiphany*|plasma-browser*|kdeconnect*) ;;
		*) score=100 ;;	# local player
	esac
	[ "$(command playerctl -p "$p" status 2>/dev/null)" = "Playing" ] && (( score += 10 ))
	[ "$p" = "$2" ] && (( score += 2 ))	# last used
	[[ ${p,,} == *amberol* ]] && (( score += 1 ))
	echo "$score"
}

pick_player() {
	local p last score best=-1
	last="$(cat "$last_file" 2>/dev/null)"
	PLAYER=""
	while read -r p; do
		# playerctld is only a relay: it would mirror the browser
		[[ -z $p || $p == playerctld ]] && continue
		score="$(score_player "$p" "$last")"
		(( score > best )) && { best=$score; PLAYER="$p"; }
	done < <(command playerctl -l 2>/dev/null)
	[ -n "$PLAYER" ] && printf '%s' "$PLAYER" > "$last_file"
}

fetch_track_cover() {
	local art_url mime uri_path extension tmp
	art_url="$(playerctl metadata mpris:artUrl 2>/dev/null)" || return 0
	[ -n "$art_url" ] || return 0
	case "$art_url" in
		file://*|http://*|https://*) ;;
		data:image/*\;base64,*)
			mkdir -p "$cover_cache"
			track_cover="$cover_cache/current-cover.img"
			printf '%s' "${art_url#*,}" | base64 -d > "$track_cover" 2>/dev/null || track_cover=""
			return 0 ;;
		*) return 0 ;;
	esac

	mkdir -p "$cover_cache" || {
		printf 'rofi-media: could not create the album art cache\n' >&2
		return 0
	}
	tmp="$(mktemp "$cover_cache/.cover.XXXXXX")" || {
		printf 'rofi-media: could not prepare the album art cache\n' >&2
		return 0
	}
	if ! mime="$(command curl --fail --silent --show-error --location \
		--max-time 8 --max-filesize 15M \
		--proto '=http,https,file' --proto-redir '=http,https' \
		--output "$tmp" --write-out '%{content_type}' "$art_url" 2>/dev/null)"; then
		rm -f -- "$tmp"
		printf 'rofi-media: could not fetch the active player album art\n' >&2
		return 0
	fi

	case "${mime%%;*}" in
		image/jpeg|image/jpg|image/pjpeg) extension=jpg ;;
		image/png) extension=png ;;
		image/webp) extension=webp ;;
		image/gif) extension=gif ;;
		image/svg+xml) extension=svg ;;
		*)
			uri_path="${art_url%%\?*}"
			uri_path="${uri_path%%\#*}"
			extension="${uri_path##*.}"
			extension="${extension,,}"
			case "$extension" in
				jpg|jpeg) extension=jpg ;;
				png|webp|gif|svg) ;;
				*)
					rm -f -- "$tmp"
					printf 'rofi-media: unsupported album art format\n' >&2
					return 0
					;;
			esac
			;;
	esac

	if [ ! -s "$tmp" ]; then
		rm -f -- "$tmp"
		printf 'rofi-media: fetched album art is empty\n' >&2
		return 0
	fi
	track_cover="$cover_cache/current-cover.$extension"
	if ! mv -f -- "$tmp" "$track_cover"; then
		rm -f -- "$tmp"
		printf "rofi-media: could not save the album art\n" >&2
		track_cover=""
	fi
}

# Sets $cover to the banner of the current track. rofi caches images by path,
# so each track needs its own file name.
update_cover() {
	local key source fallback_sig
	# Include the fallback's mtime/size so a wallpaper change invalidates
	# cached banners that were generated without album art.
	fallback_sig="$(stat -c '%Y:%s' "$fallback_cover" 2>/dev/null)"
	key="$(playerctl metadata --format '{{mpris:artUrl}}|{{xesam:url}}|{{title}}' 2>/dev/null | md5sum)"
	key="${key%% *}-$(printf '%s' "$fallback_sig" | md5sum | cut -d' ' -f1)"
	cover="$cover_cache/banner-${key}.png"
	[ -s "$cover" ] && return
	mkdir -p "$cover_cache"
	track_cover=""
	fetch_track_cover
	source="${track_cover:-$fallback_cover}"
	rm -f -- "$cover_cache"/banner-*.png
	magick "${source}[0]" -resize '566x340^' -gravity center -extent 566x340 "$cover" 2>/dev/null ||
		cp -f -- "$source" "$cover" 2>/dev/null || cover="$source"
}

notify_msg() {
	command -v notify-send > /dev/null || return 0
	notify-send -u low -t 1500 "$1"
}

notify_track() {
	local track
	track="$(playerctl metadata --format '{{artist}} - {{title}}' 2>/dev/null)"
	[ -n "$track" ] && notify_msg "  $track"
}

build_icons() {
	local fg cached svg
	fg="$(awk '/^[[:space:]]*fg:/ {gsub(/;/, "", $2); print $2}' "$colors_file" 2>/dev/null)"
	fg="${fg:-#ffffff}"
	mkdir -p "$cache_icons"
	cached="$(cat "$cache_icons/.color" 2>/dev/null)"
	for svg in skip-back play pause skip-forward repeat arrow-right shuffle; do
		if [ "$cached" != "$fg" ] || [ ! -f "$cache_icons/$svg.svg" ]; then
			sed "s/currentColor/$fg/g" "$src_icons/$svg.svg" > "$cache_icons/$svg.svg"
		fi
	done
	# repeat-one: feather "repeat" path with a 1 in the center
	cat > "$cache_icons/repeat-one.svg" <<SVG
<svg xmlns="http://www.w3.org/2000/svg" width="24" height="24" viewBox="0 0 24 24" fill="none" stroke="$fg" stroke-width="2" stroke-linecap="round" stroke-linejoin="round"><polyline points="17 1 21 5 17 9"/><path d="M3 11V9a4 4 0 0 1 4-4h14"/><polyline points="7 23 3 19 7 15"/><path d="M21 13v2a4 4 0 0 1-4 4H3"/><path d="M11 10h1v4"/></svg>
SVG
	# add button icon
	printf '<svg xmlns="http://www.w3.org/2000/svg" width="24" height="24" viewBox="0 0 24 24" fill="none" stroke="%s" stroke-width="2" stroke-linecap="round" stroke-linejoin="round"><path d="M22 19a2 2 0 0 1-2 2H4a2 2 0 0 1-2-2V5a2 2 0 0 1 2-2h5l2 3h9a2 2 0 0 1 2 2zM12 11v6M9 14h6"/></svg>' "$fg" > "$cache_icons/add.svg"
	# second row: recolor both Feather (currentColor) and Material (fill) icons
	for svg in contract-delete rewind stop-circle fast-forward add-notes list; do
		[ "$cached" = "$fg" ] && [ -s "$cache_icons/$svg.svg" ] && continue
		if [ ! -f "$src_icons/$svg.svg" ]; then
			notify_msg "$(t "Missing icon: %s" "$src_icons/$svg.svg")"
			continue
		fi
		sed -E "s/currentColor/$fg/g; s/fill=\"(#[0-9a-fA-F]+|black|white)\"/fill=\"$fg\"/g" \
			"$src_icons/$svg.svg" > "$cache_icons/$svg.svg"
		# no color declared at all: SVG would be drawn black
		grep -qE 'fill=|stroke=' "$cache_icons/$svg.svg" ||
			sed -i "s/<svg /<svg fill=\"$fg\" /" "$cache_icons/$svg.svg"
	done
	printf '%s' "$fg" > "$cache_icons/.color"
}

play_pause() {
	case "$(playerctl status 2>/dev/null)" in
		"")      [ -s "$playlist" ] && start_mpv; return ;;
		Playing) playerctl pause; return ;;
	esac
	playerctl play
	sleep 0.3
	if [ "$(playerctl status 2>/dev/null)" = "Playing" ]; then
		notify_track
	else
		notify_msg "  $(t "Load a track in the player")"
	fi
}

# Uses the player shuffle and checks that it responded
toggle_shuffle() {
	local before after
	before="$(playerctl shuffle 2>/dev/null)"
	playerctl shuffle Toggle 2>/dev/null
	sleep 0.3
	after="$(playerctl shuffle 2>/dev/null)"
	if [ -z "$after" ] || [ "$before" = "$after" ]; then
		notify_msg "$(t "This player does not support controlling shuffle mode")"
	fi
}

# ---------- Local playback (mpv) and media selection ----------
playlist="$cover_cache/media.m3u"
pid_file="${XDG_RUNTIME_DIR:-/tmp}/rofi-media.mpv"
sock="${XDG_RUNTIME_DIR:-/tmp}/rofi-media.sock"	# mpv IPC (queue)

# Sends a command to the mpv launched by this applet (fails if not running)
mpv_cmd() {
	[ -S "$sock" ] || return 1
	python3 - "$sock" "$@" 2>/dev/null <<'PY'
import json, os, socket, sys
path, *cmd = sys.argv[1:]
cmd = [int(a) if a.isdigit() else a for a in cmd]
s = socket.socket(socket.AF_UNIX)
s.settimeout(2)
s.connect(path)
s.sendall((json.dumps({"command": cmd, "request_id": 1}) + "\n").encode())
for line in s.makefile():
    r = json.loads(line)
    if r.get("request_id") == 1:
        break
else:
    sys.exit(1)
if r.get("error") != "success":
    sys.exit(1)
data = r.get("data")
if isinstance(data, list):	# playlist: index, is_current, name
    for i, e in enumerate(data):
        name = os.path.basename(e["filename"]).replace("\n", " ")
        print(i, int(bool(e.get("current"))), name, sep="\t")
elif data is not None:
    print(data)
PY
}

mpv_alive() { mpv_cmd get_property pid >/dev/null; }

# Removes everything from the queue except the current track
clear_queue() {
	local current
	if mpv_cmd playlist-clear >/dev/null; then
		current="$(mpv_cmd get_property path)" && printf '%s\n' "$current" > "$playlist"
		notify_msg "$(t "Queue cleared")"
	else
		notify_msg "$(t "No queue: start playback from this applet")"
	fi
}

# System media folder (whatever the language), otherwise common names
find_media_dir() {
	local d
	# 1. Folder chosen in ~/.config/rofi/settings.conf
	d="$ROFI_MUSIC_DIR"
	[ -d "$d" ] && { echo "$d"; return; }
	# 2. System media folder (whatever the language)
	d="$(xdg-user-dir media 2>/dev/null)"
	[[ -d $d && ${d%/} != "$HOME" ]] && { echo "$d"; return; }
	# 3. Common fallback names
	for d in "$HOME/media" "$HOME/Musique" "$HOME/Music"; do
		[ -d "$d" ] && { echo "$d"; return; }
	done
	echo "$HOME"
}

find_audio() {	# all audio files in a file or folder
	find -L "$1" -type f \( -iname '*.mp3' -o -iname '*.ogg' -o -iname '*.opus' \
		-o -iname '*.flac' -o -iname '*.m4a' -o -iname '*.wav' \) -print0 | sort -zV
}

start_mpv() {	# plays the playlist, replacing the previously launched mpv
	local old p i
	command -v mpv >/dev/null || { notify-send "media" "$(t "Install mpv and mpv-mpris")"; return 1; }
	old="$(cat "$pid_file" 2>/dev/null)"
	[ -n "$old" ] && [ "$(cat "/proc/$old/comm" 2>/dev/null)" = mpv ] && kill "$old"
	# some distributions (Void...) install mpris.so outside the folders
	# automatically loaded by mpv: load it explicitly then
	local plugin=()
	if [ ! -e /etc/mpv/scripts/mpris.so ] && [ ! -e "${XDG_CONFIG_HOME:-$HOME/.config}/mpv/scripts/mpris.so" ]; then
		for p in /usr/lib/mpv-mpris/mpris.so /usr/lib64/mpv-mpris/mpris.so /usr/lib/mpv/mpris.so /usr/lib64/mpv/mpris.so; do
			[ -e "$p" ] && { plugin=(--script="$p"); break; }
		done
	fi
	# play only what was checked: stop mpv from adding the rest of the folder
	# (autoload.lua script, or the autocreate-playlist option of recent mpv)
	local only=(--script-opts-append=autoload-disabled=yes)
	mpv --list-options 2>/dev/null | grep -q -- '--autocreate-playlist' &&
		only+=(--autocreate-playlist=no)
	setsid mpv "${plugin[@]}" "${only[@]}" --input-ipc-server="$sock" --no-video --force-window=no --no-terminal --playlist="$playlist" >/dev/null 2>&1 &
	printf '%s' "$!" > "$pid_file"
	for i in {1..20}; do
		sleep 0.2
		p="$(command playerctl -l 2>/dev/null | grep -m1 '^mpv')" || continue
		printf '%s' "$p" > "$last_file"
		return 0
	done
	notify-send "media" "$(t "mpv is not controllable: check that mpv-mpris is installed")"
}

# ---------- Browser (script mode: window stays open) ----------
dir_file="${XDG_RUNTIME_DIR:-/tmp}/rofi-media.dir"
sel_file="${XDG_RUNTIME_DIR:-/tmp}/rofi-media.sel"

is_selected() { grep -qxF -- "$1" "$sel_file" 2>/dev/null; }

toggle_selected() {
	if is_selected "$1"; then
		grep -vxF -- "$1" "$sel_file" > "$sel_file.tmp"
		mv -f -- "$sel_file.tmp" "$sel_file"
	else
		printf '%s\n' "$1" >> "$sel_file"
	fi
}

# True if every audio file of the folder (subfolders included) is checked
folder_checked() {
	local files
	# cheap test first: avoids scanning folders with nothing checked
	grep -qF -- "${1%/}/" "$sel_file" 2>/dev/null || return 1
	files="$(find_audio "$1" | tr '\0' '\n')"
	[ -n "$files" ] && ! grep -qvxF -f "$sel_file" <<<"$files"
}

# Checks every audio file of the folder, or unchecks them if all are checked
toggle_folder() {
	local files
	files="$(find_audio "$1" | tr '\0' '\n')"
	[ -n "$files" ] || { notify_msg "$(t "No audio files found")"; return; }
	if folder_checked "$1"; then
		grep -vxF -f <(printf '%s\n' "$files") "$sel_file" > "$sel_file.tmp"
	else
		{ cat "$sel_file"; printf '%s\n' "$files"; } | awk '!seen[$0]++' > "$sel_file.tmp"
	fi
	mv -f -- "$sel_file.tmp" "$sel_file"
}

# Labels of the three pinned buttons. rofi reads a button's text only once,
# when the window opens: the count is shown next to the folder path instead.
button_labels() {
	local up play mark
	up="󰁭  $(t "Parent folder")"
	if [ "${ROFI_media_ENQUEUE:-}" = 1 ]; then play="󰐒  $(t "Add to queue (%s)" "")"
	else play="▶  $(t "Play selection (%s)" "")"; fi
	play="${play% ()}"
	mark="󰝣  $(t "Check this entire folder")"
	up="${up//\"/\\\"}"; play="${play//\"/\\\"}"; mark="${mark//\"/\\\"}"
	# one rule per line: rofi misreads several strings on the same line
	printf 'button-up { str: "%s"; }\nbutton-play { str: "%s"; }\nbutton-mark { str: "%s"; }\n' "$up" "$play" "$mark"
}

# label, action or path ; mémorise le numéro de la ligne cliquée
entry() {
	printf '%s\0info\x1f%s\n' "$1" "$2"
	[ "$2" = "$target" ] && target_row=$row_nb
	(( row_nb++ ))
}

print_browser() {
	local dir p label box row_nb=0 target="${1:-}" target_row=""
	dir="$(cat "$dir_file")"

	# la liste est préparée d’abord pour connaître le numéro de la ligne cliquée
	local list="$sel_file.list"
	{
	shopt -s nullglob nocasematch
	for p in "${dir%/}"/*/; do
		p="${p%/}"; label="󰉋  ${p##*/}/"
		folder_checked "$p" && label="$label "
		entry "$label" "$p"
	done
	for p in "${dir%/}"/*; do
		[[ -f $p && $p =~ \.(mp3|ogg|opus|flac|m4a|wav)$ ]] || continue
		box="󰝣"; is_selected "$p" && box=""
		entry "$box  ${p##*/}" "$p"
	done
	shopt -u nullglob nocasematch
	} > "$list"

	printf '\0prompt\x1f%s\n' "$(t "Media")"
	# folder path, number of checked tracks, and a tick if the folder is complete
	local info
	info="$dir    ·    $(grep -c . "$sel_file" 2>/dev/null) ✓"
	folder_checked "$dir" && info="$info    ·    $(t "All this folder (checked)")"
	printf '\0message\x1f%s\n' "$(printf '%s' "$info" | sed 's/&/\&amp;/g; s/</\&lt;/g')"
	printf '\0no-custom\x1ftrue\n'
	# the buttons trigger kb-custom-1/2/3
	printf '\0use-hot-keys\x1ftrue\n'
	# rofi applique le keep-selection de la liste précédente : toujours à true,
	# puis new-selection choisit la ligne (0 quand on change de dossier)
	printf '\0keep-selection\x1ftrue\n'
	printf '\0new-selection\x1f%s\n' "${target_row:-0}"
	cat "$list"
}

# Handles a click; the list is then redisplayed in the same window
browse_action() {
	local dir
	dir="$(cat "$dir_file")"
	# a pinned button was used (ROFI_INFO then holds the highlighted row)
	local action="$ROFI_INFO" keep=""
	case "$ROFI_RETV" in
		10) action=up ;;
		11) action=play; keep="$ROFI_INFO" ;;
		12) action=mark; keep="$ROFI_INFO" ;;
	esac
	case "$action" in
		play)
			if [ -s "$sel_file" ]; then
				# no output: rofi closes, playback starts separately
				local mode=--play
				[ "${ROFI_media_ENQUEUE:-}" = 1 ] && mode=--enqueue
				env -u ROFI_RETV -u ROFI_INFO -u ROFI_DATA -u ROFI_media_BROWSE -u ROFI_media_ENQUEUE \
					setsid -f "$self" "$mode" >/dev/null 2>&1
				return
			fi
			ROFI_INFO="$keep" ;;
		mark) toggle_folder "$dir"; ROFI_INFO="$keep" ;;
		up)   dirname "$dir" > "$dir_file"; ROFI_INFO="" ;;
		*)    if [ -d "$ROFI_INFO" ]; then
		          printf '%s\n' "$ROFI_INFO" > "$dir_file"; ROFI_INFO=""
		      else
		          toggle_selected "$ROFI_INFO"
		      fi ;;
	esac
	print_browser "$ROFI_INFO"
}

# theme of the list views (browser and queue)
# mouse wheel and touchpad = Up/Down arrows, so that the list loops
list_keys=(-ml-row-up '' -ml-row-down ''
	-kb-row-up 'Up,Control+p,ScrollUp' -kb-row-down 'Down,Control+n,ScrollDown')

list_theme='mainbox { children: [ "inputbar", "message", "listview" ]; }
			inputbar { background-image: none; background-color: @bg-alt; padding: 6px; spacing: 10px;
				border: 2px solid; border-color: @accent; border-radius: 10px;
				children: [ "textbox-prompt-colon", "entry" ]; }
			textbox-prompt-colon { str: "󰍉"; expand: false; width: 44px; padding: 8px 0px; border-radius: 8px;
				background-color: @accent; text-color: @bg; horizontal-align: 0.5; vertical-align: 0.5; }
			entry { expand: true; padding: 8px 4px; font: "JetBrainsMono Nerd Font 14"; vertical-align: 0.5;
				background-color: transparent; text-color: @fg; cursor: text;
				placeholder: "Search a file or a folder ..."; placeholder-color: @fg; }
			listview { columns: 1; lines: 12; spacing: 4px; fixed-height: false; flow: vertical; hover-select: true; scrollbar: true; cycle: true; }
			element { padding: 6px 10px; children: [ "element-text" ]; }
			element-text { font: "JetBrainsMono Nerd Font Bold 14"; background-color: transparent; text-color: inherit; }
			scrollbar { handle-width: 2px; handle-color: @accent; background-color: @bg-alt; border-radius: 999px; margin: 0px 0px 0px 8px; }'

# adds the pinned buttons between the folder path and the list (browser only)
# rofi under-estimates each button by about 1px. Left directly in mainbox, that
# costs the list a whole row (empty space at the bottom): the buttons are grouped
# in "pinned", and dummy-slack gives the group the few pixels it lacks.
button_theme='mainbox { spacing: 4px; children: [ "inputbar", "message", "pinned", "listview" ]; }
			pinned { orientation: vertical; expand: false; spacing: 4px; background-color: transparent; children: [ "dummy-slack", "button-up", "button-play", "button-mark" ]; }
			dummy-slack { expand: true; padding: 4px 0px; background-color: transparent; }
			inputbar { margin: 0px 0px 10px 0px; }
			message { margin: 0px; }
			button-up, button-play, button-mark { expand: false; padding: 6px 10px; border-radius: 10px;
				margin: 0px 14px 0px 0px; border: 2px solid; border-color: transparent; font: "JetBrainsMono Nerd Font Bold 14";
				background-color: @bg-alt; text-color: @fg; horizontal-align: 0; cursor: pointer; }
			element { padding: 6px 10px 7px 10px; border-radius: 10px; border: 2px solid; }
			element normal.normal, element alternate.normal { border-color: transparent; }
			listview { lines: 10; }
			button-up { action: "kb-custom-1"; }
			button-play { action: "kb-custom-2"; }
			button-mark { action: "kb-custom-3"; }'

open_browser() {
	local dir
	dir="$(find_media_dir)"
	printf '%s\n' "$dir" > "$dir_file"
	: > "$sel_file"
	ROFI_media_BROWSE=1 exec rofi -show media -modes "media:$self" -i \
		hover-select -me-select-entry '' -me-accept-entry MousePrimary -theme "$theme" \
		-theme-str "$list_theme" -theme-str "$button_theme" \
		-theme-str "$(button_labels "$dir")" "${list_keys[@]}"
}

# audio files of the selection, one per line, without duplicates
collect_selection() {
	local p
	while IFS= read -r p; do
		find_audio "$p"
	done < <(sort -V "$sel_file") | tr '\0' '\n' | awk '!seen[$0]++'
}

play_selection() {
	mkdir -p "$cover_cache"
	collect_selection > "$playlist"
	if [ ! -s "$playlist" ]; then
		notify-send "media" "$(t "No audio files found")"
		return 1
	fi
	start_mpv
}

# appends the selection to the running queue (or just plays it)
enqueue_selection() {
	local f n=0
	mpv_alive || { play_selection; return; }
	while IFS= read -r f; do
		mpv_cmd loadfile "$f" append-play >/dev/null || continue
		printf '%s\n' "$f" >> "$playlist"
		(( n++ ))
	done < <(collect_selection)
	notify_msg "$(t "%s track(s) added to the queue" "$n")"
}

# ---------- Queue view ----------
print_queue() {
	local i cur name mark row_nb=1 current_row=0
	printf '\0prompt\x1f%s\n' "$(t "Queue")"
	printf '\0message\x1f%s\n' "$(t "Queue (click a track to play it)")"
	printf '\0no-custom\x1ftrue\n'
	printf '\0keep-selection\x1ftrue\n'
	printf '󰁮  %s\0info\x1fback\n' "$(t "Back to controls")"
	while IFS=$'\t' read -r i cur name; do
		mark="󰎇"
		[ "$cur" = 1 ] && { mark="▶"; current_row=$row_nb; }
		printf '%s  %s\0info\x1f%s\n' "$mark" "$name" "$i"
		(( row_nb++ ))
	done < <(mpv_cmd get_property playlist)
	printf '\0new-selection\x1f%s\n' "$current_row"
}

queue_action() {
	if [ "$ROFI_INFO" = back ]; then
		# no output: rofi closes, then the controls reopen
		env -u ROFI_RETV -u ROFI_INFO -u ROFI_DATA -u ROFI_media_QUEUE \
			setsid -f "$self" --controls >/dev/null 2>&1
		return
	fi
	mpv_cmd playlist-play-index "$ROFI_INFO" >/dev/null
	mpv_cmd set pause no >/dev/null
	sleep 0.2
	print_queue
}

# Actually stops the current player (mpv closes completely)
stop_media() {
	local pid
	if [ -n "$PLAYER" ]; then
		playerctl stop
	else
		# mpv launched by this applet but invisible to playerctl
		pid="$(cat "$pid_file" 2>/dev/null)"
		[ -n "$pid" ] && [ "$(cat "/proc/$pid/comm" 2>/dev/null)" = mpv ] && kill "$pid"
	fi
	sleep 0.3
	pick_player	# the stopped player may be gone: show the next one
}

do_action() {
	case "$1" in
		add)
			# exit without printing anything: rofi closes, then the browser opens
			env -u ROFI_RETV -u ROFI_INFO -u ROFI_DATA \
				setsid -f "$self" --browse >/dev/null 2>&1
			exit 0 ;;
		previous) playerctl previous ;;
		pause)    play_pause ;;
		next)     playerctl next ;;
		repeat)
			case "$(playerctl loop 2>/dev/null)" in
				Playlist) playerctl loop Track ;;
				Track)    playerctl loop None ;;
				*)        playerctl loop Playlist ;;
			esac
			;;
		random)   toggle_shuffle ;;
		clear)    clear_queue ;;
		rewind)   playerctl position 10- ;;
		forward)  playerctl position 10+ ;;
		stop)     stop_media ;;
		enqueue)
			env -u ROFI_RETV -u ROFI_INFO -u ROFI_DATA \
				setsid -f "$self" --browse-add >/dev/null 2>&1
			exit 0 ;;
		queue)
			if ! mpv_alive; then
				notify_msg "$(t "No queue: start playback from this applet")"
			else
				env -u ROFI_RETV -u ROFI_INFO -u ROFI_DATA \
					setsid -f "$self" --queue >/dev/null 2>&1
				exit 0
			fi ;;
	esac >/dev/null
	sleep 0.2	# let the player update its state
}

row() { printf '%s\0icon\x1f%s/%s.svg\x1finfo\x1f%s\n' "$1" "$cache_icons" "$3" "$2"; }

# seconds -> m:ss (or h:mm:ss)
fmt_time() {
	local t=$1
	if (( t >= 3600 )); then
		printf '%d:%02d:%02d' $((t/3600)) $((t%3600/60)) $((t%60))
	else
		printf '%d:%02d' $((t/60)) $((t%60))
	fi
}

track_time() {
	local pos len
	pos="$(playerctl position 2>/dev/null)"; pos="${pos%%[.,]*}"
	len="$(playerctl metadata mpris:length 2>/dev/null)"
	[[ $pos =~ ^[0-9]+$ && $len =~ ^[0-9]+$ ]] || return
	printf '    %s ~ %s' "$(fmt_time "$pos")" "$(fmt_time $((len / 1000000)))"
}

# avancement de la piste en % (0 si la durée est inconnue)
track_percent() {
	local pos len pct
	pos="$(playerctl position 2>/dev/null)"; pos="${pos%%[.,]*}"
	len="$(playerctl metadata mpris:length 2>/dev/null)"
	[[ $pos =~ ^[0-9]+$ && $len =~ ^[0-9]+$ ]] && (( len >= 1000000 )) || { echo 0; return; }
	pct=$(( pos * 100000000 / len ))
	(( pct > 100 )) && pct=100
	echo "$pct"
}

# couleur littérale lue dans colors.rasi : theme_color nom repli
theme_color() {
	local c
	c="$(sed -n "s/^[[:space:]]*$1:[[:space:]]*\([^;]*\);.*/\1/p" "$colors_file" 2>/dev/null | head -n1)"
	[[ $c == \#* || $c == rgb* ]] || c="$2"
	printf '%s' "$c"
}

# jauge : 101 couleurs côte à côte, les premières remplies selon le %
progress_gradient() {
	local i list="" on off
	on="$(theme_color selected '#7c5cbf')"
	off="$(theme_color bg-alt '#313244')"
	for (( i = 0; i <= 100; i++ )); do
		if (( i < $1 )); then list+="${list:+, }$on"; else list+="${list:+, }$off"; fi
	done
	printf 'linear-gradient(to right, %s)' "$list"
}

print_menu() {
	local status artist title prompt mesg pause_icon=play repeat_icon=arrow-right active=""
	status="$(playerctl status 2>/dev/null)"
	if [ -z "$status" ]; then
		prompt="$(t "Nothing playing ...")"
		mesg="$(t "No active media player")"
		# explains why media launched here does not show up
		local pid
		pid="$(cat "$pid_file" 2>/dev/null)"
		if ! command -v playerctl >/dev/null; then
			mesg="$(t "Install playerctl")"
		elif [ -n "$pid" ] && [ "$(cat "/proc/$pid/comm" 2>/dev/null)" = mpv ]; then
			mesg="$(t "mpv plays without MPRIS: install mpv-mpris")"
		fi
	else
		artist="$(playerctl metadata artist 2>/dev/null)"
		title="$(playerctl metadata title 2>/dev/null)"
		prompt="${artist:-$(t "Media")}$(track_time)"
		local name="${PLAYER%%.instance*}"
		mesg="${title:+$title :: }$status  [${name##*.}]"
	fi
	# the message is read as Pango markup: escape & and <
	mesg="$(printf '%s' "$mesg" | sed 's/&/\&amp;/g; s/</\&lt;/g')"

	[ "$status" = "Playing" ] && pause_icon=pause
	case "$(playerctl loop 2>/dev/null)" in
		Playlist) repeat_icon=repeat;      active=4 ;;
		Track)    repeat_icon=repeat-one; active=4 ;;
	esac
	[ "$(playerctl shuffle 2>/dev/null)" = "On" ] && active="${active:+$active,}5"

	# use-hot-keys : la touche du tic (kb-custom-1) rappelle le script
	printf '\0use-hot-keys\x1ftrue\n'
	# jauge : le fond de la barre du titre se remplit avec la piste
	local pct=0
	[ -n "$status" ] && pct="$(track_percent)"
	update_cover
	printf '\0theme\x1finputbar { background-image: url("%s", width); } message { background-image: %s; }\n' \
		"$cover" "$(progress_gradient "$pct")"
	printf '\0prompt\x1f%s\n' "$prompt"
	printf '\0message\x1f%s\n' "$mesg"
	printf '\0active\x1f%s\n' "$active"
	printf '\0keep-selection\x1ftrue\n'
	printf '\0no-custom\x1ftrue\n'

	row "$(t "Add")" add add
	row "$(t "Previous")" previous skip-back
	row "$(t "Pause")" pause "$pause_icon"
	row "$(t "Next")" next skip-forward
	row "$(t "Repeat")" repeat "$repeat_icon"
	row "$(t "Random")" random shuffle
	row "$(t "Clear")" clear contract-delete
	row "$(t "Rewind")" rewind rewind
	row "$(t "Stop")" stop stop-circle
	row "$(t "Forward")" forward fast-forward
	row "$(t "Enqueue")" enqueue add-notes
	row "$(t "Queue")" queue list
}

self="$(readlink -f "$0")"

# Called by rofi (initial display then each click)
if [ -n "$ROFI_RETV" ]; then
	if [ "${ROFI_media_BROWSE:-}" = 1 ]; then
		if [ "$ROFI_RETV" != 0 ]; then browse_action; else print_browser; fi
		exit 0
	fi
	if [ "${ROFI_media_QUEUE:-}" = 1 ]; then
		if [ "$ROFI_RETV" = 1 ]; then queue_action; else print_queue; fi
		exit 0
	fi
	pick_player
	[ "$ROFI_RETV" = 1 ] && do_action "${ROFI_INFO:-$1}"
	print_menu
	exit 0
fi

# wait for the applet to close (2 s maximum)
wait_rofi() { for _ in {1..20}; do pgrep -x rofi >/dev/null || break; sleep 0.1; done; }

case "$1" in
	--browse|--browse-add)	# media browser, launched by a button
		wait_rofi
		[ "$1" = --browse-add ] && export ROFI_media_ENQUEUE=1
		open_browser ;;
	--queue)
		wait_rofi
		ROFI_media_QUEUE=1 exec rofi -show media -modes "media:$self" -i \
			-no-hover-select -me-select-entry '' -me-accept-entry MousePrimary \
			-theme "$theme" -theme-str "$list_theme" "${list_keys[@]}" ;;
	--play|--enqueue|--controls)
		if [ "$1" = --play ]; then play_selection || exit 1; fi
		if [ "$1" = --enqueue ]; then enqueue_selection || exit 1; fi
		# wait for the list to close, then reopen the controls
		wait_rofi
		sleep 0.3	# lets mpv publish the title
		ROFI_FROM_CONTROL_CENTER=1 exec "$self" ;;
esac

# Launch from the terminal or shortcut
# Toggle / switch: close this menu or another open rofi
rofi_toggle '-show media'

build_icons
pick_player
update_cover
# tic chaque seconde pour faire avancer la jauge ($$ devient rofi après exec)
if command -v wtype >/dev/null; then
	( while sleep 1; [ "$(cat "/proc/$$/comm" 2>/dev/null)" = rofi ]; do
		wtype -k F24
	done ) >/dev/null 2>&1 &
else
	notify_msg "$(t "Install wtype to animate the progress bar")"
fi
exec rofi -show media -modes "media:$self" \
    -hover-select \
	-show-icons -selected-row 2 -theme "$theme" \
	-theme-str "inputbar { background-image: url(\"$cover\", width); }" \
	-theme-str 'textbox { background-color: transparent; }' \
	-kb-custom-1 F24 \
	-me-select-entry '' -me-accept-entry MousePrimary