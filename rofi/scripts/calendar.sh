#!/usr/bin/env bash
## Rofi calendar (script mode) + Google Calendar (vdirsyncer + khal)
## The window stays open: changing month, selecting a date and
## the day's events (bottom line) update live.
##
## Fast version:
##   - khal (Python, ~0.35 s per call) is no longer called on every action: events
##     for 3 months (previous / current / next) are cached in ~/.cache/rofi-calendar
##   - the cache is served instantly on open and refreshed in the background
##     (calendar changes appear on the next open)
##   - no more `date`, `awk` or `sed`: everything is computed in pure bash
##   - vdirsyncer only runs at most once every SYNC_INTERVAL seconds
##
## Requirement: khal must use ISO date format (dateformat = %Y-%m-%d), as before.

ROFI_CONFIG_DIR="${ROFI_CONFIG_DIR:-$HOME/.config/rofi}"
# shellcheck source=/dev/null
source "$ROFI_CONFIG_DIR/scripts/lib/settings.sh"

theme="$HOME/.config/rofi/modules/calendar.rasi"
colors_file="$HOME/.config/rofi/colors.rasi"
vdir_cfg="$HOME/.config/vdirsyncer/config"
cache_dir="${XDG_CACHE_HOME:-$HOME/.cache}/rofi-calendar"
SYNC_INTERVAL=300   # seconds between two Google Calendar syncs

months=("$(t "January")" "$(t "February")" "$(t "March")" "$(t "April")" "$(t "May")" "$(t "June")" "$(t "July")" "$(t "August")" "$(t "September")" "$(t "October")" "$(t "November")" "$(t "December")")
days=("$(t "Mon")" "$(t "Tue")" "$(t "Wed")" "$(t "Thu")" "$(t "Fri")" "$(t "Sat")" "$(t "Sun")")

# --- Pure bash helpers (no fork) -------------------------------------------

pango_escape() {
	local s=$1 amp='&amp;' lt='&lt;' gt='&gt;'
	s=${s//&/"$amp"}; s=${s//</"$lt"}; s=${s//>/"$gt"}
	REPLY=$s
}

# dim YEAR MONTH → _dim (number of days in the month)
dim() {
	case $2 in
		2) if (( ($1 % 4 == 0 && $1 % 100 != 0) || $1 % 400 == 0 )); then _dim=29; else _dim=28; fi ;;
		4|6|9|11) _dim=30 ;;
		*) _dim=31 ;;
	esac
}

# dow YEAR MONTH DAY → _dow (1 = Monday … 7 = Sunday)
dow() {
	local y=$1 m=$2 d=$3
	local -a t=(0 3 2 5 0 3 5 1 4 6 2 4)
	(( m < 3 )) && y=$((y - 1))
	_dow=$(( (y + y / 4 - y / 100 + y / 400 + t[m - 1] + d) % 7 ))
	(( _dow == 0 )) && _dow=7
}

# --- khal events cache -----------------------------------------------------
# A single khal query covers previous + current + next month.
# One file per month: lines "YYYY-MM-DD<TAB>event  ·  event"

