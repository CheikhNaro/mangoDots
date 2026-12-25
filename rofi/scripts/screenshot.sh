#!/usr/bin/env bash
## screenshot: rofi menu (region / window / screen + edit and temp toggles)
## Usage: screenshot.sh                        opens the menu
##        screenshot.sh region|window|screen   captures with the saved toggle
##        screenshot.sh --record               screen recording menu (again to stop)
## Dependencies: rofi, wtype, grim, slurp, jq, wl-copy, the editor set in ROFI_SCREENSHOT_EDITOR,
##               quickshell (only for the window picker, see window-picker.qml)

ROFI_CONFIG_DIR="${ROFI_CONFIG_DIR:-$HOME/.config/rofi}"
# shellcheck source=/dev/null
[[ -r $ROFI_CONFIG_DIR/scripts/lib/settings.sh ]] && source "$ROFI_CONFIG_DIR/scripts/lib/settings.sh"
declare -F t >/dev/null || t() { printf "$@"; }

self="$(readlink -f "$0")"
theme="$ROFI_CONFIG_DIR/modules/screenshot.rasi"
picker="$(dirname "$self")/window-picker.qml"
src_icons="$ROFI_CONFIG_DIR/assets/feather-icons"
cache_icons="${XDG_CACHE_HOME:-$HOME/.cache}/rofi/screenshot-icons"
colors_file="$ROFI_CONFIG_DIR/colors.rasi"
save_dir="${ROFI_SCREENSHOT_DIR:-$HOME/Images/Screenshots}"
mode_file="${XDG_STATE_HOME:-$HOME/.local/state}/rofi-screenshot.mode"   # edit | temp | empty
hover_file="${XDG_RUNTIME_DIR:-/tmp}/rofi-screenshot.hover"
editor="${ROFI_SCREENSHOT_EDITOR:-satty}"
delay=5 # seconds, when the clock button is on

notify() { notify-send -a screenshot "$@" 2>/dev/null || true; }
color() {
	local c
	c="$(sed -n "s/^[[:space:]]*$1:[[:space:]]*\([^;]*\);.*/\1/p" "$colors_file" 2>/dev/null | head -n1)"
	printf '%s' "${c:-$2}"
}
mode() { cat "$mode_file" 2>/dev/null; }

build_icons() {
	local fg svg
	fg="$(color fg '#ffffff')"
	mkdir -p "$cache_icons"
	for svg in crop windows monitor edit clipboard clock; do
		sed "s/currentColor/$fg/g" "$src_icons/$svg.svg" > "$cache_icons/$svg.svg"
	done
}

title() {
	case "$1" in
		region) t "Region" ;;
		window) t "Window" ;;
		screen) t "Screen" ;;
		edit)   t "Edit after taking a screenshot" ;;
		temp)   t "Copy to the clipboard only" ;;
		delay)  t "Start after %s seconds" "$delay" ;;
	esac
}

# SCREENSHOT_RECORD=1 (--record): same menu, but to choose what to record
recorder="$(dirname "$self")/screen-recorder.sh"
recording_mode() { [[ ${SCREENSHOT_RECORD:-} == 1 ]]; }

# Delay toggle: one state for screenshots, another for recordings
delay_file() {
	local name=rofi-screenshot
	recording_mode && name=rofi-screen-recorder
	printf '%s/%s.delay' "${XDG_STATE_HOME:-$HOME/.local/state}" "$name"
}
delay_on() { [[ -f $(delay_file) ]]; }

# Countdown; the notification expires before the capture so it is not in the picture
wait_delay() {
	delay_on || return 0
	notify -t $(( (delay - 1) * 1000 )) "$(t "Screenshot")" "$(t "Starting in %s seconds" "$delay")"
	sleep "$delay"
}

record() {	# $1 = region | window | screen
	local geom xy wh
	case "$1" in
		region)
			geom="$(select_region -f '%wx%h+%x+%y')" || return 0
			wait_delay
			"$recorder" start region "$geom" ;;
		window)
			geom="$(pick_window)"               # "X,Y WxH"
			[[ -n $geom ]] || return 0
			sleep 0.15
			xy="${geom% *}" wh="${geom#* }"
			wait_delay
			"$recorder" start region "$wh+${xy%,*}+${xy#*,}" ;;
		screen)
			local output
			output="$(focused_output)"
			wait_delay
			"$recorder" start screen "$output" ;;
	esac
}

# Region selection: the selected area stays clear, the rest is slightly dimmed
select_region() {	# extra slurp options as arguments
	slurp -d -b '#000000aa' -s '#00000000' -c "$(color accent '#ffb3b3')" -w 2 "$@"
}

