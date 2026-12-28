#!/usr/bin/env bash
## clock: alarm, timer (pomodoro) and stopwatch in a single rofi window
## Usage: clock.sh             opens the window
##        clock.sh <minutes>   starts a timer ("25" or "10s")
##        clock.sh stop        stops the timer
##        clock.sh status      shows timer remaining time
##        clock.sh state       prints on / off (timer, for the control-center)
##        clock.sh daemon      alarm watcher (start it with your session)
## Dependencies: rofi >= 1.7.6, wtype, notify-send (optional: paplay or pw-play)

set -uo pipefail

ROFI_CONFIG_DIR="${ROFI_CONFIG_DIR:-$HOME/.config/rofi}"
# shellcheck source=/dev/null
source "$ROFI_CONFIG_DIR/scripts/lib/settings.sh"

THEME="$ROFI_CONFIG_DIR/modules/clock.rasi"
colors_file="$ROFI_CONFIG_DIR/colors.rasi"
src_icons="$ROFI_CONFIG_DIR/assets/feather-icons"
self="$(readlink -f "${BASH_SOURCE[0]}")"

run_dir="${XDG_RUNTIME_DIR:-/tmp}/rofi-clock"           # timer, stopwatch
data_dir="${XDG_STATE_HOME:-$HOME/.local/state}/rofi-clock"  # alarms (survive reboot)
mkdir -p "$run_dir" "$data_dir"
alarms="$data_dir/alarms"                               # HH:MM|on|daily|last_fired_day
sound="/usr/share/sounds/freedesktop/stereo/complete.oga"
durations=(3 5 15 25 30 45)

notify() { command -v notify-send >/dev/null 2>&1 && notify-send -a clock "$@"; return 0; }

play_sound() {
    local i
    [[ -r $sound ]] || return 0
    for (( i = 0; i < ${1:-1}; i++ )); do
        if command -v paplay >/dev/null 2>&1; then paplay "$sound"
        elif command -v pw-play >/dev/null 2>&1; then pw-play "$sound"
        fi
    done
    return 0
}

read_file() { [[ -s $1 ]] && cat "$1" || printf '%s' "${2:-}"; }

# ══ Timer ═════════════════════════════════════════════════════════════
timer_running() { [[ -s $run_dir/pid && -s $run_dir/end ]] && kill -0 "$(<"$run_dir/pid")" 2>/dev/null; }
timer_paused()  { [[ -s $run_dir/paused ]]; }

timer_left() {
    local r=0
    if timer_paused; then r=$(<"$run_dir/paused")
    elif timer_running; then r=$(( $(<"$run_dir/end") - $(date +%s) ))
    fi
    (( r < 0 )) && r=0
    echo "$r"
}

kill_worker() {
    local pid
    if [[ -s $run_dir/pid ]]; then
        pid=$(<"$run_dir/pid")
        # the worker leads its session (setsid): kill the whole group
        kill -- "-$pid" 2>/dev/null || kill "$pid" 2>/dev/null || true
    fi
    rm -f "$run_dir/pid" "$run_dir/end"
}

stop_timer() { kill_worker; rm -f "$run_dir/paused" "$run_dir/total"; }

run_worker() {   # $1: seconds
    local _
    kill_worker
    rm -f "$run_dir/paused"
    echo $(( $(date +%s) + $1 )) > "$run_dir/end"
    setsid -f bash "$self" __wait "$1" >/dev/null 2>&1 </dev/null
    for _ in {1..40}; do [[ -s $run_dir/pid ]] && break; sleep 0.05; done
}