load_window() {
	command -v khal >/dev/null 2>&1 || return 1
	local y=$1 m=$2 py pm ny nm start end raw line cur k d tmp
	local -A ev=()
	py=$y; pm=$((m - 1)); (( pm < 1 )) && { pm=12; py=$((y - 1)); }
	ny=$y; nm=$((m + 1)); (( nm > 12 )) && { nm=1; ny=$((y + 1)); }
	dim "$ny" "$nm"
	printf -v start '%04d-%02d-01' "$py" "$pm"
	printf -v end '%04d-%02d-%02d' "$ny" "$nm" "$_dim"

	# If khal fails, keep the old cache
	raw=$(khal list -df '@{date}' -f '{start-time} {title}' "$start" "$end" 2>/dev/null) || return 1

	cur=""
	while IFS= read -r line; do
		if [[ $line == @* ]]; then
			cur=${line#@}
			[[ $cur =~ ^[0-9]{4}-[0-9]{2}-[0-9]{2}$ ]] || cur=""
			continue
		fi
		line=${line#"${line%%[![:space:]]*}"}
		line=${line%"${line##*[![:space:]]}"}
		[[ -n $line && -n $cur ]] || continue
		# deduplication (same event present in several calendars)
		[[ "  ·  ${ev[$cur]:-}  ·  " == *"  ·  $line  ·  "* ]] && continue
		ev[$cur]+="${ev[$cur]:+  ·  }$line"
	done <<<"$raw"

	mkdir -p -- "$cache_dir"
	for k in "$(printf '%04d-%02d' "$py" "$pm")" "$(printf '%04d-%02d' "$y" "$m")" "$(printf '%04d-%02d' "$ny" "$nm")"; do
		tmp="$cache_dir/.$k.$$"
		for d in "${!ev[@]}"; do
			[[ $d == "$k"-* ]] && printf '%s\t%s\n' "$d" "${ev[$d]}"
		done >"$tmp"
		mv -f -- "$tmp" "$cache_dir/$k"
	done
}

# ---------------------------------------------------------------------------
# Called by rofi (script mode): initial display then on each selection
# ---------------------------------------------------------------------------
if [[ -n ${ROFI_RETV:-} ]]; then
	printf -v now '%(%Y %m %d)T' -1
	read -r now_y now_m now_d <<<"$now"
	now_m=$((10#$now_m)); now_d=$((10#$now_d))
	y=$now_y; m=$now_m
	printf -v sel '%04d-%02d-%02d' "$now_y" "$now_m" "$now_d"

	[[ -n ${ROFI_DATA:-} ]] && read -r y m sel <<<"$ROFI_DATA"

	case "$ROFI_RETV" in
		10) # ◀ (button or Alt+Left)
			if (( m == 1 )); then m=12; y=$((y - 1)); else m=$((m - 1)); fi ;;
		11) # ▶ (button or Alt+Right)
			if (( m == 12 )); then m=1; y=$((y + 1)); else m=$((m + 1)); fi ;;
		1) [[ ${ROFI_INFO:-} == d:* ]] && sel=${ROFI_INFO#d:} ;;
	esac

	printf -v mm '%02d' "$m"
	dow "$y" "$m" 1; first_dow=$_dow
	dim "$y" "$m"; nb_days=$_dim
	offset=$((first_dow - 1))
	# Always 6 weeks (42 cells) to keep a stable height
	cells=42

	# The selected date stays in the displayed month
	if [[ $sel != "$y-$mm-"* ]]; then
		if (( y == now_y && m == now_m )); then
			printf -v sel '%04d-%02d-%02d' "$now_y" "$now_m" "$now_d"
		else
			sel="$y-$mm-01"
		fi
	fi

	# Events of the month (from cache; khal only if the month is not cached)
	declare -A ev=()
	cf="$cache_dir/$y-$mm"
	[[ -f $cf ]] || load_window "$y" "$m"
	if [[ -f $cf ]]; then
		while IFS=$'\t' read -r d t; do ev[$d]=$t; done <"$cf"
	fi

	# Accent from colors.rasi (read without fork)
	accent="#ffffff"
	if [[ -r $colors_file ]]; then
		colors=$(<"$colors_file")
		[[ $colors =~ accent:[[:space:]]*(#[0-9a-fA-F]+) ]] && accent=${BASH_REMATCH[1]}
	fi

	# Days of the month with at least one event
	urgent_idx=()
	declare -a dates=()
	for ((d = 1; d <= nb_days; d++)); do
		printf -v dd '%s-%s-%02d' "$y" "$mm" "$d"
		dates[d]=$dd
		[[ -n ${ev[$dd]:-} ]] && urgent_idx+=($((7 + offset + d - 1)))
	done

	# Events of the selected day (bottom line)
	day_events=${ev[$sel]:-}
	[[ -z $day_events ]] && day_events="$(t "No events on this date")"
	pango_escape "$day_events"

	# Header options
	printf '\0markup-rows\x1ftrue\n'
	printf '\0keep-selection\x1ftrue\n'
	printf '\0no-custom\x1ftrue\n'
	printf '\0use-hot-keys\x1ftrue\n'
	printf '\0prompt\x1f%s %s\n' "${months[$((m - 1))]}" "$y"
	printf '\0data\x1f%s %s %s\n' "$y" "$m" "$sel"
	printf '\0message\x1f%s\n' "$REPLY"

	# Urgent highlight (days with events) / active (today)
	if (( ${#urgent_idx[@]} > 0 )); then
		printf -v urgent_list '%s,' "${urgent_idx[@]}"
		printf '\0urgent\x1f%s\n' "${urgent_list%,}"
	fi
	if (( y == now_y && m == now_m )); then
		printf '\0active\x1f%s\n' "$((7 + offset + now_d - 1))"
	fi

	# Weekday header line
	for d in "${days[@]}"; do
		printf '<span foreground="%s">%s</span>\0nonselectable\x1ftrue\n' "$accent" "$d"
	done

	# Day grid
	for ((c = 0; c < cells; c++)); do
		day=$((c - offset + 1))
		if (( day >= 1 && day <= nb_days )); then
			date=${dates[day]}
			label="$day"
			[[ $date == "$sel" ]] && label="<span underline=\"single\">$day</span>"
			printf '%s\0info\x1fd:%s\n' "$label" "$date"
		else
			printf ' \0nonselectable\x1ftrue\n'
		fi
	done
	exit 0
fi

# ---------------------------------------------------------------------------
# Launch (terminal, shortcut, control center)
# ---------------------------------------------------------------------------
# Toggle / switch: close this menu or another open rofi
rofi_toggle '-show calendar'

# Cache refresh + Google Calendar sync, in the background.
# The current cache is served as is (instant); it will be up to date on next open.
printf -v now '%(%Y %m %d %s)T' -1
read -r cy cm _ cs <<<"$now"
cm=$((10#$cm))
(
	mkdir -p -- "$cache_dir"
	# If the cache does not exist yet, script mode creates it (avoids a double khal call)
	[[ -f $cache_dir/$cy-$(printf '%02d' "$cm") ]] && load_window "$cy" "$cm"

	if command -v vdirsyncer >/dev/null 2>&1 && [[ -f $vdir_cfg ]] &&
		! grep -q "COLLE_ICI_TON_LIEN_SECRET" "$vdir_cfg"; then
		last=0
		[[ -r $cache_dir/last-sync ]] && last=$(<"$cache_dir/last-sync")
		if (( cs - last >= SYNC_INTERVAL )); then
			printf '%s\n' "$cs" >"$cache_dir/last-sync"
			vdirsyncer sync && load_window "$cy" "$cm"
		fi
	fi
) >/dev/null 2>&1 &

exec rofi -show calendar -modes "calendar:$(readlink -f "$0")" \
    -hover-select \
	-theme "$theme" -markup -no-custom \
	-kb-custom-1 "Alt+Left" -kb-custom-2 "Alt+Right" \
	-me-select-entry '' -me-accept-entry MousePrimary