row() { printf '%s\0icon\x1f%s/%s.svg\n' "$1" "$cache_icons" "$2"; }

print_menu() {	# $1 = highlighted button
	local active=""
	recording_mode || case "$(mode)" in edit) active=3 ;; temp) active=4 ;; esac
	local delay_row=5	# last button
	recording_mode && delay_row=3
	delay_on && active="${active:+$active,}$delay_row"
	local heading="Screenshot"
	recording_mode && heading="Screen Recorder"
	printf '\0prompt\x1f%s\n' "$(t "$heading")"
	printf '\0message\x1f%s\n' "$(title "${1:-region}")"
	printf '\0active\x1f%s\n' "$active"
	printf '\0keep-selection\x1ftrue\n'
	printf '\0no-custom\x1ftrue\n'
	printf '\0use-hot-keys\x1ftrue\n'
	row region crop
	row window windows
	row screen monitor
	if ! recording_mode; then	# no edit / temp toggles for videos
		row edit edit
		row temp clipboard
	fi
	row delay clock
}

# Visible windows as [{x,y,w,h}], bottom to top (same order as quickScreenShot)
list_windows() {
	if [[ -n ${MANGO_INSTANCE_SIGNATURE:-} || ${XDG_CURRENT_DESKTOP:-} == *mango* ]]; then
		mmsg get all-clients | jq -c '
			def layer: ([0, (if .is_maximized then 1 else 0 end), (if .is_floating then 2 else 0 end),
				(if .is_fullscreen then 3 else 0 end), (if .is_overlay then 4 else 0 end)] | max)
				+ (if ((.tags // []) | index(0)) != null then 10 else 0 end);
			[.clients[] | select(.is_visible)] | to_entries
			| sort_by([(.value | layer), (if .value.is_focused then 1 else 0 end), .key])
			| map(.value | {x, y, w: .width, h: .height})'
	else
		umbriel windows --json | jq -c '[.ok[] | select(.visible) | {x, y, w, h}]'
	fi
}

pick_window() {
	local result windows cursor
	command -v qs >/dev/null || { notify "Window capture" "quickshell (qs) not found"; return 1; }
	windows="$(list_windows)"
	[[ -n $windows && $windows != "[]" ]] || { notify "Window capture" "No window found"; return 1; }
	cursor="$(mmsg get cursorpos 2>/dev/null)"
	result="$(mktemp)"
	SHOT_WINDOWS="$windows" SHOT_CURSOR="$cursor" SHOT_RESULT="$result" \
		SHOT_ACCENT="$(color accent '#ffb3b3')" qs -p "$picker" >/dev/null 2>&1
	cat "$result"
	rm -f "$result"
}

focused_output() {
	local out
	out="$(mmsg get cursorpos 2>/dev/null | jq -r '.monitor // empty' 2>/dev/null)"
	[[ -n $out ]] || out="$(umbriel outputs --json 2>/dev/null | jq -r '.ok[] | select(.focused) | .name' 2>/dev/null)"
	printf '%s' "$out"
}

# Opens the captured image $1 in the chosen editor, which saves to $2
edit_image() {
	local raw="$1" out="$2" cmd
	case "$editor" in
		satty)
			GSK_RENDERER="${GSK_RENDERER:-gl}" satty --filename "$raw" --output-filename "$out" \
				--early-exit --copy-command "wl-copy --type image/png" ;;
		swappy) swappy -f "$raw" -o "$out" ;;
		*)	# custom command: %f = captured image, %o = file to save
			cmd="${editor//"%f"/$(printf '%q' "$raw")}"
			cmd="${cmd//"%o"/$(printf '%q' "$out")}"
			bash -c "$cmd" ;;
	esac
}

# "WxH+X+Y" of the focused monitor
focused_geometry() {
	local name
	name="$(focused_output)"
	if command -v mmsg >/dev/null && [[ ${XDG_CURRENT_DESKTOP:-} != *umbriel* ]]; then
		mmsg get all-monitors | jq -r --arg n "$name" '.monitors[] | select(.name == $n) | "\(.width)x\(.height)+\(.x)+\(.y)"'
	else
		umbriel outputs --json | jq -r --arg n "$name" '.ok[] | select(.name == $n)
			| "\(.logical_size.width)x\(.logical_size.height)+\(.position.x)+\(.position.y)"'
	fi
}