start_timer() {  # "25" (minutes) or "10s"
    local secs
    if [[ $1 == *s ]]; then secs=$((10#${1%s})); else secs=$((10#$1 * 60)); fi
    stop_timer
    echo "$secs" > "$run_dir/total"
    run_worker "$secs"
}

pause_timer()  { local r; r=$(timer_left); kill_worker; echo "$r" > "$run_dir/paused"; }
resume_timer() { run_worker "$(timer_left)"; }
add_minute() {
    local r=$(( $(timer_left) + 60 ))
    echo $(( $(read_file "$run_dir/total" 0) + 60 )) > "$run_dir/total"
    if timer_paused; then echo "$r" > "$run_dir/paused"; else run_worker "$r"; fi
}

# Extracts 1..999 minutes or seconds from typed text ("50", "50m", "10s")
parse_duration() {
    local v=${1//[[:space:]]/} unit=""
    v=${v,,}
    case $v in
        *sec) v=${v%sec}; unit=s ;;
        *s)   v=${v%s}; unit=s ;;
        *)    v=${v%min}; v=${v%m} ;;
    esac
    [[ $v =~ ^[0-9]{1,3}$ ]] && (( 10#$v >= 1 )) && printf '%d%s' $((10#$v)) "$unit"
}

# ══ Alarms ════════════════════════════════════════════════════════════
with_lock() { ( flock 7; "$@" ) 7>"$data_dir/lock"; }

# "7:30", "07h30", "7h", with optional d / j / * suffix for every day
parse_alarm() {
    local v=${1//[[:space:]]/} daily=0 h m
    v=${v,,}
    case $v in *d|*j|*\*) daily=1; v=${v%?} ;; esac
    [[ $v =~ ^([0-9]{1,2})[:h]([0-9]{2})?$ ]] || return 1
    h=$((10#${BASH_REMATCH[1]})); m=$((10#${BASH_REMATCH[2]:-0}))
    (( h < 24 && m < 60 )) || return 1
    printf '%02d:%02d|%d' "$h" "$m" "$daily"
}

# today's date if the time is already past (avoids ringing right away)
skip_day() { [[ ! $1 > $(date +%H:%M) ]] && date +%F || echo -; }

day_keys=(Mon Tue Wed Thu Fri Sat Sun)
rings_today() { [[ $1 != w* || $1 == *"$(date +%u)"* ]]; }
days_label() {   # $1: champ jours -> "Lun Mer Ven"
    local i out=""
    for i in {1..7}; do
        [[ $1 == 1 || ($1 == w* && $1 == *$i*) ]] && out+="${out:+ }$(t "${day_keys[i-1]}")"
    done
    printf '%s' "$out"
}

# une ligne par alarme : HH:MM|on|jours|dernier_jour|nom|son
_add_alarm() {   # ancienne_heure HH:MM jours on son nom
    touch "$alarms"
    [[ -z $1 ]] || sed -i "/^$1|/d" "$alarms"
    sed -i "/^$2|/d" "$alarms"
    printf '%s|%s|%s|%s|%s|%s\n' "$2" "$4" "$3" "$(skip_day "$2")" "$6" "$5" >> "$alarms"
    sort -o "$alarms" "$alarms"
}
_set_all() {   # 1 = tout activer, 0 = tout désactiver
    local time on daily last name snd
    while IFS='|' read -r time on daily last name snd; do
        (( $1 )) && last=$(skip_day "$time")
        printf '%s|%s|%s|%s|%s|%s\n' "$time" "$1" "$daily" "$last" "$name" "$snd"
    done < "$alarms" > "$alarms.tmp"
    mv "$alarms.tmp" "$alarms"
}
_delete_alarm() { sed -i "/^$1|/d" "$alarms"; }

# ── sons : ceux du système + vos fichiers dans assets/sounds ──
sound_files() {
    local f d=/usr/share/sounds/freedesktop/stereo
    for f in "$sound" "$d/alarm-clock-elapsed.oga" "$d/bell.oga" "$d/phone-incoming-call.oga" \
             "$ROFI_CONFIG_DIR"/assets/sounds/*.{oga,ogg,wav,mp3,flac}; do
        [[ -r $f ]] && printf '%s\n' "$f"
    done
}
sound_name() { local n=${1:-$sound}; n=${n##*/}; printf '%s' "${n%.*}"; }
play_file() {   # $1: fichier, $2: répétitions, $3: durée max en s (0 = entier)
    local i f=${1:-$sound} limit=()
    # --foreground : le lecteur reste dans le même groupe, donc arrêtable
    (( ${3:-0} > 0 )) && limit=(timeout --foreground "$3")
    [[ -r $f ]] || f=$sound
    [[ -r $f ]] || return 0
    for (( i = 0; i < ${2:-1}; i++ )); do
        if command -v paplay >/dev/null 2>&1; then "${limit[@]}" paplay "$f"
        elif command -v pw-play >/dev/null 2>&1; then "${limit[@]}" pw-play "$f"
        fi
    done
}

stop_sound() {   # $1: fichier pid
    [[ -s $1 ]] || return 0
    kill -- "-$(<"$1")" 2>/dev/null
    rm -f "$1"
}
start_sound() {  # $1: fichier pid, $2: son, $3: répétitions, $4: durée max
    local _
    stop_sound "$1"
    setsid -f bash "$self" __play "$@" >/dev/null 2>&1 </dev/null
    for _ in {1..20}; do [[ -s $1 ]] && break; sleep 0.05; done
}
ring_file()     { printf '%s/ring-%s' "$run_dir" "${1/:/}"; }   # $1: HH:MM
stop_all_rings() { local f; for f in "$run_dir"/ring-*; do stop_sound "$f"; done; }
preview_file="$run_dir/preview"

_check_alarms() {    # prints "HH:MM|son|nom" for the alarms to ring now
    local time on daily last name snd now today diff
    [[ -s $alarms ]] || return 0
    today=$(date +%F); now=$(date +%s)
    while IFS='|' read -r time on daily last name snd; do
        diff=$(( now - $(date -d "$today $time" +%s) ))
        # 5 min tolerance: catches up after a short suspend
        if (( on && diff >= 0 && diff < 300 )) && [[ $last != "$today" ]] && rings_today "$daily"; then
            last=$today; [[ $daily != 0 ]] || on=0
            echo "$time|$snd|$name" >&3
        fi
        printf '%s|%s|%s|%s|%s|%s\n' "$time" "$on" "$daily" "$last" "$name" "$snd"
    done < "$alarms" > "$alarms.tmp"
    mv "$alarms.tmp" "$alarms"
}

# Notification d'alarme : Stop ou relance (notify-send attend le clic)
snooze_secs=300
snooze_file() { printf '%s/snooze-%s' "$run_dir" "${1/:/}"; }   # $1: HH:MM
ring_notify() {   # $1: HH:MM, $2: nom, $3: son
    local act flag; flag=$(snooze_file "$1")
    command -v notify-send >/dev/null 2>&1 || return 0
    while act=$(notify-send -a clock -u critical -A "stop=$(t "Stop")" -A "snooze=$(t "Snooze 5 min")" \
                    "$(t "Alarm")" "$1${2:+ · $2}"); do
        case $act in
            stop)   stop_sound "$(ring_file "$1")"; return 0 ;;
            snooze) stop_sound "$(ring_file "$1")"
                    echo "$BASHPID" > "$flag"
                    sleep "$snooze_secs"
                    # annulée entre-temps (désactivation, suppression, All off)
                    [[ $(cat "$flag" 2>/dev/null) == "$BASHPID" ]] || return 0
                    rm -f "$flag"
                    start_sound "$(ring_file "$1")" "$3" 4 0 ;;
            *)      return 0 ;;
        esac
    done
    notify -u critical "$(t "Alarm")" "$1${2:+ · $2}"   # notify-send sans boutons
}

