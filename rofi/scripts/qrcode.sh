#!/usr/bin/env bash

## Rofi: QR code applet (script mode: window stays open, single click)
## Buttons: clipboard, text, wifi, history, scan, scan-clip
## Generation: qrencode  ·  Scan: slurp + grim + zbarimg  ·  Clipboard: wl-clipboard
##
## Hover: the menu message describes the button under the mouse (or keyboard).
##   rofi -on-selection-changed → "qrcode.sh hover <button>" → wtype sends F20
##   → rofi re-runs the script (kb-custom-19, ROFI_RETV=28) → new message.
##   Requires: rofi with -on-selection-changed, and wtype.
##
## Also usable from the command line / keyboard shortcut:
##   qrcode.sh clipboard | text | wifi | history | scan | scan-clip

ROFI_CONFIG_DIR="${ROFI_CONFIG_DIR:-$HOME/.config/rofi}"
# shellcheck source=/dev/null
source "$ROFI_CONFIG_DIR/scripts/lib/settings.sh"

theme="$HOME/.config/rofi/modules/qrcode.rasi"
input_theme="$HOME/.config/rofi/modules/qrcode-input.rasi"
view_theme="$HOME/.config/rofi/modules/qrcode-view.rasi"
src_icons="$HOME/.config/rofi/assets/feather-icons"
cache_icons="${XDG_CACHE_HOME:-$HOME/.cache}/rofi/qrcode-icons"
colors_file="$HOME/.config/rofi/colors.rasi"
hist_dir="${XDG_STATE_HOME:-$HOME/.local/state}/rofi/qrcode"
hist_max=20               # number of QRs kept in history
store_wifi_in_history=0   # 1 = also remember Wi-Fi QRs (password stored in plain text!)
qr_px=480                 # target size of the displayed QR (pixels)
hover_file="${XDG_RUNTIME_DIR:-/tmp}/rofi-qrcode-hover"   # last hovered button
hover_key="F20"           # key sent by wtype to ask the script to refresh the message
self="$(readlink -f "$0")"
tmp=""
QR_SIZE=$qr_px

# ───────────────────────── Utilities ─────────────────────────

pango_escape() {
	printf '%s' "$1" | sed -e 's/&/\&amp;/g' -e 's/</\&lt;/g' -e 's/>/\&gt;/g'
}

notify() {	# $1 = title, $2 = body
	command -v notify-send >/dev/null || return 0
	notify-send -a "$(t "QR code")" -t 4000 "$1" "$(pango_escape "$2")"
}

need() {
	local c
	for c in "$@"; do
		command -v "$c" >/dev/null 2>&1 || { notify "$(t "QR code")" "$(t "Missing command: %s" "$c")"; return 1; }
	done
}

