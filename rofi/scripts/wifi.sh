#!/usr/bin/env bash
## Wi-Fi menu: rofi (type-1 / style-2, script mode ROFI_RETV) + nmcli (NetworkManager)

ROFI_CONFIG_DIR="${ROFI_CONFIG_DIR:-$HOME/.config/rofi}"
# shellcheck source=/dev/null
source "$ROFI_CONFIG_DIR/scripts/lib/settings.sh"

theme="$HOME/.config/rofi/modules/wifi.rasi"
osd_client="$ROFI_OSD_CLIENT"
state_file="${XDG_RUNTIME_DIR:-/tmp}/rofi-wifi.state"
nets_file="${XDG_RUNTIME_DIR:-/tmp}/rofi-wifi.nets"
scan_file="${XDG_RUNTIME_DIR:-/tmp}/rofi-wifi.scanning"

menu_input() {
	rofi -dmenu -i -theme "$theme" \
		-theme-str 'inputbar { children: [ "textbox-prompt-colon", "prompt", "entry" ]; }' \
		-theme-str 'listview { enabled: false; }' \
		"$@"
}

notify() {
	"$osd_client" --custom-message "$(t "Wi-Fi · %s" "$1")" --custom-icon network-wireless >/dev/null 2>&1 &
}

pango_escape() {
	printf '%s' "$1" | sed -e 's/&/\&amp;/g' -e 's/</\&lt;/g' -e 's/>/\&gt;/g'
}

wifi_prompt() {
	if [ "${wifi_state:-}" != "enabled" ]; then
		t "Disabled  Not Connected"
	elif [ -n "${connected_ssid:-}" ]; then
		t "Enabled  Connected to %s" "$(pango_escape "$connected_ssid")"
	else
		t "Enabled  Not Connected"
	fi
}

# Password input, Alt+v to show / hide
ask_password() {
	local text="" out code hidden=1
	while true; do
		local args=(
			-p "$(t "Password:")"
			-l 0
			-format f
			-filter "$text"
			-kb-custom-1 "Alt+v"
			-mesg "$(t "Alt+v: show / hide | Enter: validate | Esc: cancel")"
		)
		(( hidden )) && args+=(-password)
		out="$(menu_input "${args[@]}" </dev/null)"
		code=$?
		case $code in
			0)  printf '%s' "$out"; return 0 ;;
			10) text="$out"; hidden=$(( 1 - hidden )) ;;
			*)  return 1 ;;
		esac
	done
}

# SSID of the active Wi-Fi connection (independent of the scan cache)
active_ssid() {
	local uuid type
	while IFS=: read -r uuid type; do
		[[ $type == 802-11-wireless ]] || continue
		nmcli -e no -g 802-11-wireless.ssid connection show uuid "$uuid" 2>/dev/null
		return 0
	done < <(nmcli -t -f UUID,TYPE connection show --active 2>/dev/null)
	return 1
}

# UUID of the saved profile for an SSID
profile_of() {
	local uuid type
	while IFS=: read -r uuid type; do
		[[ $type == 802-11-wireless ]] || continue
		[[ $(nmcli -e no -g 802-11-wireless.ssid connection show uuid "$uuid" 2>/dev/null) == "$1" ]] &&
			{ echo "$uuid"; return 0; }
	done < <(nmcli -t -f UUID,TYPE connection show 2>/dev/null)
	return 1
}

connect_new() { # $1 = SSID, $2 = security, $3 = yes if hidden network
	local pass="" uuid
	if [[ -n $2 ]]; then
		pass="$(ask_password "$1")" || return 0
	fi
	notify "$(t "Connecting to %s…" "$1")"
	if printf '%s\n' "$pass" |
		nmcli --ask device wifi connect "$1" hidden "${3:-no}" >/dev/null 2>&1; then
		notify "$(t "Connected to %s" "$1")"
	else
		uuid="$(profile_of "$1")" && nmcli connection delete uuid "$uuid" >/dev/null 2>&1
		notify "$(t "Connection failed for %s" "$1")"
	fi
}

reopen_self() {
	(sleep 0.1; env -u ROFI_RETV ROFI_FROM_CONTROL_CENTER=1 "$0") >/dev/null 2>&1 &
	exit 0
}