run_daemon() {
    local time snd name
    exec 8>"$run_dir/daemon.lock"
    flock -n 8 || exit 0                # only one watcher
    while true; do
        while IFS='|' read -r time snd name; do
            [[ -n $time ]] || continue
            start_sound "$(ring_file "$time")" "$snd" 4 0 8>&-
            ring_notify "$time" "$name" "$snd" 8>&- >/dev/null 2>&1 &
        done < <(with_lock _check_alarms 3>&1)
        sleep 5 8>&-
    done
}
ensure_daemon() { setsid -f bash "$self" daemon >/dev/null 2>&1 </dev/null; }

# ══ Stopwatch (milliseconds) ══════════════════════════════════════════
now_ms() { date +%s%3N; }
sw_running() { [[ -s $run_dir/sw_start ]]; }
sw_elapsed() {
    local e; e=$(read_file "$run_dir/sw_acc" 0)
    sw_running && e=$(( e + $(now_ms) - $(<"$run_dir/sw_start") ))
    echo "$e"
}
sw_toggle() {
    if sw_running; then sw_elapsed > "$run_dir/sw_acc"; rm -f "$run_dir/sw_start"
    else now_ms > "$run_dir/sw_start"; fi
}
sw_lap()   { sw_running && { fmt_cs "$(sw_elapsed)"; echo; } >> "$run_dir/sw_laps"; }
sw_reset() { rm -f "$run_dir/sw_start" "$run_dir/sw_acc" "$run_dir/sw_laps"; }

fmt() {  # seconds -> M:SS or H:MM:SS
    if (( $1 >= 3600 )); then printf '%d:%02d:%02d' $(($1 / 3600)) $(($1 % 3600 / 60)) $(($1 % 60))
    else printf '%02d:%02d' $(($1 / 60)) $(($1 % 60)); fi
}

fmt_cs() {  # milliseconds -> MM:SS.cc
    fmt $(( $1 / 1000 )); printf '.%02d' $(( $1 % 1000 / 10 ))
}

