#!/usr/bin/env bash

## Author : Aditya Shakya (adi1090x)
## Github : @adi1090x
#
## Rofi : Power Menu — type-5 / style-1
## Adapted: current wallpaper as background, actions aligned with wlogout/mango.

ROFI_CONFIG_DIR="${ROFI_CONFIG_DIR:-$HOME/.config/rofi}"
# shellcheck source=/dev/null
source "$ROFI_CONFIG_DIR/scripts/lib/settings.sh"

# Theme
theme="$HOME/.config/rofi/modules/powermenu.rasi"
src_icons="$HOME/.config/rofi/assets/feather-icons"
cache_icons="${XDG_CACHE_HOME:-$HOME/.cache}/rofi/powermenu-icons"

# Toggle / switch: close this menu (2nd press on Super+L) or another open rofi
rofi_toggle 'powermenu.rasi'

# (powermenu.jpg is updated by side-image.sh after a wallpaper change)

build_icons() {
	local name
	mkdir -p "$cache_icons" || return 1
	for name in lock moon pause-circle logout refresh-ccw power; do
		if [ ! -r "$src_icons/$name.svg" ]; then
			printf 'powermenu: missing icon: %s\n' "$src_icons/$name.svg" >&2
			return 1
		fi
		sed 's/currentColor/#ffffff/g' "$src_icons/$name.svg" > "$cache_icons/$name.svg" || return 1
	done
}

# CMDs
lastlogin="$(last "$USER" | head -n1 | awk '{print $5, $4}')"
uptime="$(uptime -p | sed -e 's/up //g')"
host="$(hostname)"

# Rofi CMD
rofi_cmd() {
	# -sync : rofi lit toute la liste AVANT de mapper la fenêtre.
	# Sans ça, la surface est mappée vide puis redimensionnée quand le pipe arrive
	# (l'animation « grow » de Mango rejoue et le powermenu saute).
	rofi -dmenu -sync \
		-p " $USER@$host" \
		-mesg " $(t "Last Login: %s" "$lastlogin") |   $(t "Uptime: %s" "$uptime")" \
		-kb-custom-1 "l" \
		-kb-custom-2 "r" \
		-kb-custom-3 "s" \
		-kb-custom-4 "p" \
		-kb-custom-5 "d" \
		-kb-custom-6 "h" \
		-theme "$theme"
}

# Pass variables to rofi dmenu
run_rofi() {
	printf '%s\0icon\x1f%s\n' \
		"$(t "Lock")" "$cache_icons/lock.svg" \
		"$(t "Suspend")" "$cache_icons/moon.svg" \
		"$(t "Hibernate")" "$cache_icons/pause-circle.svg" \
		"$(t "Logout")" "$cache_icons/logout.svg" \
		"$(t "Reboot")" "$cache_icons/refresh-ccw.svg" \
		"$(t "Shutdown")" "$cache_icons/power.svg" | rofi_cmd
}

# Actions (executed directly, without confirmation — Void Linux / elogind)
# do_lock()     { sleep 0.4; loginctl lock-session; }
do_lock()     { sleep 0.4; bash -c "$ROFI_LOCK_CMD"; }
do_suspend()  { sleep 0.4; bash -c "$ROFI_LOCK_SLEEP_CMD"; loginctl suspend; }
do_hibernate(){ sleep 0.4; bash -c "$ROFI_LOCK_HIBERNATE_CMD"; loginctl hibernate; }
do_logout()   { sleep 0.4; loginctl terminate-user "$USER"; }
do_reboot()   { sleep 0.4; loginctl reboot; }
do_shutdown() { sleep 0.4; loginctl poweroff; }

build_icons || exit 1
chosen="$(run_rofi)"
rc=$?

# Shortcuts: L / R / S / P / D  (kb-custom-1..5 → code 10..14)
if [ "$rc" -ne 0 ]; then
	case "$rc" in
		10) do_lock ;;
		11) do_reboot ;;
		12) do_suspend ;;
		13) do_shutdown ;;
		14) do_logout ;;
		15) do_hibernate ;;
	esac
	exit 0
fi

# Mouse / Enter selection
[ -n "$chosen" ] || exit 0
case "${chosen}" in
	lock|"$(t "Lock")")           do_lock ;;
	suspend|"$(t "Suspend")")     do_suspend ;;
	hibernate|"$(t "Hibernate")") do_hibernate ;;
	logout|"$(t "Logout")")       do_logout ;;
	reboot|"$(t "Reboot")")       do_reboot ;;
	shutdown|"$(t "Shutdown")")   do_shutdown ;;
esac
