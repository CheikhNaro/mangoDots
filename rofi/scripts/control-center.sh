#!/usr/bin/env bash

## Rofi: Control Center (4x6) — script mode (ROFI_RETV) & single click

ROFI_CONFIG_DIR="${ROFI_CONFIG_DIR:-$HOME/.config/rofi}"
# shellcheck source=/dev/null
source "$ROFI_CONFIG_DIR/scripts/lib/settings.sh"

theme="$HOME/.config/rofi/modules/control-center.rasi"
src_icons="$HOME/.config/rofi/assets/feather-icons"
cache_icons="${XDG_CACHE_HOME:-$HOME/.cache}/rofi/cc-icons"
colors_file="$HOME/.config/rofi/colors.rasi"
scripts_dir="$HOME/.config/rofi/scripts"
osd_client="$ROFI_OSD_CLIENT"

# Buttons : name -> SVG files in feather-icons directory
items=(
	# Rofi fills columns top to bottom: each group of 4 = one column.
	"wifi:wifi.svg"
	"caffeine:coffee.svg"
	"calculator:calculator.svg"
	"translate:translate.svg"
	"bluetooth:bluetooth.svg"
	"media:media.svg"
	"calendar:calendar.svg"
	"monitor:monitor.svg"
	"volume:volume-2.svg"
	"colorpicker:color-picker.svg"
	"airplane:airplane.svg"
	"wallhaven:image.svg"
	"dnd:bell-off.svg"
	"lens:google-lens.svg"
	"downloads:download.svg"
	"notifications:message-notification.svg"
	"brightness:moon.svg"
	"ocr:ocr-doc.svg"
	"linksy:smartphone.svg"
	"qrcode:qr-code.svg"
	"powerprofile:battery-half.svg"
	"recorder:video-off.svg"
	"sysmon:health-outline.svg"
	"clock:timers.svg"
)
# Disposition : "classic" ou "bento" (ROFI_CC_LAYOUT dans settings.conf)
layout="${ROFI_CC_LAYOUT:-classic}"
bento_theme="$HOME/.config/rofi/modules/control-center-bento.rasi"
if [ "$layout" = bento ]; then
	# Ordre ligne par ligne (grille 3x3, lignes 3 à 5). Les autres cases sont
	# des boutons (voir control-center-bento.rasi).
	items=(
		"recorder:video-off.svg" "colorpicker:color-picker.svg" "monitor:monitor.svg"
		"translate:translate.svg" "qrcode:qr-code.svg" "calculator:calculator.svg"
		"linksy:smartphone.svg" "ocr:ocr-doc.svg" "lens:google-lens.svg"
	)
fi
profile_icons=(feather.svg balanced.svg performance.svg)

build_icons() {
	local fg cached entry svg
	fg="$(awk '/^[[:space:]]*fg:/ {gsub(/;/, "", $2); print $2}' "$colors_file" 2>/dev/null)"
	fg="${fg:-#ffffff}"
	mkdir -p "$cache_icons"
	cached="$(cat "$cache_icons/.color" 2>/dev/null)"
	for entry in "${items[@]}"; do
		svg="${entry#*:}"
		if [ "$cached" != "$fg" ] || [ ! -f "$cache_icons/$svg" ]; then
			sed "s/currentColor/$fg/g" "$src_icons/$svg" > "$cache_icons/$svg"
		fi
	done
	for svg in "${profile_icons[@]}"; do
		if [ "$cached" != "$fg" ] || [ ! -f "$cache_icons/$svg" ]; then
			sed "s/currentColor/$fg/g" "$src_icons/$svg" > "$cache_icons/$svg"
		fi
	done
	if [ "$cached" != "$fg" ] || [ ! -f "$cache_icons/video.svg" ]; then
		sed "s/currentColor/$fg/g" "$src_icons/video.svg" > "$cache_icons/video.svg"
	fi
	if [ "$cached" != "$fg" ] || [ ! -f "$cache_icons/volume-x.svg" ]; then
		sed "s/currentColor/$fg/g" "$src_icons/volume-x.svg" > "$cache_icons/volume-x.svg"
	fi
	[ "$cached" != "$fg" ] && printf '%s' "$fg" > "$cache_icons/.color"
}

# Pango-escape $1 into the global variable P (no fork).
pango_set() {
	local s="$1"
	s="${s//&/\&amp;}"
	s="${s//</\&lt;}"
	s="${s//>/\&gt;}"
	P="$s"
}

# XML-escape $1 into the global variable XML (no fork).
xml_set() {
	local s="$1"
	s="${s//&/\&amp;}"
	s="${s//</\&lt;}"
	s="${s//>/\&gt;}"
	XML="$s"
}

# Readable compositor name, derived from XDG_CURRENT_DESKTOP (dynamic).
compositor_name() {
	local raw="${XDG_CURRENT_DESKTOP:-}"
	raw="${raw%%:*}"
	case "$raw" in
		mango)    printf 'Mango' ;;
		hyprland) printf 'Hyprland' ;;
		sway)     printf 'Sway' ;;
		niri)     printf 'Niri' ;;
		river)    printf 'River' ;;
		labwc)    printf 'labwc' ;;
		"")       printf 'unknown' ;;
		*)        printf '%s' "$raw" ;;
	esac
}

# Compositor version: queries its binary (--version then -v).
compositor_version() {
	local raw name candidate bin out ver
	raw="${XDG_CURRENT_DESKTOP:-}"
	name="${raw%%:*}"
	[ -n "$name" ] || return 0

	bin=""
	for candidate in "$name" "${name,,}"; do
		if command -v "$candidate" >/dev/null 2>&1; then
			bin="$candidate"
			break
		fi
	done
	[ -n "$bin" ] || return 0

	# `--version` first; if the output has no number (e.g. mango prints its usage), try `-v`.
	out="$(timeout 0.5s "$bin" --version 2>/dev/null)" || true
	if ! printf '%s' "$out" | grep -qE '[0-9]+\.[0-9]+'; then
		out="$(timeout 0.5s "$bin" -v 2>/dev/null)" || true
	fi
	ver="$(printf '%s' "$out" | grep -oE '[0-9]+\.[0-9]+(\.[0-9]+)*' | head -n 1)"
	[ -n "$ver" ] && printf '%s' "$ver"
}