# flameshot cannot open an existing image: it captures and edits by itself
flameshot_capture() {	# $1 = region | window | screen
	local geom xy wh file args=()
	case "$1" in
		window)
			geom="$(pick_window)"               # "X,Y WxH"
			[[ -n $geom ]] || return 0
			sleep 0.15
			xy="${geom% *}" wh="${geom#* }"
			args=(--region "$wh+${xy%,*}+${xy#*,}") ;;
		screen)
			geom="$(focused_geometry)"
			[[ -n $geom ]] && args=(--region "$geom") ;;
	esac
	mkdir -p "$save_dir"
	file="$save_dir/screenshot-$(date +%Y-%m-%d_%H-%M-%S).png"
	wait_delay
	flameshot gui "${args[@]}" --path "$file"
	[[ -f $file ]] && wl-copy --type image/png < "$file"
}

capture() {	# $1 = region | window | screen
	local geom output target=() file raw
	if [[ $(mode) == edit ]]; then
		if ! command -v "${editor%% *}" >/dev/null; then
			notify "$(t "Screenshot")" "Editor not found: ${editor%% *}"
			return 1
		fi
		if [[ $editor == flameshot ]]; then flameshot_capture "$1"; return; fi
	fi
	case "$1" in
		region)
			geom="$(select_region)" || return 0
			target=(-g "$geom") ;;
		window)
			geom="$(pick_window)"
			[[ -n $geom ]] || return 0      # cancelled
			sleep 0.15                      # let the overlay disappear
			target=(-g "$geom") ;;
		screen)
			output="$(focused_output)"
			[[ -n $output ]] && target=(-o "$output") ;;
		*) return 1 ;;
	esac
	wait_delay

	if [[ $(mode) == temp ]]; then
		if grim -l 1 "${target[@]}" - | wl-copy --type image/png; then
			notify "$(t "Screenshot")" "$(t "Copied to clipboard")"
		fi
		return
	fi

	mkdir -p "$save_dir"
	file="$save_dir/screenshot-$(date +%Y-%m-%d_%H-%M-%S).png"
	if [[ $(mode) == edit ]]; then
		raw="$(mktemp --suffix=.png)"
		# -l 0: temporary file, no PNG compression (much faster to write and open)
		grim -l 0 "${target[@]}" "$raw" && edit_image "$raw" "$file"
		rm -f "$raw"
		[[ -f $file ]] && wl-copy --type image/png < "$file"
	elif grim -l 1 "${target[@]}" "$file"; then
		wl-copy --type image/png < "$file"
		notify -i "$file" "$(t "Screenshot")" "$file"
	else
		notify "$(t "Screenshot")" "grim failed"
	fi
}

# rofi calls this each time the selection changes: ask for a redraw of the title
if [[ ${1:-} == --hover ]]; then
	[[ "$(cat "$hover_file" 2>/dev/null)" == "${2:-}" ]] && exit 0
	printf '%s' "${2:-}" > "$hover_file"
	wtype -k F24
	exit 0
fi

if [[ -n ${ROFI_RETV:-} ]]; then
	if [[ $ROFI_RETV == 1 ]]; then
		case "${1:-}" in
			edit|temp)	# only one toggle at a time; click again to turn it off
				mkdir -p "$(dirname "$mode_file")"
				if [[ $(mode) == "$1" ]]; then : > "$mode_file"; else printf '%s' "$1" > "$mode_file"; fi ;;
			delay)
				mkdir -p "$(dirname "$(delay_file)")"
				if delay_on; then rm -f "$(delay_file)"; else : > "$(delay_file)"; fi ;;
			region|window|screen)
				env -u ROFI_RETV -u ROFI_INFO -u ROFI_DATA setsid -f bash "$self" --after-menu "$1" >/dev/null 2>&1
				exit 0 ;;	# no output: rofi closes
		esac
	fi
	print_menu "${1:-}"
	exit 0
fi

case ${1:-} in
	--after-menu)	# wait for the menu to be gone before capturing
		for _ in {1..30}; do pgrep -x rofi >/dev/null || break; sleep 0.05; done
		sleep 0.2
		if recording_mode; then record "$2"; else capture "$2"; fi
		exit ;;
	region|window|screen) capture "$1"; exit ;;
	--record)
		if [[ $("$recorder" status 2>/dev/null) == recording ]]; then
			exec "$recorder" stop
		fi
		export SCREENSHOT_RECORD=1 ;;
esac

# Toggle / switch: close this menu or another open rofi
rofi_toggle '-show screenshot'

build_icons
printf 'region' > "$hover_file"
recording_mode && theme="$ROFI_CONFIG_DIR/modules/screen-recorder.rasi"
exec rofi -show screenshot -modes "screenshot:$self" -show-icons -theme "$theme" \
	-hover-select -me-select-entry '' -me-accept-entry MousePrimary \
	-kb-custom-1 F24 -on-selection-changed "$self --hover {entry}"