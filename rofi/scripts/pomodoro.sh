#!/usr/bin/env bash
## pomodoro: timer with rofi menu (brightness.rasi style)
## Usage: pomodoro.sh            opens the menu
##        pomodoro.sh <minutes>  starts a pomodoro directly
##        pomodoro.sh stop       stops the running pomodoro
##        pomodoro.sh status     shows remaining time
##        pomodoro.sh state      prints on / off (used by the control-center)
## Dependencies: rofi, notify-send (optional: paplay or pw-play for sound)

set -uo pipefail

ROFI_CONFIG_DIR="${ROFI_CONFIG_DIR:-$HOME/.config/rofi}"
# shellcheck source=/dev/null
source "$ROFI_CONFIG_DIR/scripts/lib/settings.sh"

THEME="$HOME/.config/rofi/modules/pomodoro.rasi"

state_dir="${XDG_RUNTIME_DIR:-/tmp}/rofi-pomodoro"
pidfile="$state_dir/pid"
endfile="$state_dir/end"
durfile="$state_dir/duration"
sound="/usr/share/sounds/freedesktop/stereo/complete.oga"

notify() { command -v notify-send >/dev/null 2>&1 && notify-send -a pomodoro "$@"; return 0; }

fmt_label() { # stored label ("5 min" / "10 s") -> localized display label
    local l="$1"
    if [[ $l == *min ]]; then t "%s min" "${l%% *}"; else t "%s s" "${l% *}"; fi
}

play_sound() {
    [[ -r $sound ]] || return 0
    if command -v paplay >/dev/null 2>&1; then paplay "$sound"
    elif command -v pw-play >/dev/null 2>&1; then pw-play "$sound"
    fi
    return 0
}

# --- Background worker: waits for the end then notifies ------------------------
if [[ ${1:-} == __wait ]]; then
    secs=$2 label=$3
    mkdir -p "$state_dir"
    echo $$ > "$pidfile"
    sleep "$secs"
    rm -f "$pidfile" "$endfile" "$durfile"
    notify -u critical "$(t "Pomodoro finished")" "$(t "%s elapsed, take a break!" "$(fmt_label "$label")")"
    play_sound
    exit 0
fi

# --- Timer management ---------------------------------------------------------
is_running() {
    local pid end
    [[ -s $pidfile && -s $endfile ]] || return 1
    pid=$(<"$pidfile"); end=$(<"$endfile")
    kill -0 "$pid" 2>/dev/null && (( end > $(date +%s) ))
}

stop_timer() {
    local pid
    if [[ -s $pidfile ]]; then
        pid=$(<"$pidfile")
        # the worker leads its session (setsid): kill the whole group (including sleep)
        kill -- "-$pid" 2>/dev/null || kill "$pid" 2>/dev/null || true
    fi
    rm -f "$pidfile" "$endfile" "$durfile"
}