compositor_label() {
	local name ver
	name="$(compositor_name)"
	ver="$(compositor_version)"
	if [ -n "$ver" ]; then
		printf '%s %s' "$name" "$ver"
	else
		printf '%s' "$name"
	fi
}

# Pretty distro name, read from /etc/os-release (PRETTY_NAME, otherwise NAME).
os_pretty_name() {
	local line pretty="" name=""
	if [ -r /etc/os-release ]; then
		while IFS= read -r line || [ -n "$line" ]; do
			case $line in
				PRETTY_NAME=*) pretty="${line#*=}"; pretty="${pretty#\"}"; pretty="${pretty%\"}" ;;
				NAME=*)        name="${line#*=}"; name="${name#\"}"; name="${name%\"}" ;;
			esac
		done </etc/os-release
	fi
	printf '%s' "${pretty:-${name:-unknown}}"
}

# Static header lines (user, host, compositor, distro) cached on disk:
# they do not change between openings, so avoid querying the compositor and
# /etc/passwd every time.
static_info_cache="$cache_icons/.static"
static_info_load() {
	local host_key="" cached key
	IFS= read -r host_key < /proc/sys/kernel/hostname 2>/dev/null || true
	key="${XDG_CURRENT_DESKTOP:-}:${USER:-$(id -un)}:${host_key}"
	local account_name user_name host_name desktop_name os_name line ver
	if [ -r "$static_info_cache" ]; then
		{ IFS= read -r cached; IFS= read -r account_name; IFS= read -r user_name
		  IFS= read -r host_name; IFS= read -r desktop_name; IFS= read -r os_name; } <"$static_info_cache"
		if [ "$cached" = "$key" ] && [ -n "$host_name" ]; then
			static_user="${user_name:-$account_name}"
			static_host="$host_name"
			static_desktop="$desktop_name"
			static_os="$os_name"
			static_account="$account_name"
			return 0
		fi
	fi
	account_name="${USER:-$(id -un)}"
	user_name=""
	if IFS=: read -r _ _ _ _ gecos _ _ < <(getent passwd "$account_name" 2>/dev/null); then
		user_name="${gecos%%,*}"
	fi
	host_name="$(< /proc/sys/kernel/hostname)"
	desktop_name="$(compositor_label)"
	os_name="$(os_pretty_name)"
	printf '%s\n%s\n%s\n%s\n%s\n%s\n' "$key" "$account_name" "$user_name" "$host_name" "$desktop_name" "$os_name" >"$static_info_cache" 2>/dev/null || true
	static_user="${user_name:-$account_name}"
	static_host="$host_name"
	static_desktop="$desktop_name"
	static_os="$os_name"
	static_account="$account_name"
}

launch_applet() {
	(sleep 0.1; env -u ROFI_RETV ROFI_FROM_CONTROL_CENTER=1 "$scripts_dir/$1") >/dev/null 2>&1 &
	exit 0
}

# Le control center doit rester affiché jusqu'à ce que l'écran soit figé :
# colorpicker.sh crée $ready à ce moment-là (attente de 2 s au maximum).
launch_colorpicker() {
	local ready="${XDG_RUNTIME_DIR:-/tmp}/colorpicker.ready" _
	rm -f -- "$ready"
	(env -u ROFI_RETV COLORPICKER_READY="$ready" "$scripts_dir/colorpicker.sh") >/dev/null 2>&1 &
	for _ in {1..100}; do
		[ -e "$ready" ] && break
		sleep 0.02
	done
	rm -f -- "$ready"
	exit 0
}

launch_powermenu() {
	(for _ in {1..20}; do pgrep -x rofi >/dev/null || break; sleep 0.05; done
	 sleep 0.3
	 exec env -u ROFI_RETV -u ROFI_INFO -u ROFI_DATA -u ROFI_OUTSIDE "$scripts_dir/powermenu.sh") >/dev/null 2>&1 &
	exit 0
}

launch_external() {
	(sleep 0.1; env -u ROFI_RETV "$1") >/dev/null 2>&1 &
	exit 0
}