# ══ View ══════════════════════════════════════════════════════════════
theme_color() {
    local c
    c="$(sed -n "s/^[[:space:]]*$1:[[:space:]]*\([^;]*\);.*/\1/p" "$colors_file" 2>/dev/null | head -n1)"
    [[ $c == \#* || $c == rgb* ]] || c="$2"
    printf '%s' "$c"
}

gauge() {   # $1: percent filled
    local i list="" on off
    on="$(theme_color selected '#7c5cbf')"
    [[ $on =~ ^#[0-9a-fA-F]{6}$ ]] && on+="b3"   # translucide : le wallpaper reste visible
    off="#00000000"
    for (( i = 0; i <= 100; i++ )); do
        if (( i < $1 )); then list+="${list:+, }$on"; else list+="${list:+, }$off"; fi
    done
    printf 'linear-gradient(to right, %s)' "$list"
}

icon_dir="$run_dir/icons"

xml_escape() {
    local s="$1"
    s=${s//&/&amp;}; s=${s//</&lt;}; s=${s//>/&gt;}
    printf '%s' "$s"
}

# Icône + libellé centrés, en image de fond du bouton (162x47 = taille d'un onglet)
make_tab_icon() {  # name state icon label color
    local name="$1" state="$2" icon="$3" label="$4" color="$5"
    local svgpath body head rest len w total x0 tx
    svgpath="$src_icons/$icon.svg"
    [[ -r $svgpath ]] || return 0
    # on garde les attributs de la balise <svg> (stroke, fill, viewBox...)
    body="$(tr '\r\n' '  ' < "$svgpath" | sed -e 's/.*<svg/<svg/' -e 's|</svg>.*|</svg>|')"
    head="$(sed -E 's/[[:space:]](x|y|width|height)="[^"]*"//g' <<< "${body%%>*}")"
    rest="${body#*>}"
    [[ $head == *viewBox=* ]] || head+=' viewBox="0 0 24 24"'
    body="$head>$rest"
    body="${body//currentColor/$color}"
    len=${#label}
    w=$(( len * 9 ))
    total=$(( 28 + 8 + w ))
    x0=$(( (162 - total) / 2 ))
    tx=$(( x0 + 28 + 8 + w / 2 ))
    printf '<svg xmlns="http://www.w3.org/2000/svg" width="162" height="47" viewBox="0 0 162 47"><svg x="%d" y="9" width="28" height="28"%s<text x="%d" y="30" text-anchor="middle" font-family="JetBrainsMono Nerd Font" font-weight="bold" font-size="15" fill="%s">%s</text></svg>' \
        "$x0" "${body#<svg}" "$tx" "$color" "$(xml_escape "$label")" > "$icon_dir/tab-$name-$state.svg"
}

ensure_icons() {
    local fg bg accent key cached svg
    mkdir -p "$icon_dir" 2>/dev/null || return 0
    fg="$(theme_color fg '#e4e2df')"
    bg="$(theme_color bg '#1e1e2e')"
    accent="$(theme_color accent '#cba6f7')"
    [[ $fg =~ ^#[0-9a-fA-F]{8}$ ]] && fg="#${fg:1:6}"
    [[ $bg =~ ^#[0-9a-fA-F]{8}$ ]] && bg="#${bg:1:6}"
    [[ $accent =~ ^#[0-9a-fA-F]{8}$ ]] && accent="#${accent:1:6}"
    cached=$(cat "$icon_dir/.fg" 2>/dev/null)
    if [[ $cached != "$fg" || ! -s $icon_dir/rotate-cw.svg || ! -s $icon_dir/pause.svg || ! -s $icon_dir/flag.svg || ! -s $icon_dir/play.svg ]]; then
        for svg in alarm timers sablier play play-plain rotate-cw pause flag; do
            sed "s/currentColor/$fg/g" "$src_icons/$svg.svg" > "$icon_dir/$svg.svg"
        done
        printf '%s' "$fg" > "$icon_dir/.fg"
    fi
    key="v5|$fg|$bg|$(t "Alarm")|$(t "Timer")|$(t "Stopwatch")"
    cached=$(cat "$icon_dir/.tabkey" 2>/dev/null)
    if [[ $cached != "$key" || ! -s $icon_dir/tab-alarm-normal.svg ]]; then
        make_tab_icon alarm normal  alarm      "$(t "Alarm")"     "$fg"
        make_tab_icon alarm selected alarm     "$(t "Alarm")"     "$bg"
        make_tab_icon timer normal  sablier     "$(t "Timer")"     "$fg"
        make_tab_icon timer selected sablier    "$(t "Timer")"     "$bg"
        make_tab_icon watch normal  timers "$(t "Stopwatch")" "$fg"
        make_tab_icon watch selected timers "$(t "Stopwatch")" "$bg"
        printf '%s' "$key" > "$icon_dir/.tabkey"
    fi
}

row() {  # texte info [chemin icône] [état: 1 = activé, 0 = désactivé] — un seul \0 par ligne, options séparées par \x1f
    printf '%s\0info\x1f%s\x1fpermanent\x1ftrue' "$1" "$2"
    [[ -n ${3:-} ]] && printf '\x1ficon\x1f%s' "$3"
    case ${4:-} in
        1) printf '\x1factive\x1ftrue' ;;
        0) printf '\x1furgent\x1ftrue' ;;   # désactivé : sans fond (clock.rasi)
    esac
    printf '\n'
}

message() {  # title, big time, subtitle
    printf '\0message\x1f%s&#10;<span size="300%%">%s</span>&#10;<span size="small">%s</span>\n' "$1" "$2" "${3:- }"
}

render() {   # $1: keep typed text (true/false)
    local tab left total pct=0 error laps i time on daily last mode
    ensure_icons
    tab=$(read_file "$run_dir/tab" timer)
    error=$(read_file "$run_dir/error"); 

    printf '\0use-hot-keys\x1ftrue\n'
    printf '\0markup-rows\x1ftrue\n'
    printf '\0keep-selection\x1ftrue\n'
    printf '\0keep-filter\x1f%s\n' "${1:-true}"

    case $tab in
    timer)
        if timer_running || timer_paused; then
            left=$(timer_left); total=$(read_file "$run_dir/total" 1)
            pct=$(( (total - left) * 100 / total ))
            if timer_paused; then
                message "$(t "Paused")" "$(fmt "$left")" "$error"
                row " " resume "$icon_dir/play.svg"
            else
                message "$(t "Timer")" "$(fmt "$left")" "$error"
                row " " pause "$icon_dir/pause.svg"
            fi
            row " " reset "$icon_dir/rotate-cw.svg"
            row "$(t "+1 min")" plus
        else
            message "$(t "Timer")" "00:00" "${error:-25 · 10s}"
            for i in "${durations[@]}"; do row "$(t "%s min" "$i")" "dur:$i"; done
        fi ;;
    alarm)
        local mode name snd label
        if load_draft; then   # éditeur : jours, état, son, supprimer, valider, annuler
            message "$(t "Alarm")" "$d_time" "${error:-$(xml_escape "${d_name:-$(t "Type a name or a time")}")}"
            for i in {1..7}; do
                row "$(t "${day_keys[i-1]}")" "day:$i" "" "$([[ $d_days == *$i* ]] && echo 1)"
            done
            if (( d_on )); then row "$(t "Enabled")" onoff "" 1
            else row "$(t "Disabled")" onoff "" 0; fi
            name=$(sound_name "$d_sound"); (( ${#name} > 9 )) && name="${name:0:8}…"
            row "󰎈 $(xml_escape "$name")" snd
            [[ -z $d_orig ]] || row "󰩺" del
            row "󰄬" save
            row "󰅖" cancel
        else
            mode=$(read_file "$run_dir/edit")
            message "$(t "Alarm")" "$(date +%H:%M)" \
                "${error:-${mode:+$(t "Click an alarm to edit it")}}"
            if [[ -s $alarms ]]; then
                while IFS='|' read -r time on daily last name snd; do
                    (( ${#name} > 8 )) && name="${name:0:7}…"
                    label="$time${name:+ <span size=\"x-small\">$(xml_escape "$name")</span>}"
                    # désactivée : état 0 (sans fond), activée : état 1
                    row "$label" "al:$time" "" "$on"
                done < "$alarms"
                if [[ -n $mode ]]; then
                    row "$(t "All on")" allon
                    row "$(t "All off")" alloff
                    row "󰄬" edit
                else row "󰏫" edit; fi
            else
                # aucune alarme : ce bouton ouvre l'éditeur à 07:30
                row "+ 07:30" new:07:30
            fi
        fi ;;
    watch)
        laps=$(tail -n 3 "$run_dir/sw_laps" 2>/dev/null | paste -sd' ' | sed 's/ / · /g')
        message "$(t "Stopwatch")" "$(fmt_cs "$(sw_elapsed)")" "$laps"
        if sw_running; then
            row " " sw_toggle "$icon_dir/pause.svg"
            row " " sw_lap "$icon_dir/flag.svg"
        else
            row " " sw_toggle "$icon_dir/play-plain.svg"
        fi
        row " " sw_reset "$icon_dir/rotate-cw.svg" ;;
    esac
    # fast stopwatch ticks: colors are already applied, skip the costly part
    [[ $tab == watch && ${ROFI_RETV:-} == 18 ]] && return 0

    # gauge + highlighted tab
    local accent bg fg alt name style="" state
    accent=$(theme_color accent '#cba6f7'); bg=$(theme_color bg '#1e1e2e')
    fg=$(theme_color fg '#cdd6f4'); alt=$(theme_color bg-alt '#313244')
    for name in alarm timer watch; do
        state=normal
        if [[ $name == "$tab" ]]; then
            style+="button-$name { background-color: $accent; text-color: $bg; } "
            state=selected
        else
            style+="button-$name { background-color: $alt; text-color: $fg; } "
        fi
        printf '\0theme\x1fbutton-%s { background-image: url("%s", width); }\n' "$name" "$icon_dir/tab-$name-$state.svg"
    done
    printf '\0theme\x1f%s\n' "$style"
    printf '\0theme\x1ftextbox { background-image: %s; }\n' "$(gauge "$pct")"
}

set_tab() { stop_sound "$preview_file"; echo "$1" > "$run_dir/tab"; rm -f "$run_dir/edit" "$run_dir/draft"; }

alarm_notify() { notify "$(t "$1")" "$2"; }   # $1: titre, $2: détail

# brouillon : ancienne_heure|heure|jours|on|son|nom
load_draft() {
    [[ -s $run_dir/draft ]] || return 1
    IFS='|' read -r d_orig d_time d_days d_on d_sound d_name < "$run_dir/draft"
}
store_draft() { printf '%s|%s|%s|%s|%s|%s\n' "$d_orig" "$d_time" "$d_days" "$d_on" "$d_sound" "$d_name" > "$run_dir/draft"; }

clean_name() { local n=${1//|/ }; n="${n#"${n%%[![:space:]]*}"}"; printf '%s' "${n:0:30}"; }

new_draft() {   # $1: HH:MM, $2: nom, $3: jours
    d_orig="" d_time=$1 d_name=$(clean_name "${2:-}") d_days=${3:-} d_on=1 d_sound=$sound
    store_draft
}
edit_draft() {  # $1: HH:MM d'une alarme existante
    local line time on daily last name snd
    line=$(grep -m1 "^$1|" "$alarms") || return 0
    IFS='|' read -r time on daily last name snd <<< "$line"
    case $daily in 0) daily="" ;; 1) daily=1234567 ;; *) daily=${daily#w} ;; esac
    d_orig=$time d_time=$time d_days=$daily d_on=$on d_sound=${snd:-$sound} d_name=$name
    store_draft
}
draft_day() {   # coche / décoche le jour $1
    load_draft || return 0
    if [[ $d_days == *$1* ]]; then d_days=${d_days//$1/}; else d_days+=$1; fi
    store_draft
}
_set_one() {   # HH:MM on
    local time on daily last name snd
    while IFS='|' read -r time on daily last name snd; do
        if [[ $time == "$1" ]]; then on=$2; (( on )) && last=$(skip_day "$time"); fi
        printf '%s|%s|%s|%s|%s|%s\n' "$time" "$on" "$daily" "$last" "$name" "$snd"
    done < "$alarms" > "$alarms.tmp"
    mv "$alarms.tmp" "$alarms"
}
draft_onoff() {   # alarme existante : appliqué et enregistré immédiatement
    load_draft || return 0
    d_on=$((1 - d_on)); store_draft
    [[ -n $d_orig ]] || return 0
    with_lock _set_one "$d_orig" "$d_on"; ensure_daemon
    (( d_on )) || { stop_sound "$(ring_file "$d_orig")"; rm -f "$(snooze_file "$d_orig")"; }
    if (( d_on )); then alarm_notify "Alarm enabled" "$d_orig${d_name:+ · $d_name}"
    else alarm_notify "Alarm disabled" "$d_orig${d_name:+ · $d_name}"; fi
}
draft_sound() {  # son suivant, avec un aperçu
    local list i next
    load_draft || return 0
    mapfile -t list < <(sound_files)
    (( ${#list[@]} )) || { echo "$(t "No sound found")" > "$run_dir/error"; return 0; }
    next=${list[0]}
    for i in "${!list[@]}"; do
        [[ ${list[i]} == "$d_sound" ]] && next=${list[(i + 1) % ${#list[@]}]}
    done
    d_sound=$next; store_draft
    echo "$(sound_name "$next")" > "$run_dir/error"
    start_sound "$preview_file" "$next" 1 3    # extrait de 3 s, remplace le précédent
}
draft_save() {
    local i mode="" title="Alarm added" label
    load_draft || return 0
    stop_sound "$preview_file"
    for i in {1..7}; do [[ $d_days == *$i* ]] && mode+=$i; done
    case $mode in "") mode=0 ;; 1234567) mode=1 ;; *) mode=w$mode ;; esac
    if [[ -n $d_orig ]] || grep -q "^$d_time|" "$alarms" 2>/dev/null; then title="Alarm updated"; fi
    with_lock _add_alarm "$d_orig" "$d_time" "$mode" "$d_on" "$d_sound" "$d_name"; ensure_daemon
    rm -f "$run_dir/draft"
    if [[ $mode == 0 ]]; then label=$(t "Once"); else label=$(days_label "$mode"); fi
    (( d_on )) || label+=" · $(t "Disabled")"
    alarm_notify "$title" "$d_time${d_name:+ · $d_name} · $label"
}
draft_delete() {
    load_draft || return 0
    with_lock _delete_alarm "$d_orig"
    stop_sound "$preview_file"; stop_sound "$(ring_file "$d_orig")"; rm -f "$(snooze_file "$d_orig")"
    rm -f "$run_dir/draft"
    alarm_notify "Alarm deleted" "$d_orig${d_name:+ · $d_name}"
}
set_all() {   # $1: 1 ou 0
    [[ -s $alarms ]] || return 0
    with_lock _set_all "$1"; ensure_daemon
    (( $1 )) || { stop_all_rings; rm -f "$run_dir"/snooze-*; }
    if (( $1 )); then alarm_notify "Alarm enabled" "$(t "All on")"
    else alarm_notify "Alarm disabled" "$(t "All off")"; fi
}
show_alarm() {   # $1: HH:MM -> nom, jours, son sous l'heure
    local line time on daily last name snd label
    line=$(grep -m1 "^$1|" "$alarms") || return 0
    IFS='|' read -r time on daily last name snd <<< "$line"
    if [[ $daily == 0 ]]; then label=$(t "Once"); else label=$(days_label "$daily"); fi
    xml_escape "${name:+$name · }$label" > "$run_dir/error"
}

on_click() {    # $1: info of the clicked row
    case $1 in
        dur:*)    start_timer "${1#dur:}" ;;
        pause)    pause_timer ;;
        resume)   resume_timer ;;
        reset)    stop_timer ;;
        plus)     add_minute ;;
        new:*)    new_draft "${1#new:}" ;;
        al:*)     if [[ -s $run_dir/edit ]]; then edit_draft "${1#al:}"; else show_alarm "${1#al:}"; fi ;;
        edit)     if [[ -s $run_dir/edit ]]; then rm -f "$run_dir/edit"; else echo 1 > "$run_dir/edit"; fi ;;
        allon)    set_all 1 ;;
        alloff)   set_all 0 ;;
        day:*)    draft_day "${1#day:}" ;;
        onoff)    draft_onoff ;;
        snd)      draft_sound ;;
        del)      draft_delete ;;
        save)     draft_save ;;
        cancel)   stop_sound "$preview_file"; rm -f "$run_dir/draft" ;;
        sw_toggle) sw_toggle ;;
        sw_lap)    sw_lap ;;
        sw_reset)  sw_reset ;;
    esac
}

