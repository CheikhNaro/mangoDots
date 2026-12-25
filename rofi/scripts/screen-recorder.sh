#!/usr/bin/env bash
# Standalone screen recording (gpu-screen-recorder), no external framework.
# Usage: screen-recorder.sh [toggle|start|stop|status]

ROFI_CONFIG_DIR="${ROFI_CONFIG_DIR:-$HOME/.config/rofi}"
# shellcheck source=/dev/null
source "$ROFI_CONFIG_DIR/scripts/lib/settings.sh"

runtime="${XDG_RUNTIME_DIR:-/tmp}/rofi-screen-recorder-${UID}"
pidfile="$runtime/pid"
outfile="$runtime/output"
logdir="${XDG_STATE_HOME:-$HOME/.local/state}/screen-recorder"
logfile="$logdir/gpu-screen-recorder.log"
outdir="$ROFI_RECORDING_DIR"
osd_client="$ROFI_OSD_CLIENT"

notify() {
	local osd_message="${1:-}"
	[[ $osd_message == "-u" ]] && osd_message="${2:-}"
	"$osd_client" --custom-message "$osd_message" --custom-icon media-record
	pgrep -x swaync >/dev/null 2>&1 || return 0
	command -v notify-send >/dev/null 2>&1 || return 0
	notify-send -a "$(t "Screen Recording")" "$@" >/dev/null 2>&1 || true
}

# End notification with button: notify-send waits for the click.
notify_saved() {
	local out="$1" action
	"$osd_client" --custom-message "$(t "Recording saved")" --custom-icon media-record
	pgrep -x swaync >/dev/null 2>&1 || return 0
	command -v notify-send >/dev/null 2>&1 || return 0
	action="$(notify-send -a "$(t "Screen Recorder")" -A "open=$(t "Open folder")" \
		"$(t "Screen Recording Saved")" "$out" 2>/dev/null)" || return 0
	if [ "$action" = open ]; then
		xdg-open "$(dirname "$out")" >/dev/null 2>&1 &
	fi
}

active_pid() {
	[ -s "$pidfile" ] || return 1
	local pid
	pid="$(cat "$pidfile" 2>/dev/null)"
	[[ "$pid" =~ ^[0-9]+$ ]] && kill -0 "$pid" 2>/dev/null || return 1
	printf '%s' "$pid"
}

focused_monitor() {
	local monitor
	monitor="$(mmsg get last_open_surface 2>/dev/null | jq -r '.monitor // empty' 2>/dev/null)"
	[ -n "$monitor" ] || monitor="$(mmsg get cursorpos 2>/dev/null | jq -r '.monitor // empty' 2>/dev/null)"
	[ -n "$monitor" ] || monitor="$(mmsg get focusing-client 2>/dev/null | jq -r '.monitor // empty' 2>/dev/null)"
	[ -n "$monitor" ] || monitor="$(gpu-screen-recorder --list-monitors 2>/dev/null | head -n1 | cut -d'|' -f1)"
	printf '%s' "$monitor"
}

# Darkens everything around the recorded region. Sets $overlay_pid.
start_overlay() {
	overlay_pid=""
	local qml bin accent
	qml="$(dirname "$(readlink -f "$0")")/record-overlay.qml"
	bin="$(command -v quickshell || command -v qs)" || return 0
	[ -f "$qml" ] || return 0
	accent="$(awk '/^[[:space:]]*accent:/ {gsub(/;/, "", $2); print $2; exit}' "$ROFI_CONFIG_DIR/colors.rasi" 2>/dev/null)"
	REC_REGION="$1" REC_ACCENT="$accent" "$bin" -p "$qml" >>"$logfile" 2>&1 &
	overlay_pid=$!
}

start_recording() {
	active_pid >/dev/null && return 0
	local target="${1:-screen}" geom="${2:-}"
	if ! command -v gpu-screen-recorder >/dev/null 2>&1; then
		notify -u critical "$(t "Recording failed")" "$(t "gpu-screen-recorder not found")"
		return 1
	fi
	local window
	if [ "$target" = "region" ]; then
		if [[ ! "$geom" =~ ^[0-9]+x[0-9]+\+[0-9]+\+[0-9]+$ ]]; then
			notify -u critical "$(t "Recording failed")" "$(t "Invalid capture area: %s" "$geom")"
			return 1
		fi
		window="region"
	else
		window="${2:-$(focused_monitor)}"
	fi
	if [ -z "$window" ]; then
		notify -u critical "$(t "Screen recording failed")" "$(t "Unable to detect the active screen")"
		return 1
	fi
	mkdir -p "$outdir" "$runtime" "$logdir"
	local out="$outdir/recording_$(date +%Y%m%d_%H%M%S).mp4"
	printf '=== gpu-screen-recorder recording %s ===\n' "$(date '+%Y-%m-%d %H:%M:%S')" > "$logfile"
	rm -f "$pidfile" "$outfile"
	if [ "$window" = "region" ]; then
		setsid -f "$0" _run region "$out" "$geom" >/dev/null 2>&1 </dev/null
	else
		setsid -f "$0" _run "$window" "$out" >/dev/null 2>&1 </dev/null
	fi
	local _
	for _ in $(seq 1 40); do
		[ -s "$pidfile" ] && break
		sleep 0.05
	done
	notify "$(t "Recording in progress ...")"
}

stop_recording() {
	local pid out
	pid="$(active_pid)" || return 0
	out="$(cat "$outfile" 2>/dev/null)"
	kill -INT "$pid" 2>/dev/null || true
	rm -f "$pidfile" "$outfile"
	setsid -f "$0" _kill "$pid" >/dev/null 2>&1 </dev/null
}

run_recorder() {
	local window="$1" out="$2" region="${3:-}" child rc
	mkdir -p "$runtime" "$logdir"
	local extra=()
	[ -n "$region" ] && extra=(-region "$region")
	gpu-screen-recorder -w "$window" "${extra[@]}" -fm vfr -f 60 -k h264 \
		-ac opus -a default_output -bm qp -ffmpeg-video-opts qp=25 \
		-cursor yes -cr full -v no -o "$out" >>"$logfile" 2>&1 &
	child=$!
	printf '%s' "$child" >"$pidfile.tmp" && mv -f "$pidfile.tmp" "$pidfile"
	printf '%s' "$out" >"$outfile.tmp" && mv -f "$outfile.tmp" "$outfile"
	local overlay_pid=""
	[ -n "$region" ] && start_overlay "$region"
	wait "$child" 2>/dev/null
	rc=$?
	[ -n "$overlay_pid" ] && kill "$overlay_pid" 2>/dev/null
	sleep 0.3
	[ "$(cat "$pidfile" 2>/dev/null)" = "$child" ] && rm -f "$pidfile" "$outfile"
	if [ -s "$out" ]; then
		notify_saved "$out"
	else
		notify -u critical "$(t "Recording failed")" "$(t "gpu-screen-recorder closed without saving (code %s)." "$rc")"
	fi
}

case "${1:-toggle}" in
	_run)    run_recorder "$2" "$3" "${4:-}" ;;
	_kill)   sleep 3; kill -0 "$2" 2>/dev/null && kill -KILL "$2" 2>/dev/null || true ;;
	start)   start_recording "$2" "$3" ;;
	stop)    stop_recording ;;
	toggle)  if active_pid >/dev/null; then stop_recording; else start_recording; fi ;;
	status)  if active_pid >/dev/null; then echo recording; else echo idle; fi ;;
	*)       echo "Usage: ${0##*/} [toggle|start|stop|status]" >&2; exit 2 ;;
esac