do_action() {
	case "$1" in
		wifi)         launch_applet "wifi.sh" ;;
		caffeine)     "$scripts_dir/caffeine.sh" toggle >/dev/null 2>&1 ;;
		bluetooth)    launch_applet "bluetooth.sh" ;;
		recorder)     if [ "$("$scripts_dir/screen-recorder.sh" status 2>/dev/null)" = recording ]; then
			"$scripts_dir/screen-recorder.sh" stop >/dev/null 2>&1
		else
			(sleep 0.1; env -u ROFI_RETV ROFI_FROM_CONTROL_CENTER=1 "$scripts_dir/screenshot.sh" --record) >/dev/null 2>&1 &
			exit 0
		fi ;;
		volume)       launch_applet "volume.sh" ;;
		powerprofile) launch_applet "battery.sh" ;;
		dnd)          if pgrep -x swaync >/dev/null 2>&1; then
			if timeout 1s swaync-client --toggle-dnd >/dev/null 2>&1; then
				dnd_state="$(timeout 1s swaync-client --get-dnd 2>/dev/null)" || dnd_state=off
				case "$dnd_state" in
					true|on|1)  "$osd_client" --custom-message "$(t "DND enabled")" --custom-icon notifications ;;
					*)          "$osd_client" --custom-message "$(t "DND disabled")" --custom-icon notifications-disabled ;;
				esac
			else
				printf 'control-center: swaync-client could not toggle DND\n' >&2
			fi
		else
			printf 'control-center: swaync is not running\n' >&2
		fi ;;
		media)        launch_applet "media.sh" ;;
		brightness)   launch_applet "brightness.sh" ;;
		colorpicker)  launch_colorpicker ;;
		lens)         launch_external "$scripts_dir/google-lens.sh" ;;
		downloads)    (xdg-open "$ROFI_DOWNLOADS_DIR") >/dev/null 2>&1 & exit 0 ;;
		ocr)          launch_applet "ocr.sh" ;;
		calculator)   launch_external "$scripts_dir/calculator.sh" ;;
		calendar)     launch_applet "calendar.sh" ;;
		airplane)     if ! LC_ALL=C rfkill -rno SOFT 2>/dev/null | grep -q '^unblocked$'; then
			rfkill unblock all >/dev/null 2>&1 || true
			nmcli radio wifi on >/dev/null 2>&1 || true
			"$osd_client" --custom-message "$(t "Airplane mode disabled")" --custom-icon airplane-mode-disabled
		else
			rfkill block all >/dev/null 2>&1 || true
			nmcli radio all off >/dev/null 2>&1 || true
			"$osd_client" --custom-message "$(t "Airplane mode enabled")" --custom-icon airplane-mode
		fi ;;
		linksy)       (sleep 0.1; env -u ROFI_RETV bash -c "$ROFI_PHONE_CMD") >/dev/null 2>&1 & exit 0 ;;
		sysmon)       (sleep 0.1; env -u ROFI_RETV bash -c "$ROFI_SYSMON_CMD") >/dev/null 2>&1 & exit 0 ;;
		translate)    launch_applet "translate.sh" ;;
		monitor)      launch_external "$HOME/.config/mango/scripts/mangomon_gui.py" ;;
		notifications) (sleep 0.1; env -u ROFI_RETV swaync-client -t -sw) >/dev/null 2>&1 & exit 0 ;;
		wallhaven)    (sleep 0.1; quickpaper wallhaven) >/dev/null 2>&1 & exit 0 ;;
		wallpaper)    if [ -n "$ROFI_WALLPAPER_CMD" ]; then
			(sleep 0.1; env -u ROFI_RETV bash -c "$ROFI_WALLPAPER_CMD") >/dev/null 2>&1 & exit 0
		fi ;;
		qrcode)       launch_applet "qrcode.sh" ;;
		clock)     launch_applet "clock.sh" ;;
		avatar)       (sleep 0.1; env -u ROFI_RETV xdg-open "$ROFI_AVATAR_DIR") >/dev/null 2>&1 & exit 0 ;;
	esac
}