do_action() {
	local choice="$1" state="" ssid="" sec="" inuse="" uuid=""
	local t_connect t_disconnect t_forget t_back t_enable t_refresh t_disable t_hidden
	t_connect="$(t "Connect")"
	t_disconnect="$(t "Disconnect")"
	t_forget="$(t "Forget this network")"
	t_back="$(t "Back")"
	t_enable="$(t "Enable Wi-Fi")"
	t_refresh="$(t "Refresh")"
	t_disable="$(t "Disable Wi-Fi")"
	t_hidden="$(t "Hidden Networks")"
	[ -f "$state_file" ] && state="$(<"$state_file")"

	# Network submenu
	if [[ $state == net$'\x1f'* ]]; then
		IFS=$'\x1f' read -r _ ssid sec inuse <<<"$state"
		uuid="$(profile_of "$ssid")"
		case "$choice" in
			*"$t_connect"*)
				notify "$(t "Connecting to %s…" "$ssid")"
				if timeout 12s nmcli connection up uuid "$uuid" >/dev/null 2>&1 ||
					timeout 12s nmcli device wifi connect "$ssid" >/dev/null 2>&1; then
					notify "$(t "Connected to %s" "$ssid")"
				else
					notify "$(t "Failed (Try to forget then retry)")"
				fi
				rm -f "$state_file"
				;;
			*"$t_disconnect"*)
				nmcli connection down uuid "$uuid" >/dev/null 2>&1 && notify "$(t "Disconnected from %s" "$ssid")"
				rm -f "$state_file"
				;;
			*"$t_forget"*)
				nmcli connection delete uuid "$uuid" >/dev/null 2>&1 && notify "$(t "Forgot %s" "$ssid")"
				rm -f "$state_file"
				;;
			*"$t_back"*)
				rm -f "$state_file"
				;;
		esac
		return
	fi

	# Main menu
	case "$choice" in
		*"$t_enable"*)
			nmcli radio wifi on >/dev/null 2>&1
			sleep 1.5
			;;
		*"$t_refresh"*)
			# Background scan: the menu stays open and responsive.
			# At the end, send the internal rofi key combo so it
			# re-runs the script (ROFI_RETV=10) and shows the updated list.
			if [ ! -f "$scan_file" ]; then
				: > "$scan_file"
				(
					timeout 12s nmcli device wifi list --rescan yes >/dev/null 2>&1
					rm -f "$scan_file"
					pgrep -a -x rofi 2>/dev/null | grep -q -- '-show wifi' &&
						wtype -M ctrl -M alt -M shift -k F11 -m shift -m alt -m ctrl
				) >/dev/null 2>&1 &
			fi
			;;
		*"$t_disable"*)
			nmcli radio wifi off >/dev/null 2>&1 && notify "$(t "Wi-Fi disabled")"
			;;
		*"$t_hidden"*)
			(
				sleep 0.1
				name="$(menu_input -p "$(t "Hidden Network SSID")" -l 0 -mesg "$(t "Esc: cancel | Enter: validate")" </dev/null)"
				[[ -n $name ]] && connect_new "$name" "wpa" yes
				env -u ROFI_RETV ROFI_FROM_CONTROL_CENTER=1 "$0"
			) >/dev/null 2>&1 &
			exit 0
			;;
		*)
			# Find the selected network in the generated map
			local line l_label l_ssid l_sec l_inuse trimmed_choice trimmed_label
			trimmed_choice="${choice#"${choice%%[![:space:]]*}"}"
			while IFS=$'\x1f' read -r l_label l_ssid l_sec l_inuse; do
				trimmed_label="${l_label#"${l_label%%[![:space:]]*}"}"
				if [[ "$l_label" == "$choice" || "$trimmed_label" == "$trimmed_choice" ]]; then
					ssid="$l_ssid"; sec="$l_sec"; inuse="$l_inuse"
					break
				fi
			done < "$nets_file" 2>/dev/null

			[ -n "$ssid" ] || return
			uuid="$(profile_of "$ssid")"
			if [[ -z $uuid ]]; then
				(
					sleep 0.1
					connect_new "$ssid" "$sec"
					env -u ROFI_RETV ROFI_FROM_CONTROL_CENTER=1 "$0"
				) >/dev/null 2>&1 &
				exit 0
			else
				printf 'net\x1f%s\x1f%s\x1f%s\n' "$ssid" "$sec" "$inuse" > "$state_file"
			fi
			;;
	esac
}