start_timer() {
    # $1: minutes ("5") or seconds ("10s")
    local secs label
    if [[ $1 == *s ]]; then
        secs=$((10#${1%s})); label="$secs s"
    else
        secs=$((10#$1 * 60)); label="$((10#$1)) min"
    fi
    stop_timer
    mkdir -p "$state_dir"
    echo $(( $(date +%s) + secs )) > "$endfile"
    echo "$label" > "$durfile"
    setsid -f bash "$(readlink -f "${BASH_SOURCE[0]}")" __wait "$secs" "$label" >/dev/null 2>&1 </dev/null
    for _ in {1..40}; do [[ -s $pidfile ]] && break; sleep 0.05; done
    notify -u low -t 3000 "$(t "Pomodoro started")" "$(fmt_label "$label")"
}

remaining_text() {
    local rem=$(( $(<"$endfile") - $(date +%s) ))
    (( rem < 0 )) && rem=0
    printf '%d:%02d' $((rem / 60)) $((rem % 60))
}

# --- Live view (script mode): refreshed every second while a timer runs -------
colors_file="$HOME/.config/rofi/colors.rasi"
self="$(readlink -f "${BASH_SOURCE[0]}")"
durations=(3 5 15 25 30 45)

# Extracts a valid number of minutes (1..999) from typed text ("50", "50m", "50 min")
parse_typed() {
    local v=${1//[[:space:]]/}
    v=${v,,}
    local unit=""
    case $v in
        *sec) v=${v%sec}; unit=s ;;
        *s)   v=${v%s}; unit=s ;;
        *)    v=${v%min}; v=${v%m} ;;
    esac
    [[ $v =~ ^[0-9]{1,3}$ ]] && (( 10#$v >= 1 )) && printf '%d%s' $((10#$v)) "$unit"
}

# literal color read from colors.rasi: theme_color name fallback
theme_color() {
    local c
    c="$(sed -n "s/^[[:space:]]*$1:[[:space:]]*\([^;]*\);.*/\1/p" "$colors_file" 2>/dev/null | head -n1)"
    [[ $c == \#* || $c == rgb* ]] || c="$2"
    printf '%s' "$c"
}

# gauge: 101 color stops side by side, the first ones filled according to %
progress_gradient() {
    local i list="" on off
    on="$(theme_color selected '#7c5cbf')"
    off="$(theme_color bg-alt '#313244')"
    for (( i = 0; i <= 100; i++ )); do
        if (( i < $1 )); then list+="${list:+, }$on"; else list+="${list:+, }$off"; fi
    done
    printf 'linear-gradient(to right, %s)' "$list"
}

print_live() {
    local label total rem pct left d
    is_running || return 0              # no output: rofi closes
    label=$(<"$durfile")                # "5 min" or "10 s"
    total=${label%% *}
    [[ $label == *min ]] && total=$((total * 60))
    rem=$(( $(<"$endfile") - $(date +%s) ))
    pct=$(( (total - rem) * 100 / total ))
    printf -v left '%d:%02d' $((rem / 60)) $((rem % 60))

    printf '\0use-hot-keys\x1ftrue\n'
    printf '\0keep-selection\x1ftrue\n'
    printf '\0keep-filter\x1f%s\n' "${1:-true}"    # false: clear the typed value
    printf '\0theme\x1fmessage { background-image: %s; }\n' "$(progress_gradient "$pct")"
    printf '\0prompt\x1f%s\n' "$(t "%s · %s left" "$(fmt_label "$label")" "$left")"
    printf '\0message\x1f \n'        # blank text: the message bar only shows the gauge
    for d in "${durations[@]}"; do printf '%s\0info\x1f%s\n' "$(t "%s min" "$d")" "$d"; done
}

# start rofi again in another process, once this one has closed
reopen_menu() {
    env -u ROFI_RETV -u ROFI_INFO -u ROFI_DATA -u ROFI_POMODORO_LIVE \
        setsid -f bash "$self" --menu >/dev/null 2>&1
}

if [[ ${ROFI_POMODORO_LIVE:-} == 1 && -n ${ROFI_RETV:-} ]]; then
    case $ROFI_RETV in
        1) start_timer "${ROFI_INFO:-${1%% *}}"; print_live false ;;      # click on a duration
        2)                                                  # typed value + Enter
            typed_min=$(parse_typed "${1:-}")
            [[ -n $typed_min ]] && start_timer "$typed_min"
            print_live false ;;
        10|11|12|13|14|15) start_timer "${durations[ROFI_RETV-10]}"; print_live false ;;
        17) stop_timer; notify -u low -t 2500 "$(t "Pomodoro")" "$(t "Stopped")"; reopen_menu ;;
        *) print_live ;;                                    # first call and tick
    esac
    exit 0
fi

case ${1:-} in
    --menu)     # reopened after Stop: wait for the previous window to close
        for _ in {1..20}; do pgrep -x rofi >/dev/null || break; sleep 0.1; done
        ROFI_FROM_CONTROL_CENTER=1
        ;;
    stop)
        if is_running; then stop_timer; notify -u low -t 2500 "$(t "Pomodoro")" "$(t "Stopped")"; fi
        exit 0
        ;;
    state)
        if is_running; then echo on; else echo off; fi
        exit 0
        ;;
    status)
        if is_running; then printf '%s\n' "$(t "In progress: %s (of %s)" "$(remaining_text)" "$(fmt_label "$(<"$durfile")")")"
        else printf '%s\n' "$(t "No pomodoro running")"; fi
        exit 0
        ;;
    '' ) ;;
    *)
        if [[ $1 =~ ^[0-9]+s?$ ]] && (( 10#${1%s} >= 1 )); then
            start_timer "$1"
            exit 0
        fi
        printf 'pomodoro: invalid argument: %s\n' "$1" >&2
        exit 1
        ;;
esac

# --- Menu ---------------------------------------------------------------------
meta=$(printf '%dmin ' $(seq 1 999); printf '%dsec ' $(seq 1 999))   # invisible search text (anti-filtering)

# Toggle / switch: close this menu or another open rofi
rofi_toggle 'pomodoro.rasi'

# Replaces this script with the live rofi window (gauge + countdown)
open_live() {
    # tick every second to move the gauge ($$ becomes rofi after exec)
    if command -v wtype >/dev/null 2>&1; then
        ( while sleep 1; [[ $(cat "/proc/$$/comm" 2>/dev/null) == rofi ]]; do
            wtype -k F24
        done ) >/dev/null 2>&1 &
    else
        notify "$(t "Pomodoro")" "$(t "Install wtype to animate the progress bar")"
    fi
    ROFI_POMODORO_LIVE=1 exec rofi -show pomodoro -modes "pomodoro:$self" -no-config -theme "$THEME" \
        -hover-select -me-select-entry '' -me-accept-entry MousePrimary \
        -kb-accept-entry 'Control+j,Control+m' -kb-accept-custom 'Return,KP_Enter' \
        -kb-custom-9 F24 \
        -theme-str 'inputbar { children: [ "textbox-prompt-colon", "prompt", "button-stop" ]; }' \
        -theme-str 'textbox { background-color: transparent; }'
}

msg=""
is_running && open_live

while true; do
    tvar title "Pomodoro"
    bar='"textbox-prompt-colon", "prompt"'
    mesg="$msg"

    # Buttons are listview rows (single line, 6 columns) -> hover-select.
    # -format 'i|f': index of the chosen row | text typed in the field.
    # Enter = kb-custom-7 (code 16) so typed text can take precedence over the filter.
    args=(-dmenu -no-config -theme "$THEME" -p "$title" -format 'i|f'
          -hover-select -me-select-entry '' -me-accept-entry MousePrimary
          -kb-accept-entry 'Control+j,Control+m' -kb-custom-7 'Return,KP_Enter')
    args+=(-theme-str "inputbar { children: [ $bar ]; }")
    args+=(-theme-str "entry { placeholder: \"$(t "e.g. 50 (min) or 10s")\"; }")
    [[ -n $mesg ]] && args+=(-mesg "$mesg")

    # Exit codes: 10..15 = Alt+1..6 (durations), 16 = Enter,
    # 0 = click on a duration / Go button / Ctrl+Enter, 1 = Esc
    # Each row carries an invisible "meta" containing every number 1..999:
    # whatever you type (50, 50m, 50 min), all buttons stay visible.
    out=$(for d in "${durations[@]}"; do printf '%s\0meta\x1f%s\n' "$(t "%s min" "$d")" "$meta"; done | rofi "${args[@]}")
    rc=$?
    idx=${out%%|*}
    typed=${out#*|}

    case $rc in
        10|11|12|13|14|15) min=${durations[rc-10]} ;;
        0|16)
            have_idx=0
            [[ $idx =~ ^[0-9]+$ ]] && (( idx < ${#durations[@]} )) && have_idx=1
            typed_min=$(parse_typed "$typed")
            if (( rc == 0 && have_idx )); then
                min=${durations[idx]}              # click on a button
            elif [[ -n $typed_min ]]; then
                min=$typed_min                     # typed value (Enter or Go)
            elif (( have_idx )) && [[ -z ${typed//[[:space:]]/} ]]; then
                min=${durations[idx]}              # Enter on the hovered button
            else
                msg="$(t "Invalid value: enter minutes (50) or seconds (10s), 1-999")"
                continue
            fi
            ;;
        *) exit 0 ;;
    esac

    start_timer "$min"
    open_live       # the menu stays open on the countdown
done