# Active power profile. D-Bus first (instant); powerprofilesctl is slower to
# start and could exceed the timeout. The last known value is kept as fallback.
power_profile_get() {
	local svc out="" cache="$cache_icons/.profile"
	for svc in org.freedesktop.UPower.PowerProfiles net.hadess.PowerProfiles; do
		out="$(timeout 0.5s busctl --system get-property "$svc" "/${svc//.//}" "$svc" ActiveProfile 2>/dev/null)"
		out="${out#*\"}"
		out="${out%\"}"
		[ -n "$out" ] && break
	done
	[ -n "$out" ] || out="$(timeout 0.5s powerprofilesctl get 2>/dev/null)"
	if [ -n "$out" ]; then
		printf '%s' "$out" >"$cache"
		printf '%s' "$out"
	else
		cat "$cache" 2>/dev/null
	fi
}

# "Now playing" line from "player\x1fstatus\x1fartist\x1ftitle".
# Same priority as media.sh: a local player comes before the browser.
now_playing() {
	local name instance status artist title score best=0 text="" icon
	while IFS=$'\x1f' read -r name instance status artist title; do
		[[ -n $title && $name != playerctld ]] || continue
		case "${name,,}" in
			firefox*|chromium*|chrome*|brave*|vivaldi*|opera*|edge*|msedge*|librewolf*|zen*|floorp*|qutebrowser*|epiphany*|plasma-browser*|kdeconnect*)
				case "$status" in
					Playing) score=2 ;;
					Paused)  score=1 ;;
					*)       continue ;;
				esac ;;
			*)	case "$status" in
					Playing) score=4 ;;
					Paused)  score=3 ;;
					*)       continue ;;
				esac ;;
		esac
		(( score > best )) || continue
		best=$score
		target=$instance
		icon="󰝚"; [ "$status" = Paused ] && icon="󰏤"
		text=$title
		text_artist=$artist
	done <<<"$1"
	# "target": returns only the displayed player (for the stop button)
	if [ "${2:-}" = target ]; then printf '%s' "${target:-}"; return 0; fi
	[ -n "$text" ] || return 0
	if [ "${2:-}" = full ]; then printf '%s\x1f%s\x1f%s' "$icon" "$text" "${text_artist:-}"; return 0; fi
	(( ${#text} > 30 )) && text="${text:0:29}…"
	pango_set "$text"
	printf '%s  %s' "$icon" "$P"
}

track_info() {
	timeout 0.5s playerctl -a metadata --format $'{{playerName}}\x1f{{playerInstance}}\x1f{{status}}\x1f{{artist}}\x1f{{title}}' 2>/dev/null
}

# ---------- Tuile média du bento ----------
fallback_cover="$HOME/.config/rofi/assets/powermenu.jpg"
cover_dir="${XDG_CACHE_HOME:-$HOME/.cache}/rofi"

# $1 = lecteur ; définit $cover (548x354, soit 2x la tuile), assombrie.
# Un nom de fichier par pochette : rofi met les images en cache par chemin.
cc_cover() {
	local url="" key tmp src
	[ -n "$1" ] && url="$(timeout 0.5s playerctl -p "$1" metadata mpris:artUrl 2>/dev/null)"
	key="$(printf '%s' "${url:-$(stat -c '%Y:%s' "$fallback_cover" 2>/dev/null)}" | md5sum)"
	cover="$cover_dir/cc-tilecover-548-${key%% *}.png"
	[ -s "$cover" ] && return
	mkdir -p "$cover_dir"
	tmp="$(mktemp "$cover_dir/.cc-art.XXXXXX")" || { cover="$fallback_cover"; return; }
	case "$url" in
		data:image/*\;base64,*) printf '%s' "${url#*,}" | base64 -d >"$tmp" 2>/dev/null ;;
		file://*|http://*|https://*)
			curl -fsSL --max-time 3 --max-filesize 15M --proto '=http,https,file' \
				-o "$tmp" "$url" 2>/dev/null ;;
	esac
	src="$tmp"; [ -s "$tmp" ] || src="$fallback_cover"
	rm -f -- "$cover_dir"/cc-cover-*.png "$cover_dir"/cc-tilecover-*.png
	magick "${src}[0]" -resize '548x354^' -gravity center -extent 548x354 -fill black -colorize 45% "$cover" 2>/dev/null ||
		cover="$fallback_cover"
	rm -f -- "$tmp"
}

# Fond d'écran actuel au format de la tuile, assombri comme les pochettes.
# Définit $cover ; échoue si awww ne donne pas d'image lisible.
cc_wallpaper() {
	local wall key
	wall="$(timeout 0.5s awww query 2>/dev/null | sed -n 's/.*image: //p' | head -n 1)"
	[ -r "$wall" ] || return 1
	key="$(printf '%s:%s' "$wall" "$(stat -c '%Y:%s' "$wall")" | md5sum)"
	cover="$cover_dir/cc-wallcover-548-${key%% *}.png"
	[ -s "$cover" ] && return 0
	mkdir -p "$cover_dir"
	rm -f -- "$cover_dir"/cc-wallcover-*.png
	magick "${wall}[0]" -resize '548x354^' -gravity center -extent 548x354 -fill black -colorize 45% "$cover" 2>/dev/null
}

is_sink_muted() {
	wpctl get-volume @DEFAULT_AUDIO_SINK@ 2>/dev/null | grep -q '\[MUTED\]'
}

theme_color() {
	local c
	c="$(sed -n "s/^[[:space:]]*$1:[[:space:]]*\([^;]*\);.*/\1/p" "$colors_file" 2>/dev/null | head -n1)"
	[[ $c == \#* || $c == rgb* ]] || c="$2"
	printf '%s' "$c"
}

# $1 = lecteur ; dégradé à 101 couleurs, rempli selon l'avancement
cc_progress() {
	local pos="" len="" pct=0 i list="" on off
	if [ -n "$1" ]; then
		pos="$(timeout 0.5s playerctl -p "$1" position 2>/dev/null)"; pos="${pos%%[.,]*}"
		len="$(timeout 0.5s playerctl -p "$1" metadata mpris:length 2>/dev/null)"
	fi
	[[ $pos =~ ^[0-9]+$ && $len =~ ^[0-9]+$ ]] && (( len >= 1000000 )) && pct=$(( pos * 100000000 / len ))
	on="$(theme_color accent '#7c5cbf')"
	off="$(theme_color bg '#1e1e2e')"
	for (( i = 0; i <= 100; i++ )); do
		if (( i < pct )); then list+="${list:+, }$on"; else list+="${list:+, }$off"; fi
	done
	printf 'linear-gradient(to right, %s)' "$list"
}

# Icônes feather centrées dans une image au format du bouton (73x38) :
# le "str" d'un bouton rofi est figé, son image de fond ne l'est pas.
build_control_icons() {
	local name
	for name in play pause skip-back skip-forward; do
		printf '<svg xmlns="http://www.w3.org/2000/svg" width="116" height="86" viewBox="0 0 58 43">%s</svg>' \
			"$(svg_icon "$name" 19 11.5 20)" >"$cache_icons/cc-$name.svg"
	done
}

# Icône feather de 30px (même taille que la grille) : nom x y [taille]
svg_icon() {
	local data size="${4:-30}" fg
	fg="${5:-$(theme_color fg '#ffffff')}"
	data="$(sed "s/currentColor/$fg/g" "$src_icons/$1.svg" 2>/dev/null | base64 -w0)"
	printf '<image x="%s" y="%s" width="%s" height="%s" href="data:image/svg+xml;base64,%s"/>' "$2" "$3" "$size" "$size" "$data"
}

# x y taille texte(déjà échappé) [police] [graisse]
svg_text() {
	printf '<text x="%s" y="%s" text-anchor="middle" font-family="%s" font-weight="%s" font-size="%s" fill="%s">%s</text>' \
		"$1" "$2" "${5:-JetBrainsMono Nerd Font}" "${6:-bold}" "$3" "$(theme_color fg '#ffffff')" "$4"
}

# tile widget largeur hauteur contenu : pose l'image de fond du widget.
# Le nom du fichier suit le contenu, car rofi met les images en cache par chemin.
tile() {
	local svg key file
	svg="<svg xmlns=\"http://www.w3.org/2000/svg\" width=\"$(($2 * 2))\" height=\"$(($3 * 2))\" viewBox=\"0 0 $2 $3\">$4</svg>"
	key="$(printf '%s' "$svg" | md5sum)"
	file="$cache_icons/cc-tile-$1-${key%% *}.svg"
	if [ ! -s "$file" ]; then
		rm -f -- "$cache_icons/cc-tile-$1-"*.svg
		printf '%s' "$svg" >"$file"
	fi
	printf '\0theme\x1f%s { background-image: url("%s", width); }\n' "$1" "$file"
}

# Bannière cliquable de l'inputbar : dessine les infos en SVG dans le bouton
# (326x141 = zone entre l'avatar et le bouton power). Définit $banner_file.
banner_svg() {
	local svg key file u d o up
	xml_set "$1"; u="$XML"
	xml_set "$2"; d="$XML"
	xml_set "$3"; o="$XML"
	xml_set "$4"; up="$XML"
	svg="<svg xmlns=\"http://www.w3.org/2000/svg\" width=\"652\" height=\"282\" viewBox=\"0 0 326 141\">"
	svg+="<text x=\"2\" y=\"44\" font-family=\"The Last Shuriken\" font-size=\"21.33\" fill=\"#ffffff\">&#xEA00; ${u}</text>"
	svg+="<text x=\"2\" y=\"74\" font-family=\"JetBrainsMono Nerd Font\" font-weight=\"bold\" font-size=\"16\" fill=\"#ffffff\">${d}</text>"
	svg+="<text x=\"2\" y=\"97\" font-family=\"JetBrainsMono Nerd Font\" font-weight=\"bold\" font-size=\"16\" fill=\"#ffffff\">${o}</text>"
	svg+="<text x=\"2\" y=\"120\" font-family=\"JetBrainsMono Nerd Font\" font-weight=\"bold\" font-size=\"16\" fill=\"#ffffff\">${up}</text>"
	svg+="</svg>"
	key="$(printf '%s' "$svg" | md5sum)"
	file="$cache_icons/cc-banner-${key%% *}.svg"
	if [ ! -s "$file" ]; then
		rm -f -- "$cache_icons"/cc-banner-*.svg
		printf '%s' "$svg" >"$file"
	fi
	banner_file="$file"
}

# Actually stops the displayed player (mpv closes completely).
media_control() {
	local player
	player="$(now_playing "$(track_info)" target)"
	[ -n "$player" ] && timeout 1s playerctl -p "$player" "$1" >/dev/null 2>&1
	sleep 0.3
}

stop_media() {
	local player pid
	player="$(now_playing "$(track_info)" target)"
	if [ -n "$player" ]; then
		timeout 1s playerctl -p "$player" stop >/dev/null 2>&1
	else
		# mpv launched by media.sh but invisible to playerctl
		pid="$(cat "${XDG_RUNTIME_DIR:-/tmp}/rofi-media.mpv" 2>/dev/null)"
		[ -n "$pid" ] && [ "$(cat "/proc/$pid/comm" 2>/dev/null)" = mpv ] && kill "$pid"
	fi
	sleep 0.3
}

# Prochaine alarme activée -> next_alarm (nom, sinon heure), vide s'il n'y en a pas
cc_next_alarm() {
	local file="${XDG_STATE_HOME:-$HOME/.local/state}/rofi-clock/alarms"
	local time on days last name _ today now_hm dow off d mins best=999999
	next_alarm=""
	[ -r "$file" ] || return 0
	printf -v today '%(%F)T' -1
	printf -v now_hm '%(%H:%M)T' -1
	printf -v dow '%(%u)T' -1
	while IFS='|' read -r time on days last name _; do
		[[ $on == 1 && $time == [0-2][0-9]:[0-5][0-9] ]] || continue
		for off in {0..7}; do
			# aujourd'hui : seulement si l'heure n'est pas passée
			if (( off == 0 )); then
				[[ $time > $now_hm && $last != "$today" ]] || continue
			fi
			d=$(( (dow - 1 + off) % 7 + 1 ))
			[[ $days != w* || $days == *$d* ]] || continue
			mins=$(( off * 1440 + 10#${time%:*} * 60 + 10#${time#*:} ))
			(( mins < best )) && { best=$mins; next_alarm="${name:-$time}"; }
			break
		done
	done <"$file"
}

# Durée depuis le démarrage -> up_text : "45 min", "2h 15 min", "2 jours 3h 15 min"
cc_uptime() {
	local secs=0 days hours mins
	read -r secs _ </proc/uptime
	secs=${secs%.*}
	days=$(( secs / 86400 ))
	hours=$(( secs % 86400 / 3600 ))
	mins=$(( secs % 3600 / 60 ))
	up_text=""
	if (( days > 0 )); then
		if (( days == 1 )); then tvar up_text "%s day" "$days"
		else tvar up_text "%s days" "$days"; fi
	fi
	(( hours > 0 )) && up_text+="${up_text:+ }${hours}h"
	if (( mins > 0 )) || [ -z "$up_text" ]; then
		local min_str
		tvar min_str "%s min" "$mins"
		up_text+="${up_text:+ }$min_str"
	fi
}

print_menu() {
	local label message_text account_name user_name host_name desktop_name os_name dnd_state power_profile profile_icon recording=0 airplane_on=0 volume_muted=0 active_idx=() urgent_idx=() on=() i active="" entry name svg bluetooth_powered status_dir pid wifi_state caffeine_state recorder_state player_state brightness_state clock_state track_data track_line now line
	[ -d "$cache_icons" ] || mkdir -p "$cache_icons" 2>/dev/null || true
	static_info_load
	account_name="$static_account"
	user_name="$static_user"
	host_name="$static_host"
	desktop_name="$static_desktop"
	os_name="$static_os"
	local up_text up_label
	cc_uptime
	tvar up_label "Up : %s" "$up_text"
	banner_svg "$user_name" "$desktop_name" "$os_name" "$up_label"
	if [ "$ROFI_LANG" = en ]; then
		LC_TIME=C printf -v now '%(%I:%M %p ~ %a %d %B)T' -1
	else
		local dow day_num mon now_hm
		LC_TIME=C printf -v now_hm '%(%H:%M)T' -1
		LC_TIME=C printf -v dow '%(%a)T' -1
		LC_TIME=C printf -v day_num '%(%d)T' -1
		LC_TIME=C printf -v mon '%(%B)T' -1
		printf -v now '%s ~ %s %s %s' "$now_hm" "$(t "$dow")" "$((10#$day_num))" "$(t "$mon")"
	fi
	tvar message_text "%s" "$now"

	status_dir="${XDG_RUNTIME_DIR:-/tmp}/rofi-cc-status-$UID"
	if ! mkdir -p "$status_dir"; then
		printf 'control-center: could not create temporary status directory\n' >&2
		return 1
	fi
	local status_pids=()
	track_info >"$status_dir/track" & status_pids+=("$!")
	# tic d'une seconde : seul le média est relu, le reste vient du dernier passage
	if [ "${tick:-0}" = 0 ]; then
	timeout 0.5s nmcli radio wifi >"$status_dir/wifi" 2>/dev/null & status_pids+=("$!")
	LC_ALL=C timeout 0.5s nmcli -t -f active,ssid dev wifi list --rescan no >"$status_dir/ssid" 2>/dev/null & status_pids+=("$!")
	timeout 0.5s "$scripts_dir/caffeine.sh" status >"$status_dir/caffeine" 2>/dev/null & status_pids+=("$!")
	power_profile_get >"$status_dir/power-profile" & status_pids+=("$!")
	timeout 0.5s bluetoothctl show >"$status_dir/bluetooth" 2>/dev/null & status_pids+=("$!")
	timeout 0.5s "$scripts_dir/screen-recorder.sh" status >"$status_dir/recorder" 2>/dev/null & status_pids+=("$!")
	timeout 0.5s playerctl -a status >"$status_dir/player" 2>/dev/null & status_pids+=("$!")
	# Fond du bouton lune : uniquement quand wlsunset tourne.
	{ pgrep -x wlsunset >/dev/null && echo on || echo off; } >"$status_dir/brightness" & status_pids+=("$!")
	timeout 0.5s "$scripts_dir/clock.sh" state >"$status_dir/clock" 2>/dev/null & status_pids+=("$!")
	LC_ALL=C timeout 0.5s rfkill -rno SOFT >"$status_dir/rfkill" 2>/dev/null & status_pids+=("$!")
	fi

	# Le mute clavier change hors de rofi : relu à chaque tic.
	if is_sink_muted; then echo 1; else echo 0; fi >"$status_dir/mute" & status_pids+=("$!")
	# DND change depuis le bouton ou une notification : relu à chaque tic.
	(timeout 0.5s swaync-client --get-dnd 2>/dev/null || echo off) >"$status_dir/dnd" &
	status_pids+=("$!")

	for pid in "${status_pids[@]}"; do
		wait "$pid" || true
	done
	wifi_state=$(<"$status_dir/wifi")
	caffeine_state=$(<"$status_dir/caffeine")
	power_profile=$(<"$status_dir/power-profile")
	bluetooth_powered=""
	while IFS= read -r line; do
		line="${line#"${line%%[![:space:]]*}"}"
		case "$line" in
			Powered:*) bluetooth_powered="${line#Powered: }"; break ;;
		esac
	done <"$status_dir/bluetooth" 2>/dev/null || true
	recorder_state=$(<"$status_dir/recorder")
	player_state=$(<"$status_dir/player")
	brightness_state=$(<"$status_dir/brightness")
	clock_state=$(<"$status_dir/clock")
	volume_muted=$(<"$status_dir/mute")
	dnd_state=$(<"$status_dir/dnd")
	rfkill_state=$(<"$status_dir/rfkill")
	track_data=$(<"$status_dir/track")
	if [ "$wifi_state" = "enabled" ]; then
		on+=(wifi)
	fi

	if [ "$caffeine_state" = "on" ]; then
		on+=(caffeine)
	fi

	profile_icon="battery-half.svg"
	case "$power_profile" in
		power-saver) profile_icon=feather.svg ;;
		balanced)    profile_icon=balanced.svg ;;
		performance) profile_icon=performance.svg ;;
		"")          printf 'control-center: could not read active power profile\n' >&2 ;;
		*)           printf 'control-center: unknown power profile: %s\n' "$power_profile" >&2 ;;
	esac

	on+=(powerprofile)	# the power profile tile is always highlighted

	if [ "$bluetooth_powered" = "yes" ]; then
		on+=(bluetooth)
	fi

	if [ "$recorder_state" = "recording" ]; then
		recording=1
		on+=(recorder)
	fi

	# Media tile lit while a media is running (playing or paused)
	track_line="$(now_playing "$track_data")"
	if [ -n "$track_line" ]; then
		on+=(media)
	fi

	if [ "$brightness_state" = "on" ]; then
		on+=(brightness)
	fi

	if [ "$clock_state" = "on" ]; then
		on+=(clock)
	fi

	case "$dnd_state" in
		true|on|1)   dnd_state=on; on+=(dnd) ;;
		false|off|0) dnd_state=off ;;
		*)           dnd_state=off ;;
	esac

	if ! grep -q '^unblocked$' <<<"$rfkill_state"; then
		airplane_on=1
		on+=(airplane)
	fi

	for i in "${!items[@]}"; do
		[[ " ${on[*]} " == *" ${items[i]%%:*} "* ]] && active_idx+=("$i")
		[[ ${items[i]%%:*} == volume && $volume_muted == 1 ]] && urgent_idx+=("$i")
	done

	if [ "${#active_idx[@]}" -gt 0 ]; then
		local __ifs="$IFS"; IFS=,
		active="${active_idx[*]}"
		IFS="$__ifs"
	fi

	if [ "$layout" = bento ]; then
		# L'heure passe dans la bannière, le message devient la tuile média
		local m_icon="" m_title m_artist="" name_on name_btn name_svg name_state player="" play_icon=play cover
		tvar m_title "No media playing :("
		if [ -n "$track_line" ]; then
			IFS=$'\x1f' read -r m_icon m_title m_artist <<<"$(now_playing "$track_data" full)"
			player="$(now_playing "$track_data" target)"
			[ "$m_icon" = "󰝚" ] && play_icon=pause
			(( ${#m_title} > 22 )) && m_title="${m_title:0:21}…"
			(( ${#m_artist} > 28 )) && m_artist="${m_artist:0:27}…"
			pango_set "$m_title"; m_title="$P"
			pango_set "$m_artist"; m_artist="$P"
		fi
		message_text="<span font_desc='JetBrainsMono Nerd Font Bold 13'>${m_title}</span>&#10;<span font_desc='JetBrainsMono Nerd Font 10'>${m_artist:- }</span>"
		# Sans média : le fond d'écran actuel. L'état est toujours envoyé, car
		# rofi garde le dernier thème reçu quand la lecture s'arrête.
		if [ -n "$player" ]; then
			cc_cover "$player"
			printf '\0theme\x1fmediabox { background-image: url("%s", width); }\n' "$cover"
			printf '\0theme\x1f%s\n' 'message { text-color: white; }'
		elif cc_wallpaper; then
			printf '\0theme\x1fmediabox { background-image: url("%s", width); }\n' "$cover"
			printf '\0theme\x1f%s\n' 'message { text-color: white; }'
		else
			printf '\0theme\x1f%s\n' 'mediabox { background-image: none; }'
			printf '\0theme\x1f%s\n' 'message { text-color: @fg; }'
		fi
		printf '\0theme\x1fprogressline { background-image: %s; }\n' "$(cc_progress "$player")"
		# bordure de sélection sur le dernier bouton utilisé (play au départ)
		local btn line_ssid ssid="" clock date_text
		# Sans média, seul le bouton média reste visible. Les deux états sont
		# envoyés, car rofi garde le dernier thème reçu.
		for btn in prev:skip-back play:"$play_icon" next:skip-forward; do
			if [ -n "$player" ]; then
				printf '\0theme\x1fbutton-%s { background-color: @bg; background-image: url("%s/cc-%s.svg", width); }\n' "${btn%%:*}" "$cache_icons" "${btn#*:}"
			else
				printf '\0theme\x1fbutton-%s { background-color: transparent; background-image: none; }\n' "${btn%%:*}"
			fi
		done

		# Wi-Fi : nom du réseau connecté, tronqué à 20 caractères
		while IFS= read -r line_ssid; do
			[[ $line_ssid == yes:* ]] && { ssid="${line_ssid#yes:}"; break; }
		done <"$status_dir/ssid"
		ssid="${ssid//\\:/:}"
		if [ "$wifi_state" != enabled ]; then tvar ssid "Wi-Fi off"
		elif [ -z "$ssid" ]; then tvar ssid "Not connected"
		fi
		(( ${#ssid} > 17 )) && ssid="${ssid:0:16}…"
		pango_set "$ssid"
		tile button-wifi 177 80 "$(svg_icon wifi 73.5 14)$(svg_text 88.5 65 13 "$P")"
		tile button-bluetooth 80 80 "$(svg_icon bluetooth 25 25)"
		tile button-caffeine 80 80 "$(svg_icon coffee 25 25)"

		if [ "$ROFI_LANG" = en ]; then
			LC_TIME=C printf -v clock '%(%I : %M %p)T' -1
			LC_TIME=C printf -v date_text '%(%a %d %B)T' -1
		else
			LC_TIME=C printf -v clock '%(%H : %M)T' -1
			LC_TIME=C printf -v dow '%(%a)T' -1
			LC_TIME=C printf -v day_num '%(%d)T' -1
			LC_TIME=C printf -v mon '%(%B)T' -1
			printf -v date_text '%s %s %s' "$(t "$dow")" "$((10#$day_num))" "$(t "$mon")"
		fi
		# Alarme activée : icône à gauche de l'heure et prochaine alarme dessous
		local next_alarm next_label
		cc_next_alarm
		if [ -n "$next_alarm" ]; then
			local clock_w=$(( ${#clock} * 32 * 45 / 100 ))
			local clock_x=$(( (274 - 34 - clock_w) / 2 ))
			(( ${#next_alarm} > 18 )) && next_alarm="${next_alarm:0:17}…"
			tvar next_label "Next alarm"
			pango_set "$next_label : $next_alarm"
			tile button-clock 274 80 "$(svg_text $(( clock_x + clock_w / 2 )) 43 32 "$clock" Anton normal)$(svg_icon alarm $(( clock_x + clock_w + 10 )) 19 24)$(svg_text 137 67 12 "$P")"
		else
			tile button-clock 274 80 "$(svg_text 137 52 34 "$clock" Anton normal)"
		fi
		# Date centrée (Anton : ~0,47em par caractère)
		local date_size=28
		(( ${#date_text} > 15 )) && date_size=25
		tile button-date 274 80 "$(svg_text 137 49 "$date_size" "$date_text" Anton normal)"

		# Boutons d'état : icône et couleur suivent l'état
		for btn in brightness:moon:brightness volume:volume-2:volume profile:"${profile_icon%.svg}":powerprofile airplane:airplane:airplane dnd:bell-off:dnd; do
			IFS=: read -r name_btn name_svg name_state <<<"$btn"
			name_on='@bg-alt'
			if [ "$name_btn" = volume ] && [ "$volume_muted" = 1 ]; then
				name_svg=volume-x
				name_on='@selected'
			elif [[ " ${on[*]} " == *" $name_state "* ]]; then
				name_on='@selected'
			fi
			tile "button-$name_btn" 80 80 "$(svg_icon "$name_svg" 25 25)"
			printf '\0theme\x1fbutton-%s { background-color: %s; }\n' "$name_btn" "$name_on"
		done
		for btn in wifi bluetooth caffeine clock:clock; do
			name_on='@bg-alt'
			[[ " ${on[*]} " == *" ${btn#*:} "* ]] && name_on='@selected'
			printf '\0theme\x1fbutton-%s { background-color: %s; }\n' "${btn%%:*}" "$name_on"
		done
	else
		[ -n "$track_line" ] && message_text+="&#10;<span font_desc='JetBrainsMono Nerd Font Bold 12'>${track_line}</span>"

		# Stop button: visible only when media is running.
		# (the "theme" header only changes colors; both states are specified
		# because what the script sends stays applied until the next change)
		if [ -n "$track_line" ]; then
			printf '\0theme\x1f%s\n' 'button-stop { background-color: @bg; text-color: @accent; }'
		else
			printf '\0theme\x1f%s\n' 'button-stop { background-color: transparent; text-color: transparent; }'
		fi
	fi
	local power_radius=100   # 18 = cercle, 10 = carré arrondi, 0 = carré
	tile button-power 44 44 "<rect x=\"4\" y=\"4\" width=\"36\" height=\"36\" rx=\"$power_radius\" fill=\"$(theme_color urgent '#ffb4ab')\"/>$(svg_icon power 13 13 18 '#000000')"
	printf '\0theme\x1fbutton-wallpaper { background-image: url("%s", both); }\n' "$banner_file"
	printf '\0message\x1f%s\n' "$message_text"
	printf '\0active\x1f%s\n' "$active"
	if [ "${#urgent_idx[@]}" -gt 0 ]; then
		local __ifs="$IFS"; IFS=,
		printf '\0urgent\x1f%s\n' "${urgent_idx[*]}"
		IFS="$__ifs"
	fi
	printf '\0keep-selection\x1ftrue\n'
	printf '\0no-custom\x1ftrue\n'
	printf '\0use-hot-keys\x1ftrue\n'

	for entry in "${items[@]}"; do
		name="${entry%%:*}"
		svg="${entry#*:}"
		[[ $name == powerprofile ]] && svg=$profile_icon
		[[ $name == recorder && $recording == 1 ]] && svg=video.svg
		[[ $name == volume && $volume_muted == 1 ]] && svg=volume-x.svg
		# Label shown in the tile; $1 remains the internal name.
		# tvar avoids forking a subshell per label.
		case "$name" in
			wifi)         tvar label "Wi-Fi" ;;
			caffeine)     tvar label "Caffeine" ;;
			calculator)   tvar label "Calculator" ;;
			translate)    tvar label "Translate" ;;
			bluetooth)    tvar label "Bluetooth" ;;
			media)        tvar label "Media" ;;
			calendar)     tvar label "Calendar" ;;
			monitor)      tvar label "Monitor" ;;
			volume)       tvar label "Volume" ;;
			colorpicker)  tvar label "Color Picker" ;;
			airplane)     tvar label "Airplane Mode" ;;
			wallhaven)    tvar label "Wallhaven" ;;
			dnd)          tvar label "DND Mode" ;;
			lens)         tvar label "Google Lens" ;;
			downloads)    tvar label "Downloads" ;;
			notifications) tvar label "Notifications" ;;
			brightness)   tvar label "Brightness" ;;
			ocr)          tvar label "OCR" ;;
			linksy)       tvar label "Phone Connect" ;;
			qrcode)       tvar label "QR Code" ;;
			powerprofile) tvar label "Power Profile" ;;
			recorder)     tvar label "Recorder" ;;
			sysmon)       tvar label "System Monitor" ;;
			clock)     tvar label "Clock" ;;
			*)            label="${name^}" ;;
		esac
		printf '%s\0icon\x1f%s/%s\x1fdisplay\x1f%s\n' "$name" "$cache_icons" "$svg" "$label"
	done
}

