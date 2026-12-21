#!/usr/bin/env bash
set -euo pipefail

if ! monitor_data="$(mmsg get all-monitors 2>&1)"; then
	printf 'swayosd-focused: cannot read Mango monitors: %s\n' "$monitor_data" >&2
	exit 1
fi

if ! monitor="$(jq -er '[.monitors[] | select(.active == true) | .name][0] // empty' <<<"$monitor_data")"; then
	printf 'swayosd-focused: no active Mango monitor found\n' >&2
	exit 1
fi

if [ "${1:-}" = "--output-volume" ] && command -v pw-play >/dev/null 2>&1; then
	pw-play /usr/share/sounds/freedesktop/stereo/audio-volume-change.oga >/dev/null 2>&1 &
fi

exec swayosd-client --monitor "$monitor" "$@" >/dev/null