print_menu() {
	local wifi_state connected_ssid="" prompt state=""
	wifi_state="$(nmcli radio wifi 2>/dev/null)"
	[ -f "$state_file" ] && state="$(<"$state_file")"

	if [ "$wifi_state" != "enabled" ]; then
		rm -f "$state_file"
		prompt="$(wifi_prompt)"
		printf '\0prompt\x1f%s\n' "$prompt"
		printf '\0message\x1f%s\n' "$(t "Wi-Fi disabled")"
		printf '\0active\x1f\n'
		printf '\0no-custom\x1ftrue\n'
		printf '󰖩  %s\n' "$(t "Enable Wi-Fi")"
		return
	fi

	# Quickly get the connected SSID
	connected_ssid="$(active_ssid)"
	prompt="$(wifi_prompt)"

	# Submenu for a saved network
	if [[ $state == net$'\x1f'* ]]; then
		local ssid sec inuse
		IFS=$'\x1f' read -r _ ssid sec inuse <<<"$state"
		printf '\0prompt\x1f%s\n' "$prompt"
		printf '\0message\x1f%s\n' "$(t "Network: %s" "$(pango_escape "$ssid")")"
		printf '\0active\x1f\n'
		printf '\0no-custom\x1ftrue\n'
		if [[ $inuse == "*" ]]; then
			printf '󰖪  %s\n' "$(t "Disconnect")"
		else
			printf '󰖩  %s\n' "$(t "Connect")"
		fi
		printf '  %s\n' "$(t "Forget this network")"
		printf '  %s\n' "$(t "Back")"
		return
	fi

	local networks labels=() active_rows=() idx mark lock label
	# --rescan no: cache read only, the menu never blocks
	networks="$(nmcli -t -e yes -f IN-USE,SIGNAL,SECURITY,SSID device wifi list --rescan no 2>/dev/null)"

	labels=("  $(t "Refresh")" "󰀃  $(t "Hidden Networks")" "󰖪  $(t "Disable Wi-Fi")")
	: > "$nets_file"
	unset seen
	declare -A seen=()

	while IFS= read -r row; do
		[[ -z $row ]] && continue
		IFS=: read -r inuse signal sec ssid <<<"$row"
		[[ -z $ssid || -n ${seen["$ssid"]+x} ]] && continue
		seen["$ssid"]=1
		mark=" "; [[ $inuse == "*" ]] && mark=""
		lock="";  [[ -n $sec ]] && lock=" "
		idx=${#labels[@]}
		[[ $inuse == "*" ]] && active_rows+=("$idx")
		local left right pad_len pad
		left="$mark $ssid"
		right="${signal}%${lock}"
		pad_len=$(( 46 - ${#left} - ${#right} ))
		(( pad_len < 2 )) && pad_len=2
		printf -v pad '%*s' "$pad_len" ''
		label="${left}${pad}${right}"
		labels+=("$label")
		printf '%s\x1f%s\x1f%s\x1f%s\n' "$label" "$ssid" "$sec" "$inuse" >> "$nets_file"
	done <<<"$networks"

	printf '\0prompt\x1f%s\n' "$prompt"
	if [ -f "$scan_file" ]; then
		printf '\0message\x1f%s\n' "$(t "Scanning Wi-Fi…")"
	else
		printf '\0message\x1f%s\n' "$(t "Click: Select | Esc: Close")"
	fi
	printf '\0active\x1f%s\n' "$(IFS=,; echo "${active_rows[*]}")"
	printf '\0keep-selection\x1ftrue\n'
	printf '\0use-hot-keys\x1ftrue\n'
	printf '\0no-custom\x1ftrue\n'

	printf '%s\n' "${labels[@]}"
}

# Called by rofi (initial display then each click)
if [ -n "$ROFI_RETV" ]; then
	[ "$ROFI_RETV" = 1 ] && do_action "$1"
	print_menu
	exit 0
fi

# Toggle / switch: close this menu or another open rofi
rofi_toggle '-show wifi'

rm -f "$state_file" "$scan_file"
exec rofi -show wifi -modes "wifi:$(readlink -f "$0")" \
	-theme "$theme" \
	-me-select-entry '' -me-accept-entry MousePrimary \
	-kb-custom-1 "Ctrl+Alt+Shift+F11"