trim() {
	local s="$1"
	s="${s#"${s%%[![:space:]]*}"}"
	s="${s%"${s##*[![:space:]]}"}"
	printf '%s' "$s"
}

oneline() {	# $1 = text, $2 = max length
	local s="${1//$'\n'/ }" n="${2:-60}"
	s="${s//$'\t'/ }"
	(( ${#s} > n )) && s="${s:0:n-1}…"
	printf '%s' "$s"
}

build_icons() {
	local fg cached svg
	fg="$(awk '/^[[:space:]]*fg:/ {gsub(/;/, "", $2); print $2}' "$colors_file" 2>/dev/null)"
	fg="${fg:-#ffffff}"
	mkdir -p "$cache_icons"
	cached="$(cat "$cache_icons/.color" 2>/dev/null)"
	for svg in clipboard type wifi clock crosshair image; do
		[ -f "$src_icons/$svg.svg" ] || { printf 'qrcode: missing icon: %s\n' "$src_icons/$svg.svg" >&2; continue; }
		if [ "$cached" != "$fg" ] || [ ! -f "$cache_icons/$svg.svg" ]; then
			sed "s/currentColor/$fg/g" "$src_icons/$svg.svg" > "$cache_icons/$svg.svg"
		fi
	done
	printf '%s' "$fg" > "$cache_icons/.color"
}

# ───────────────────────── QR generation ─────────────────────────

png_width() {	# width (px) of a PNG, read from the IHDR header
	od -An -tu1 -j16 -N4 "$1" | awk '{print $1*16777216 + $2*65536 + $3*256 + $4}'
}

# Generates the PNG with an integer number of pixels per module (crisp rendering, no
# resizing by rofi). Sets QR_SIZE = final size in pixels.
make_png() {	# $1 = text, $2 = output file
	local text="$1" out="$2" w scale lvl
	for lvl in M L; do
		printf '%s' "$text" | qrencode -o "$out" -t PNG -s 1 -m 4 -l "$lvl" 2>/dev/null || continue
		w="$(png_width "$out")"
		scale=$(( qr_px / w ))
		(( scale < 1 )) && scale=1
		printf '%s' "$text" | qrencode -o "$out" -t PNG -s "$scale" -m 4 -l "$lvl" 2>/dev/null || continue
		QR_SIZE=$(( w * scale ))
		return 0
	done
	return 1
}

save_png() {
	local dir file
	dir="$(xdg-user-dir DOWNLOAD 2>/dev/null)"		# Downloads / localized folder name
	[ -d "$dir" ] || dir="$HOME"
	file="$dir/qrcode-$(date +%Y%m%d-%H%M%S).png"
	cp -- "$1" "$file" && notify "$(t "QR code")" "$(t "Saved: %s" "$file")"
}

# Displays the PNG large in the center, in rofi.
# Ctrl+C = copy the image, Ctrl+S = save (Downloads), Esc / click = close.
# kb-secondary-copy ("Control+c" default in rofi) is disabled to free Ctrl+C.
view_png() {	# $1 = png, $2 = message (pango markup)
	local rc win=$(( QR_SIZE + 90 ))
	printf 'qr\0icon\x1f%s\n' "$1" | rofi -dmenu -show-icons -no-custom -p "$(t "QR code")" -mesg "$2" \
		-theme "$view_theme" \
		-theme-str "window { width: ${win}px; } element-icon { size: ${QR_SIZE}px; }" \
		-kb-secondary-copy "" -kb-custom-1 "Control+c" -kb-custom-2 "Control+s" \
		-me-select-entry '' -me-accept-entry MousePrimary >/dev/null
	rc=${PIPESTATUS[1]}
	case $rc in
		10) need wl-copy && wl-copy --type image/png <"$1" && notify "$(t "QR code")" "$(t "Image copied to the clipboard")" ;;
		11) save_png "$1" ;;
	esac
}

# ───────────────────────── History ─────────────────────────
# One file per QR: <sha1>.txt = 1st line: origin, then the content.
# Sorting is by modification time (regenerating a QR moves it up).

add_history() {	# $1 = content, $2 = origin
	local h
	h="$(printf '%s' "$1" | sha1sum | cut -d' ' -f1)"
	(
		umask 077
		mkdir -p "$hist_dir"
		printf '%s\n%s' "$2" "$1" >"$hist_dir/$h.txt"
		cd "$hist_dir" && ls -1t -- *.txt 2>/dev/null | tail -n +$((hist_max + 1)) | xargs -r rm -f --
	)
}

# Without "https://", a phone reads "www.…" as plain text.
normalize_url() {
	if [[ ${1,,} =~ ^www\.[^[:space:]/]+\.[^[:space:]]+$ ]]; then
		printf 'https://%s' "$1"
	else
		printf '%s' "$1"
	fi
}

# Displays the QR of some content.
show_qr() {	# $1 = content, $2 = origin, $3 = preview (default: content), $4 = "nohist" to skip history
	local text source="$2" preview png msg
	text="$(normalize_url "$1")"
	preview="${3-$text}"
	[ -n "$text" ] || { notify "$(t "QR code")" "$(t "Nothing to encode")"; return 1; }
	need qrencode rofi || return 1
	png="$tmp/qr.png"
	make_png "$text" "$png" || { notify "$(t "QR code")" "$(t "Unable to generate the QR code (text too long?)")"; return 1; }
	[ "$4" = nohist ] || add_history "$text" "$source"
	msg="<b>$(pango_escape "$source")</b>"$'\n'"$(pango_escape "$(oneline "$preview" 70)")"
	view_png "$png" "$msg"
}

# ───────────────────────── Commands: generation ─────────────────────────

cmd_clipboard() {
	local text
	need wl-paste || return 1
	text="$(trim "$(wl-paste --no-newline --type text 2>/dev/null)")"
	[ -n "$text" ] || { notify "$(t "QR code")" "$(t "The clipboard contains no text")"; return 1; }
	show_qr "$text" "$(t "Clipboard")"
}

cmd_text() {
	local text
	text="$(rofi -dmenu -p "$(t "Text / URL")" -mesg "$(t "Enter the text/URL then press Enter")" \
		-theme "$input_theme" </dev/null)" || return 0
	text="$(trim "$text")"
	[ -n "$text" ] || return 0
	show_qr "$text" "$(t "Free text")"
}

# Escaping for the WIFI: format  \ ; , : "
wifi_escape() { printf '%s' "$1" | sed 's/[\\;,:"]/\\&/g'; }

cmd_wifi() {
	local uuid ssid kmgmt psk="" hidden type payload hist=nohist
	need nmcli || return 1
	uuid="$(nmcli -t -f UUID,TYPE connection show --active 2>/dev/null | awk -F: '$2 == "802-11-wireless" {print $1; exit}')"
	[ -n "$uuid" ] || { notify "$(t "QR code")" "$(t "No active Wi-Fi connection")"; return 1; }
	ssid="$(nmcli -e no -g 802-11-wireless.ssid connection show "$uuid" 2>/dev/null)"
	kmgmt="$(nmcli -e no -g 802-11-wireless-security.key-mgmt connection show "$uuid" 2>/dev/null)"
	hidden="$(nmcli -e no -g 802-11-wireless.hidden connection show "$uuid" 2>/dev/null)"
	case "$kmgmt" in
		"")          type=nopass ;;
		wpa-psk|sae) type=WPA ;;	# WPA3 (SAE): phones negotiate from T:WPA
		none)        type=WEP ;;
		*)           notify "$(t "QR code")" "$(t "Enterprise network (%s): QR code not possible" "$kmgmt")"; return 1 ;;
	esac
	if [ "$type" = WEP ]; then
		psk="$(nmcli -s -e no -g 802-11-wireless-security.wep-key0 connection show "$uuid" 2>/dev/null)"
	elif [ "$type" = WPA ]; then
		psk="$(nmcli -s -e no -g 802-11-wireless-security.psk connection show "$uuid" 2>/dev/null)"
	fi
	if [ "$type" != nopass ] && { [ -z "$psk" ] || [ "$psk" = "<hidden>" ]; }; then
		notify "$(t "QR code")" "$(t "Password for %s unreadable (secret not stored or access denied)" "$ssid")"
		return 1
	fi
	payload="WIFI:T:$type;S:$(wifi_escape "$ssid");"
	[ "$type" != nopass ] && payload+="P:$(wifi_escape "$psk");"
	[ "$hidden" = yes ] && payload+="H:true;"
	payload+=";"
	(( store_wifi_in_history )) && hist=""
	# The preview never shows the password
	show_qr "$payload" "$(t "Wi-Fi")" "$ssid  ·  $type" "$hist"
}

