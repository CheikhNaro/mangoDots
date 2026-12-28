#!/usr/bin/env bash
## Color Picker : iris --pick + rofi format selector + wl-copy + swaync

ROFI_CONFIG_DIR="${ROFI_CONFIG_DIR:-$HOME/.config/rofi}"
# shellcheck source=/dev/null
source "$ROFI_CONFIG_DIR/scripts/lib/settings.sh"

theme="$HOME/.config/rofi/modules/colorpicker.rasi"
history_file="${XDG_STATE_HOME:-$HOME/.local/state}/colorpicker/history"
history_max=20
history_label="󰋚  $(t "Recent colors")"

save_history() {
	mkdir -p "$(dirname "$history_file")"
	# newest first, no duplicates
	{ printf '%s\n' "$1"; grep -vxF -- "$1" "$history_file" 2>/dev/null; } |
		head -n "$history_max" >"$history_file.tmp" && mv -f "$history_file.tmp" "$history_file"
}

# Lists the saved colors with a swatch; prints the chosen HEX.
pick_from_history() {
	local row
	row="$(while read -r c; do
			printf '<span foreground="%s">██████</span>   %s\n' "$c" "$c"
		done <"$history_file" |
		rofi -dmenu -i -markup-rows -theme "$theme" -p "$(t "Recent colors")" \
			-mesg "$(t "Click a color to see its formats")" \
			-me-select-entry '' -me-accept-entry MousePrimary)" || return 1
	[[ $row =~ \#[[:xdigit:]]{6}$ ]] && printf '%s' "${BASH_REMATCH[0]}"
}

hex_to_formats() {
	local hex="${1#\#}"
	local r=$((16#${hex:0:2}))
	local g=$((16#${hex:2:2}))
	local b=$((16#${hex:4:2}))

	awk -v hex="#${hex^^}" -v r="$r" -v g="$g" -v b="$b" '
	function round(x) { return int(x + 0.5) }
	function abs(x)   { return x < 0 ? -x : x }
	BEGIN {
		rn = r / 255.0; gn = g / 255.0; bn = b / 255.0
		max = rn; if (gn > max) max = gn; if (bn > max) max = bn
		min = rn; if (gn < min) min = gn; if (bn < min) min = bn
		d = max - min

		if (d == 0) {
			h = 0
		} else if (max == rn) {
			h = 60.0 * ((gn - bn) / d)
			if (h < 0) h += 360.0
		} else if (max == gn) {
			h = 60.0 * ((bn - rn) / d + 2.0)
		} else {
			h = 60.0 * ((rn - gn) / d + 4.0)
		}

		l = (max + min) / 2.0
		shsl = (d == 0) ? 0.0 : d / (1.0 - abs(2.0 * l - 1.0))

		v = max
		shsv = (max == 0) ? 0.0 : d / max

		k = 1.0 - max
		if (k >= 1.0) {
			c = 0; m = 0; y = 0
		} else {
			c = (1.0 - rn - k) / (1.0 - k)
			m = (1.0 - gn - k) / (1.0 - k)
			y = (1.0 - bn - k) / (1.0 - k)
		}

		printf "HEX   · %s\n", hex
		printf "RGB   · rgb(%d, %d, %d)\n", r, g, b
		printf "RGBA  · rgba(%d, %d, %d, 1.0)\n", r, g, b
		printf "HSL   · hsl(%d, %d%%, %d%%)\n", round(h), round(shsl * 100), round(l * 100)
		printf "HSLA  · hsla(%d, %d%%, %d%%, 1.0)\n", round(h), round(shsl * 100), round(l * 100)
		printf "HSV   · hsv(%d, %d%%, %d%%)\n", round(h), round(shsv * 100), round(v * 100)
		printf "CMYK  · cmyk(%d%%, %d%%, %d%%, %d%%)\n", round(c * 100), round(m * 100), round(y * 100), round(k * 100)
	}'
}

freeze_pid=""

# Fige l'écran (control center compris) et attend que l'image soit en place.
freeze_screen() {
	command -v wayfreeze >/dev/null 2>&1 || {
		command -v notify-send >/dev/null 2>&1 && notify-send -u low "$(t "Command not found: %s" "wayfreeze")"
		return 0
	}
	local fifo="${XDG_RUNTIME_DIR:-/tmp}/colorpicker-freeze.$$"
	mkfifo "$fifo" || return 0
	exec 9<>"$fifo"
	wayfreeze --after-freeze-timeout 100 --after-freeze-cmd "echo > '$fifo'" >/dev/null 2>&1 9>&- &
	freeze_pid=$!
	read -r -t 2 -u 9 _
	exec 9>&-
	rm -f -- "$fifo"
}

unfreeze_screen() {
	[[ -n $freeze_pid ]] && kill "$freeze_pid" 2>/dev/null
	freeze_pid=""
}
trap unfreeze_screen EXIT

# Close the control center (or any other open rofi),
# otherwise the format menu cannot show up. The script itself continues.
rofi_gone() {
	local _
	for _ in {1..25}; do
		pgrep -x rofi >/dev/null 2>&1 || return 0
		sleep 0.02
	done
	return 1
}
close_rofi() {
	if pgrep -x rofi >/dev/null 2>&1; then
		pkill -x rofi
		rofi_gone || { pkill -KILL -x rofi; rofi_gone; }
	fi
}

# Toggle : si le menu du color picker est déjà ouvert, on le ferme.
if pgrep -f 'rofi .*colorpicker\.rasi' >/dev/null 2>&1; then
	close_rofi
	exit 0
fi

if [[ ${1:-} != history ]]; then
	# L'ordre compte : figer, puis fermer rofi (il reste visible dans
	# l'image figée et ne capte plus le clavier), puis choisir la couleur.
	freeze_screen
	[[ -n ${COLORPICKER_READY:-} ]] && : >"$COLORPICKER_READY"
	close_rofi
	picked="$(iris -z 2 -r 145 --pick --copy  2>/dev/null)" || exit 0
	unfreeze_screen
	[[ $picked =~ ^#[[:xdigit:]]{6}$ ]] || exit 1
	hex_upper="${picked^^}"
	save_history "$hex_upper"
fi
close_rofi

show_history() {
	if [[ ! -s $history_file ]]; then
		command -v notify-send >/dev/null 2>&1 && notify-send -u low "$(t "No color saved yet")"
		exit 0
	fi
	hex_upper="$(pick_from_history)" || exit 0
}

[[ ${1:-} == history ]] && show_history

while true; do
	choice="$( { hex_to_formats "$hex_upper"; printf '%s\n' "$history_label"; } |
		rofi -dmenu -i -theme "$theme" -theme-str 'listview { lines: 8; }' \
		-p "$hex_upper" \
		-mesg "$(t "Picked color: %s · Click a format to copy" "$hex_upper")" \
		-me-select-entry '' -me-accept-entry MousePrimary)" || exit 0
	[[ $choice == "$history_label" ]] || break
	show_history
done

[[ -n $choice ]] || exit 0
value="${choice#*· }"

printf '%s' "$value" | wl-copy
command -v notify-send >/dev/null 2>&1 && \
	notify-send -u low "$(t "Color code copied to the clipboard")" "$value"