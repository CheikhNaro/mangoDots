#!/usr/bin/env bash

## Rofi: Volume applet (script mode: window stays open, single click)
## Boutons : down, up, mute-speaker, mute-mic, output, settings

ROFI_CONFIG_DIR="${ROFI_CONFIG_DIR:-$HOME/.config/rofi}"
# shellcheck source=/dev/null
source "$ROFI_CONFIG_DIR/scripts/lib/settings.sh"

theme="$HOME/.config/rofi/modules/volume.rasi"
src_icons="$HOME/.config/rofi/assets/feather-icons"
cache_icons="${XDG_CACHE_HOME:-$HOME/.cache}/rofi/volume-icons"
colors_file="$HOME/.config/rofi/colors.rasi"
osd_client="$ROFI_OSD_CLIENT"
max=150
sink_default=@DEFAULT_AUDIO_SINK@
mic=@DEFAULT_AUDIO_SOURCE@

notify_msg() { command -v notify-send >/dev/null && notify-send -u low -t 1500 "$1"; }
pa() { LC_ALL=C.UTF-8 pactl "$@"; }

build_icons() {
	local fg cached svg
	fg="$(awk '/^[[:space:]]*fg:/ {gsub(/;/, "", $2); print $2}' "$colors_file" 2>/dev/null)"
	fg="${fg:-#ffffff}"
	mkdir -p "$cache_icons"
	cached="$(cat "$cache_icons/.color" 2>/dev/null)"
	for svg in volume-2 volume-1 volume-x mic mic-off headphones speaker settings; do
		if [ "$cached" != "$fg" ] || [ ! -f "$cache_icons/$svg.svg" ]; then
			sed "s/currentColor/$fg/g" "$src_icons/$svg.svg" > "$cache_icons/$svg.svg"
		fi
	done
	printf '%s' "$fg" > "$cache_icons/.color"
}

get_pct() {
	wpctl get-volume "$1" 2>/dev/null | LC_ALL=C awk '{printf "%d", $2 * 100 + 0.5}'
}

is_muted() { wpctl get-volume "$1" 2>/dev/null | grep -q '\[MUTED\]'; }

# Mute application streams: unlike output mute,
# it is taken into account by screen recorders
set_streams_mute() {	# $1 = 0 ou 1
	local id
	while read -r id _; do
		pa set-sink-input-mute "$id" "$1"
	done < <(pa list short sink-inputs)
}

toggle_speaker() {
	local target=1
	is_muted "$sink_default" && target=0	# state read before toggling
	set_streams_mute "$target"
	"$osd_client" --output-volume mute-toggle --max-volume "$max"
}

change_volume() {	# $1 = +5 ou -5
	local amount="$1"
	wpctl set-mute "$sink_default" 0
	set_streams_mute 0
	if (( $1 > 0 )); then
		amount="+$1"
	fi
	"$osd_client" --output-volume "$amount" --max-volume "$max"
}

# One line per output: sink|port|description
list_outputs() {
	pa -f json list sinks 2>/dev/null | jq -r '.[] | .name as $s |
		if (.ports | length) == 0 then [$s, "-", .description] | join("|")
		else .description as $card | .ports[] | select(.availability != "not available")
			| [$s, .name, (if $card == "(null)" or $card == null or $card == "" then .description
				else .description + " (" + $card + ")" end)] | join("|")
		end'
}

current_output() {	# active sink|port
	local sink port
	sink="$(pa get-default-sink)"
	port="$(pa -f json list sinks | jq -r --arg s "$sink" '.[] | select(.name == $s) | .active_port // "-"')"
	printf '%s|%s' "$sink" "$port"
}

set_output() {		# $1 = sink, $2 = port
	pa set-default-sink "$1"
	[ "$2" = "-" ] || pa set-sink-port "$1" "$2"
}

# Headphone button: switch to the next output
next_output() {
	local outs cur=0 now i sink port desc
	mapfile -t outs < <(list_outputs)
	(( ${#outs[@]} > 1 )) || { notify_msg "$(t "Only one available output")"; return; }
	now="$(current_output)"
	for i in "${!outs[@]}"; do
		[[ ${outs[i]} == "$now|"* ]] && cur=$i
	done
	IFS='|' read -r sink port desc <<<"${outs[(cur + 1) % ${#outs[@]}]}"
	set_output "$sink" "$port"
	notify_msg "$(t "Output: %s" "$desc")"
	"$osd_client" --custom-message "$(t "Output: %s" "$desc")" --custom-icon audio-speakers
}

do_action() {
	case "$1" in
		up)           change_volume 5 ;;
		down)         change_volume -5 ;;
		mute-speaker) toggle_speaker ;;
		mute-mic)     "$osd_client" --input-volume mute-toggle ;;
		output)       next_output ;;
		settings)     setsid -f pavucontrol >/dev/null 2>&1
		              exit 0 ;;
	esac >/dev/null
}

row() { printf '%s\0icon\x1f%s/%s.svg\n' "$1" "$cache_icons" "$2"; }

print_menu() {
	local micon=mic output_icon=speaker urgent="" active="" spk mic_txt active_output output_port
	spk="$(get_pct $sink_default)%"; mic_txt="$(get_pct $mic)%"
	if is_muted $sink_default; then spk="$(t "muted")"; urgent=2; fi
	if is_muted $mic; then mic_txt="$(t "muted")"; micon=mic-off; urgent="${urgent:+$urgent,}3"; fi
	active_output="$(current_output)"
	output_port="${active_output#*|}"
	case "${output_port,,}" in
		*headphone*|*headset*) output_icon=headphones ;;
	esac
	active=4

	printf '\0prompt\x1f%s\n' "$(t "Volume")"
	printf '\0message\x1f%s\n' "$(t "Output %s · Mic %s" "$spk" "$mic_txt")"
	printf '\0active\x1f%s\n' "$active"
	printf '\0urgent\x1f%s\n' "$urgent"
	printf '\0keep-selection\x1ftrue\n'
	printf '\0no-custom\x1ftrue\n'

	row down volume-1
	row up volume-2
	row mute-speaker volume-x
	row mute-mic "$micon"
	row output "$output_icon"
	row settings settings
}

# Called by rofi (initial display then each click)
if [ -n "$ROFI_RETV" ]; then
	[ "$ROFI_RETV" = 1 ] && do_action "$1"
	print_menu
	exit 0
fi

# Toggle / switch: close this menu or another open rofi
rofi_toggle '-show volume'

build_icons
exec rofi -show volume -modes "volume:$(readlink -f "$0")" \
	-show-icons -selected-row 0 -theme "$theme" \
	-me-select-entry '' -me-accept-entry MousePrimary