focus_file="${XDG_RUNTIME_DIR:-/tmp}/rofi-cc-status-$UID/focus"
set_focus() { printf '%s' "$1" >"$focus_file" 2>/dev/null; }

# Called by rofi
if [ -n "$ROFI_RETV" ]; then
	case "$ROFI_RETV" in
		1)  do_action "$1" ;;
		10) do_action avatar ;; 
		11) stop_media ;;
		12) do_action wifi ;;
		13) do_action bluetooth ;;
		14) set_focus prev; media_control previous ;;
		15) set_focus play; media_control play-pause ;;
		16) set_focus next; media_control next ;;
		17) do_action media ;;
		18) tick=1 ;;
		19) do_action caffeine ;;
		20) launch_powermenu ;;
		21) launch_applet "clock.sh" ;;
		22) do_action brightness ;;
		23) do_action volume ;;
		24) do_action powerprofile ;;
		25) do_action airplane ;;
		26) do_action dnd ;;
		27) do_action calendar ;;
		28) do_action wallpaper ;;
	esac
	print_menu
	exit 0
fi

# Toggle / switch: close this menu or another open rofi
src="${BASH_SOURCE[0]}"
[[ $src == /* ]] || src="$PWD/$src"
rofi_toggle '-show control-center'

build_icons
printf -v avatar_theme 'icon-userimage { background-image: url("%s/avatar.jpg", both); }' "$ROFI_AVATAR_DIR"
extra=()
if [ "$layout" = bento ]; then
	build_control_icons
	extra=(-theme-str "$(cat "$bento_theme")")
fi
rm -f -- "$focus_file"
extra+=(-kb-custom-9 F24)
# tic chaque seconde : progression, play/pause et état mute ($$ devient rofi après exec)
if command -v wtype >/dev/null; then
	( while sleep 1; [ "$(cat "/proc/$$/comm" 2>/dev/null)" = rofi ]; do
		wtype -k F24
	done ) >/dev/null 2>&1 &
fi
exec rofi -show control-center -modes "control-center:$src" \
	-show-icons -theme "$theme" \
	-theme-str "$avatar_theme" \
	"${extra[@]}" \
	-me-select-entry '' -me-accept-entry MousePrimary