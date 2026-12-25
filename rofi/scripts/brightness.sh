#!/usr/bin/env bash

## Rofi: brightness and night mode (brightnessctl, wlsunset)

ROFI_CONFIG_DIR="${ROFI_CONFIG_DIR:-$HOME/.config/rofi}"
# shellcheck source=/dev/null
source "$ROFI_CONFIG_DIR/scripts/lib/settings.sh"

theme="$HOME/.config/rofi/modules/brightness.rasi"
src_icons="$HOME/.config/rofi/assets/feather-icons"
cache_icons="${XDG_CACHE_HOME:-$HOME/.cache}/rofi/brightness-icons"
colors_file="$HOME/.config/rofi/colors.rasi"
osd_client="$ROFI_OSD_CLIENT"
runtime="${XDG_RUNTIME_DIR:-/tmp}/rofi-nightlight-${UID}"
tempfile="$runtime/temp"
lastfile="$runtime/last"
min_k=3500
max_k=6500
default_k=4000
step=500

build_icons() {
	local fg cached svg
	fg="$(awk '/^[[:space:]]*fg:/ {gsub(/;/, "", $2); print $2}' "$colors_file" 2>/dev/null)"
	fg="${fg:-#ffffff}"
	mkdir -p "$cache_icons"
	cached="$(cat "$cache_icons/.color" 2>/dev/null)"
	for svg in sunrise sunset moon temperature-up temperature-down rotate-cw; do
		if [ "$cached" != "$fg" ] || [ ! -f "$cache_icons/$svg.svg" ]; then
			sed "s/currentColor/$fg/g" "$src_icons/$svg.svg" > "$cache_icons/$svg.svg"
		fi
	done
	printf '%s' "$fg" > "$cache_icons/.color"
}

is_active() { pgrep -x wlsunset >/dev/null 2>&1; }

cur_temp() {
	local k
	if is_active; then
		k="$(cat "$tempfile" 2>/dev/null)"
	else
		k="$(cat "$lastfile" 2>/dev/null)"
	fi
	[[ $k =~ ^[0-9]+$ ]] || k=$default_k
	if (( k < min_k )); then k=$min_k; fi
	if (( k > max_k )); then k=$max_k; fi
	printf '%s' "$k"
}

stop_night() {
	pkill -x wlsunset >/dev/null 2>&1 || true
	rm -f "$tempfile"
}

set_temp() {
	local k="$1"
	if (( k > max_k )); then k=$max_k; fi
	if (( k < min_k )); then k=$min_k; fi
	mkdir -p "$runtime"
	printf '%s' "$k" > "$lastfile"
	if is_active && [ "$(cat "$tempfile" 2>/dev/null)" = "$k" ]; then
		return
	fi
	pkill -x wlsunset >/dev/null 2>&1 || true
	local _
	for _ in $(seq 1 20); do
		is_active || break
		sleep 0.05
	done
	setsid -f wlsunset -t "$k" -T "$((k + 1))" >/dev/null 2>&1 </dev/null
	printf '%s' "$k" > "$tempfile"
}

adjust_temp() {
	local k
	k=$(( $(cur_temp) + $1 ))
	if (( k > max_k )); then k=$max_k; fi
	if (( k < min_k )); then k=$min_k; fi
	if is_active; then
		set_temp "$k"
	else
		mkdir -p "$runtime"
		printf '%s' "$k" > "$lastfile"
	fi
}

toggle_night() {
	if is_active; then
		stop_night
	else
		set_temp "$(cur_temp)"
	fi
}

show_temp_osd() {
	local message
	if is_active; then
		message="$(t "Night mode active · %s K" "$(cur_temp)")"
	else
		message="$(t "Night mode setting · %s K" "$(cur_temp)")"
	fi
	"$osd_client" --custom-message "$message" --custom-icon weather-clear-night
}

show_brightness_osd() {
	local pct prog
	pct="$(brightnessctl -m 2>/dev/null | awk -F, 'NF >= 4 {gsub(/%/, "", $4); print $4; exit}')"
	[[ $pct =~ ^[0-9]+$ ]] || return
	prog="$(awk -v p="$pct" 'BEGIN { printf "%.2f", p / 100 }')"
	"$osd_client" --custom-icon display-brightness --custom-progress "$prog" --custom-progress-text "${pct}%"
}

do_action() {
	case "$1" in
		brightness-up)
			brightnessctl set 5%+ >/dev/null
			show_brightness_osd ;;
		brightness-down)
			brightnessctl set 5%- >/dev/null
			show_brightness_osd ;;
		toggle-night)
			if is_active; then
				toggle_night
				"$osd_client" --custom-message "$(t "Night mode disabled")" --custom-icon weather-clear
			else
				toggle_night
				"$osd_client" --custom-message "$(t "Night mode enabled · %s K" "$(cur_temp)")" --custom-icon weather-clear-night
			fi ;;
		temperature-up)   adjust_temp "-$step"; show_temp_osd ;;
		temperature-down) adjust_temp "$step"; show_temp_osd ;;
		reset)
			brightnessctl set 100% >/dev/null
			stop_night
			"$osd_client" --custom-icon display-brightness --custom-progress 1.0 --custom-progress-text "100%" ;;
	esac
}

row() { printf '%s\0icon\x1f%s/%s.svg\n' "$1" "$cache_icons" "$2"; }

print_menu() {
	local prompt mesg active="" brightness_info
	if brightness_info="$(brightnessctl -m 2>/dev/null)"; then
		prompt="$(printf '%s\n' "$brightness_info" | awk -F, 'NF >= 4 {print $4; exit}')"
		if [[ ! $prompt =~ ^[0-9]+%$ ]]; then
			printf 'brightness: invalid brightnessctl output\n' >&2
			prompt="?"
		fi
	else
		printf 'brightness: could not read current level with brightnessctl\n' >&2
		prompt="?"
	fi

	if is_active; then
		mesg="$(t "Night mode on  ·  temperature %s K" "$(cur_temp)")"
		active=2
	else
		mesg="$(t "Night mode off  ·  setting %s K" "$(cur_temp)")"
	fi

	printf '\0prompt\x1f%s\n' "$prompt"
	printf '\0message\x1f%s\n' "$mesg"
	printf '\0active\x1f%s\n' "$active"
	printf '\0keep-selection\x1ftrue\n'
	printf '\0no-custom\x1ftrue\n'

	row brightness-up sunrise
	row brightness-down sunset
	row toggle-night moon
	row temperature-up temperature-up
	row temperature-down temperature-down
	row reset rotate-cw
}

if [ "${1:-}" = "status" ]; then
	if is_active; then echo "on"; else echo "off"; fi
	exit 0
fi

# Called by rofi (initial display then each click)
if [ -n "$ROFI_RETV" ]; then
	[ "$ROFI_RETV" = 1 ] && do_action "$1"
	print_menu
	exit 0
fi

# Toggle / switch: close this menu or another open rofi
rofi_toggle '-show brightness'

build_icons
exec rofi -show brightness -modes "brightness:$(readlink -f "$0")" \
    -hover-select \
	-show-icons -selected-row 1 -theme "$theme" \
	-me-select-entry '' -me-accept-entry MousePrimary