cmd_history() {
	local files=() f src body rows="" idx n
	mapfile -t files < <(cd "$hist_dir" 2>/dev/null && ls -1t -- *.txt 2>/dev/null)
	n=${#files[@]}
	(( n )) || { notify "$(t "QR code")" "$(t "History empty")"; return 0; }
	for f in "${files[@]}"; do
		src="$(head -n1 "$hist_dir/$f")"
		body="$(tail -n +2 "$hist_dir/$f")"
		rows+="$(oneline "$src" 14)  ·  $(oneline "$body" 60)"$'\n'
	done
	rows+="$(t "Clear history")"
	idx="$(printf '%s' "$rows" | rofi -dmenu -i -no-custom -format i -p "$(t "History")" -theme "$input_theme")" || return 0
	[ -n "$idx" ] || return 0
	if (( idx == n )); then
		rm -f -- "$hist_dir"/*.txt
		notify "$(t "QR code")" "$(t "History cleared")"
		return 0
	fi
	f="${files[idx]}"
	show_qr "$(tail -n +2 "$hist_dir/$f")" "$(head -n1 "$hist_dir/$f")"
}

# ───────────────────────── Commands: scan ─────────────────────────

# Lit "WIFI:T:WPA;S:ssid;P:pass;H:true;;" → w_type, w_ssid, w_pass, w_hidden
parse_wifi() {
	local s="${1#WIFI:}" field="" ch key val esc=0 i
	w_type="" w_ssid="" w_pass="" w_hidden=""
	for (( i = 0; i < ${#s}; i++ )); do
		ch="${s:i:1}"
		if (( esc )); then
			field+="$ch"; esc=0
		elif [[ $ch == '\' ]]; then
			esc=1
		elif [[ $ch == ';' ]]; then
			key="${field%%:*}"; val="${field#*:}"
			case "$key" in
				T) w_type="$val" ;;
				S) w_ssid="$val" ;;
				P) w_pass="$val" ;;
				H) w_hidden="$val" ;;
			esac
			field=""
		else
			field+="$ch"
		fi
	done
}

scan_wifi() {	# $1 = WIFI:... string
	local opts choice
	parse_wifi "$1"
	[ -n "$w_ssid" ] || { notify "$(t "QR code · Wi-Fi")" "$(t "Unreadable Wi-Fi QR code")"; return 1; }
	opts=("$(t "Connect to %s" "$w_ssid")")
	[ -n "$w_pass" ] && opts+=("$(t "Copy password")")
	opts+=("$(t "Close")")
	choice="$(printf '%s\n' "${opts[@]}" | rofi -dmenu -no-custom -format i -p "$(t "Wi-Fi")" \
		-mesg "$(pango_escape "$(t "Detected network: %s · %s" "$w_ssid" "${w_type:-nopass}")")" \
		-theme "$input_theme")" || return 0
	[ -n "$choice" ] || return 0
	case "${opts[choice]}" in
		"$(t "Connect to %s" "$w_ssid")")
			need nmcli || return 1
			local args=(device wifi connect "$w_ssid")
			[ -n "$w_pass" ] && args+=(password "$w_pass")
			[ "${w_hidden,,}" = true ] && args+=(hidden yes)
			if nmcli "${args[@]}" >/dev/null 2>&1; then
				notify "$(t "QR code · Wi-Fi")" "$(t "Connected to %s" "$w_ssid")"
			else
				notify "$(t "QR code · Wi-Fi")" "$(t "Connection to %s failed" "$w_ssid")"
			fi ;;
		"$(t "Copy password")")
			printf '%s' "$w_pass" | wl-copy 2>/dev/null
			notify "$(t "QR code · Wi-Fi")" "$(t "Password copied")" ;;
	esac
}

# Decodes an image, copies the result, then acts based on the content.
handle_scan() {	# $1 = image
	local out
	out="$(zbarimg --quiet --raw -Sdisable -Sqrcode.enable "$1" 2>/dev/null)"
	[ -n "$out" ] || { notify "$(t "QR code")" "$(t "No QR code detected")"; return 1; }
	printf '%s' "$out" | wl-copy 2>/dev/null
	if [[ $out == WIFI:* ]]; then
		notify "$(t "QR code · Wi-Fi (copied)")" "$(oneline "${out%%P:*}" 120)"
		scan_wifi "$out"
	elif [[ ${out,,} =~ ^https?://[^[:space:]]+$ ]]; then
		notify "$(t "QR code · link copied, opening…")" "$out"
		setsid -f xdg-open "$out" >/dev/null 2>&1
	else
		notify "$(t "QR code · text copied")" "$(oneline "$out" 200)"
	fi
}

cmd_scan() {
	local geom
	need slurp grim zbarimg || return 1
	geom="$(slurp 2>/dev/null)" || return 0		# Esc = cancel
	[ -n "$geom" ] || return 0
	sleep 0.2					# let the slurp selection disappear before capture
	grim -g "$geom" "$tmp/scan.png" 2>/dev/null || { notify "$(t "QR code")" "$(t "Capture failed (grim)")"; return 1; }
	handle_scan "$tmp/scan.png"
}

cmd_scan_clip() {
	local mime
	need wl-paste zbarimg || return 1
	mime="$(wl-paste --list-types 2>/dev/null | grep -m1 '^image/')"
	[ -n "$mime" ] || { notify "$(t "QR code")" "$(t "No image in the clipboard")"; return 1; }
	wl-paste --type "$mime" >"$tmp/scan.png" 2>/dev/null
	handle_scan "$tmp/scan.png"
}

run_cmd() {
	tmp="$(mktemp -d "${XDG_RUNTIME_DIR:-/tmp}/rofi-qrcode.XXXXXX")" || return 1
	trap 'rm -rf -- "$tmp"' EXIT
	"cmd_${1//-/_}"
}

# ───────────────────────── Menu rofi (mode script) ─────────────────────────

do_action() {
	case "$1" in
		clipboard|text|wifi|history|scan|scan-clip)
			# Close the menu, then launch the action (which opens its own window)
			(sleep 0.1; env -u ROFI_RETV -u ROFI_FROM_CONTROL_CENTER "$self" "$1") >/dev/null 2>&1 &
			exit 0 ;;
	esac
}

row() { printf '%s\0icon\x1f%s/%s.svg\n' "$1" "$cache_icons" "$2"; }

clipboard_preview() {
	local clip
	clip="$(timeout 0.5s wl-paste --no-newline --type text 2>/dev/null | head -c 2000 | iconv -c -f UTF-8 -t UTF-8 | tr '\n\t' '  ' | tr -d '\000-\037')"
	clip="$(trim "$clip")"
	if [ -n "$clip" ]; then
		printf '"%s"' "$(oneline "$clip" 46)"
	else
		t "The clipboard has no text right now"
	fi
}

# Help message (2 lines, fixed height) for the hovered button
hint_markup() {	# $1 = button
	local title detail
	case "$1" in
		text)      title="$(t "Create a QR code from any text or URL")"
		           detail="$(t "Type it in the input field, then press Enter")" ;;
		wifi)      title="$(t "Share your Wi-Fi password with people")"
		           detail="$(t "Guests scan the code to join your current network")" ;;
		history)   title="$(t "Show your recent QR codes again")"
		           detail="$(t "Keeps the last %s codes, can be cleared" "$hist_max")" ;;
		scan)      title="$(t "Scan a QR code on your screen")"
		           detail="$(t "Select an area: links open, results are copied")" ;;
		scan-clip) title="$(t "Scan a QR code from an image in the clipboard")"
		           detail="$(t "Reads the screenshot or picture in the clipboard")" ;;
		*)         title="$(t "Generate a QR code from the clipboard")"
		           detail="$(clipboard_preview)" ;;
	esac
	printf '%s&#10;<small>%s</small>' "$title" "$(pango_escape "$detail")"
}

print_menu() {	# $1 = hovered button (default: clipboard)
	printf '\0prompt\x1f%s\n' "$(t "QR code")"
	if command -v wtype >/dev/null 2>&1; then
		printf '\0message\x1f%s\n' "$(hint_markup "$1")"
	else
		printf '\0message\x1f%s\n' "$(t "Clipboard: %s" "$(pango_escape "$(clipboard_preview)")")"
	fi
	printf '\0keep-selection\x1ftrue\n'
	printf '\0no-custom\x1ftrue\n'
	printf '\0use-hot-keys\x1ftrue\n'

	row clipboard clipboard
	row text type
	row wifi wifi
	row history clock
	row scan crosshair
	row scan-clip image
}

# Called by rofi on every selection change: $1 = hovered button.
# Save the button, then "type" F20 in rofi to re-run the script.
# Guard: if the button did not change (e.g. menu reload), do nothing.
cmd_hover() {
	local last
	[ -n "$1" ] || return 0
	last="$(cat "$hover_file" 2>/dev/null)"
	[ "$1" = "$last" ] && return 0
	printf '%s' "$1" >"$hover_file"
	command -v wtype >/dev/null 2>&1 || return 0
	wtype -k "$hover_key" >/dev/null 2>&1
}

main() {
	local hovered=""

	# Called by rofi (initial display, click, or F20 key = hover)
	if [ -n "$ROFI_RETV" ]; then
		case "$ROFI_RETV" in
			0)  printf '%s' clipboard >"$hover_file" ;;		# 1st selection = 1st button
			1)  do_action "$1" ;;
			28) hovered="$(cat "$hover_file" 2>/dev/null)" ;;	# kb-custom-19
		esac
		print_menu "$hovered"
		exit 0
	fi

	# Direct call: qrcode.sh <command>
	if [ -n "$1" ]; then
		case "$1" in
			clipboard|text|wifi|history|scan|scan-clip) run_cmd "$1"; exit $? ;;
			hover) cmd_hover "$2"; exit 0 ;;
			*) printf 'usage: %s [clipboard|text|wifi|history|scan|scan-clip]\n' "${0##*/}" >&2; exit 2 ;;
		esac
	fi

	# Toggle / switch: close this menu (or any QR dialog) or another open rofi
	rofi_toggle 'modules/qrcode'

	build_icons
	local hover_args=()
	if command -v wtype >/dev/null 2>&1; then
		hover_args=(-kb-custom-19 "$hover_key" -on-selection-changed "'$self' hover '{entry}'")
	fi
	exec rofi -show qrcode -modes "qrcode:$self" \
		-show-icons -selected-row 0 -theme "$theme" \
		"${hover_args[@]}" \
		-me-select-entry '' -me-accept-entry MousePrimary
}

[[ ${BASH_SOURCE[0]} == "$0" ]] && main "$@"