on_typed() {    # $1: typed text + Enter / Go
    local v
    case $(read_file "$run_dir/tab" timer) in
        timer)
            if v=$(parse_duration "$1") && [[ -n $v ]]; then start_timer "$v"
            else echo "$(t "Invalid: 50 or 10s")" > "$run_dir/error"; fi ;;
        alarm)   # "07:30 Sport" : heure puis nom ; dans l'éditeur, un texte seul = nom
            local word=${1%% *} rest="" days=""
            [[ $1 == *" "* ]] && rest=${1#* }
            if v=$(parse_alarm "$word"); then
                [[ ${v#*|} == 1 ]] && days=1234567
                if load_draft; then
                    d_time=${v%|*}; [[ -z $rest ]] || d_name=$(clean_name "$rest")
                    [[ -z $days ]] || d_days=$days
                    store_draft
                else new_draft "${v%|*}" "$rest" "$days"; fi
            elif load_draft; then d_name=$(clean_name "$1"); store_draft
            else echo "$(t "Invalid: 07:30 or 07:30d")" > "$run_dir/error"; fi ;;
    esac
}

# ══ Entry points ══════════════════════════════════════════════════════
case ${1:-} in
    __wait)
        echo $$ > "$run_dir/pid"
        sleep "$2"
        # seul le dernier minuteur lancé a le droit de notifier
        [[ $(cat "$run_dir/pid" 2>/dev/null) == "$$" ]] || exit 0
        rm -f "$run_dir/pid" "$run_dir/end" "$run_dir/total"
        notify -u critical "$(t "Timer finished")" "$(t "Take a break!")"
        play_sound 1
        exit 0 ;;
    __play)   # $2: fichier pid, puis son, répétitions, durée max
        echo $$ > "$2"
        play_file "$3" "$4" "$5"
        [[ $(cat "$2" 2>/dev/null) == "$$" ]] && rm -f "$2"
        exit 0 ;;
    daemon)   # avant le mode rofi : le daemon hérite de ROFI_RETV
        run_daemon; exit 0 ;;
esac

# called by rofi (script mode)
if [[ ${ROFI_CLOCK_LIVE:-} == 1 && -n ${ROFI_RETV:-} ]]; then
    keep=true
    (( ROFI_RETV != 0 && ROFI_RETV != 18 )) && rm -f "$run_dir/error"
    case $ROFI_RETV in
        1)  on_click "${ROFI_INFO:-}"; keep=false ;;
        2)  if [[ -n ${1//[[:space:]]/} ]]; then on_typed "$1"; fi; keep=false ;;
        10) set_tab alarm; keep=false ;;
        11) set_tab timer; keep=false ;;
        12) set_tab watch; keep=false ;;
    esac
    render "$keep"
    exit 0
fi

case ${1:-} in
    stop)   stop_timer; exit 0 ;;
    state)  if timer_running || timer_paused; then echo on; else echo off; fi; exit 0 ;;
    status)
        if timer_running || timer_paused; then fmt "$(timer_left)"; echo
        else t "No timer running"; echo; fi
        exit 0 ;;
    '') ;;
    *)
        if [[ $1 =~ ^[0-9]+s?$ ]] && (( 10#${1%s} >= 1 )); then start_timer "$1"; exit 0; fi
        printf 'clock: invalid argument: %s\n' "$1" >&2; exit 1 ;;
esac

rofi_toggle 'clock.rasi'
rm -f "$run_dir/error" "$run_dir/edit" "$run_dir/draft"
{ timer_running || timer_paused; } && set_tab timer
[[ -s $alarms ]] && ensure_daemon

# tick: every second, much faster while the stopwatch is on screen ($$ becomes rofi after exec)
if command -v wtype >/dev/null 2>&1; then
    ( sleep 0.5    # let exec turn this process into rofi first
      while
          if sw_running && [[ $(read_file "$run_dir/tab") == watch ]]; then sleep 0.07
          else sleep 0.2; [[ $(date +%s) != "${last:-}" ]] || continue; fi
          last=$(date +%s)
          [[ $(cat "/proc/$$/comm" 2>/dev/null) == rofi ]]; do
        wtype -k F24
    done ) >/dev/null 2>&1 &
else
    notify "$(t "Clock")" "$(t "Install wtype to animate the progress bar")"
fi

# Thème vivant : boutons d'onglets vides (icône + libellé sont dessinés en
# image de fond) ; le bouton Go reste en texte traduit.
ensure_icons
live_theme="$run_dir/clock.rasi"
sed \
    -e "s|content: \"󰀠  Alarm\";|content: \"\";|" \
    -e "s|content: \"󰔛  Timer\";|content: \"\";|" \
    -e "s|content: \"󱎫  Chrono\";|content: \"\";|" \
    -e "s|content:\([[:space:]]*\)\"Go\";|content:\1\"$(t "Go")\";|" \
    "$THEME" > "$live_theme"

ROFI_CLOCK_LIVE=1 exec rofi -show clock -modes "clock:$self" -no-config -theme "$live_theme" \
    -show-icons -hover-select -me-select-entry '' -me-accept-entry MousePrimary \
    -kb-accept-entry 'Control+j,Control+m' -kb-accept-custom 'Return,KP_Enter' \
    -kb-custom-9 F24