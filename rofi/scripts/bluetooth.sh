#!/usr/bin/env bash

ROFI_CONFIG_DIR="${ROFI_CONFIG_DIR:-$HOME/.config/rofi}"
# shellcheck source=/dev/null
source "$ROFI_CONFIG_DIR/scripts/lib/settings.sh"

theme="$HOME/.config/rofi/modules/bluetooth.rasi"
state_file="${XDG_RUNTIME_DIR:-/tmp}/rofi-bluetooth.state"
devices_file="${XDG_RUNTIME_DIR:-/tmp}/rofi-bluetooth.devices"
scan_pid_file="${XDG_RUNTIME_DIR:-/tmp}/rofi-bluetooth-scan.pid"

notify() {
	notify-send -u low "$(t "Bluetooth")" "$1"
}

# SwayOSD OSD (no notification): $1 = message, $2 = icon
osd() {
	[ -x "$ROFI_OSD_CLIENT" ] || return 0
	"$ROFI_OSD_CLIENT" --custom-message "$1" --custom-icon "$2" >/dev/null 2>&1 &
}

pango_escape() {
	printf '%s' "$1" | sed -e 's/&/\&amp;/g' -e 's/</\&lt;/g' -e 's/>/\&gt;/g'
}

valid_mac() {
	[[ $1 =~ ^([[:xdigit:]]{2}:){5}[[:xdigit:]]{2}$ ]]
}

is_mac_like_name() {
	[[ $1 =~ ^([[:xdigit:]]{2}[-:]){5}[[:xdigit:]]{2}$ ]]
}

is_bg_scanning() {
	local pid
	[[ -r $scan_pid_file ]] || return 1
	pid="$(<"$scan_pid_file")"
	[[ $pid =~ ^[0-9]+$ ]] && kill -0 "$pid" 2>/dev/null
}

start_bg_scan() {
	is_bg_scanning && return 0
	nohup bluetoothctl --timeout 10 scan on >/dev/null 2>&1 &
	printf '%s\n' "$!" > "$scan_pid_file"
}

stop_bg_scan() {
	local pid
	if [[ -r $scan_pid_file ]]; then
		pid="$(<"$scan_pid_file")"
		[[ $pid =~ ^[0-9]+$ ]] && kill "$pid" 2>/dev/null || true
		rm -f -- "$scan_pid_file"
	fi
}

field() {
	awk -F': ' -v key="$1" '
		{
			name = $1
			sub(/^[[:space:]]+/, "", name)
			sub(/[[:space:]]+$/, "", name)
			if (name == key) {
				print substr($0, index($0, ": ") + 2)
				exit
			}
		}
	' <<<"$2"
}

wait_for_power() {
	local desired="$1" controller attempt
	for attempt in {1..20}; do
		controller="$(timeout 1s bluetoothctl show 2>/dev/null)" || controller=""
		[[ $(field Powered "$controller") == "$desired" ]] && return 0
		sleep 0.05
	done
	return 1
}

device_in_list() {
	awk -v mac="$1" 'toupper($2) == toupper(mac) { found = 1 } END { exit !found }' <<<"$2"
}

bt_action() {
	local success="$1" failure="$2" output detail
	shift 2
	if output="$(timeout 20s bluetoothctl "$@" 2>&1)" &&
		! grep -qiE 'Failed|Error|not available|not ready|not authorized' <<<"$output"; then
		[[ -n $success ]] && notify "$success"
		return 0
	fi
	detail="${output%%$'\n'*}"
	[[ -n $detail ]] || detail="$(t "Command timed out or was rejected")"
	printf 'bluetooth: bluetoothctl %s failed: %s\n' "$*" "$detail" >&2
	notify "$failure: ${detail:0:120}"
	return 1
}

bt_async_action() {
	local pending="$1" success="$2" failure="$3"
	shift 3
	notify "$pending"
	(
		local output detail
		if output="$(timeout 15s bluetoothctl "$@" 2>&1)" &&
			! grep -qiE 'Failed|Error|not available|not ready|not authorized' <<<"$output"; then
			notify "$success"
		else
			detail="${output%%$'\n'*}"
			[[ -n $detail ]] || detail="$(t "Command timed out or was rejected")"
			printf 'bluetooth: bluetoothctl %s failed: %s\n' "$*" "$detail" >&2
			notify "$failure: ${detail:0:120}"
		fi
	) >/dev/null 2>&1 &
}

lookup_device() {
	local label mac
	[[ -r $devices_file ]] || return 1
	while IFS=$'\x1f' read -r label mac; do
		if [[ $label == "$1" ]]; then
			printf '%s' "$mac"
			return 0
		fi
	done < "$devices_file"
	return 1
}

device_action() {
	local choice="$1" mac="$2"
	valid_mac "$mac" || {
		printf 'bluetooth: invalid device address in applet state\n' >&2
		notify "$(t "Invalid Bluetooth address")"
		return 1
	}
	local t_connect t_disconnect t_pair t_trust t_untrust t_forget t_back
	t_connect="$(t "Connect")"
	t_disconnect="$(t "Disconnect")"
	t_pair="$(t "Pair device")"
	t_trust="$(t "Trust device")"
	t_untrust="$(t "Untrust device")"
	t_forget="$(t "Forget this device")"
	t_back="$(t "Back")"
	case "$choice" in
		*"$t_disconnect"*)    bt_async_action "$(t "Disconnecting…")" "$(t "Device disconnected")" "$(t "Disconnection failed")" disconnect "$mac" ;;
		*"$t_connect"*)       bt_async_action "$(t "Connecting…")" "$(t "Connected")" "$(t "Connection failed")" connect "$mac" ;;
		*"$t_pair"*)          bt_async_action "$(t "Pairing… (confirm on device if asked)")" "$(t "Pairing completed")" "$(t "Pairing failed")" pair "$mac" ;;
		*"$t_trust"*)         bt_action "$(t "Device trusted")" "$(t "Trust failed")" trust "$mac" ;;
		*"$t_untrust"*)       bt_action "$(t "Device untrusted")" "$(t "Update failed")" untrust "$mac" ;;
		*"$t_forget"*)
			if bt_action "$(t "Device forgotten")" "$(t "Removal failed")" remove "$mac"; then
				rm -f -- "$state_file"
			fi
			;;
		*"$t_back"*) rm -f -- "$state_file" ;;
	esac
}

do_action() {
	local choice="$1" state mac
	state="$(cat "$state_file" 2>/dev/null)"
	if [[ $state == device:* ]]; then
		device_action "$choice" "${state#device:}"
		return
	fi

	local t_enable t_disable t_search t_stop t_refresh
	t_enable="$(t "Enable Bluetooth")"
	t_disable="$(t "Disable Bluetooth")"
	t_search="$(t "Search for devices")"
	t_stop="$(t "Stop scanning")"
	t_refresh="$(t "Refresh")"
	case "$choice" in
	*"$t_disable"*)
			stop_bg_scan
			if bt_action "" "$(t "Could not disable Bluetooth")" power off; then
				osd "$(t "Bluetooth off")" bluetooth-disabled-symbolic
				if ! wait_for_power no; then
					printf 'bluetooth: controller did not report Powered: no after power-off\n' >&2
					notify "$(t "Bluetooth did not confirm it was disabled")"
				fi
				rm -f -- "$state_file"
			fi
			;;
	*"$t_enable"*)
		command -v rfkill >/dev/null 2>&1 && rfkill unblock bluetooth >/dev/null 2>&1 || true
		for _ in {1..20}; do
			timeout 1s bluetoothctl show 2>/dev/null | grep -q '^Controller' && break
			sleep 0.1
		done
		if bt_action "" "$(t "Could not enable Bluetooth")" power on; then
				if wait_for_power yes; then
					osd "$(t "Bluetooth on")" bluetooth-active-symbolic
					start_bg_scan
				else
					printf 'bluetooth: controller did not report Powered: yes after power-on\n' >&2
					notify "$(t "Bluetooth did not confirm it was enabled")"
				fi
			fi
			;;
		*"$t_search"*)
			start_bg_scan
			notify "$(t "Scanning for nearby devices…")"
			;;
		*"$t_stop"*)
			stop_bg_scan
			# fallback stop if another client had started the scan; the error does not matter
			timeout 5s bluetoothctl scan off >/dev/null 2>&1 || true
			;;
		*"$t_refresh"*)
			local controller
			controller="$(timeout 2s bluetoothctl show 2>/dev/null)" || controller=""
			if [[ $(field Discovering "$controller") != yes ]] && ! is_bg_scanning; then
				start_bg_scan
			fi
			;;
		*)
			mac="$(lookup_device "$choice")"
			if valid_mac "$mac"; then
				printf 'device:%s\n' "$mac" > "$state_file"
			else
				printf 'bluetooth: selected device was not in the current list\n' >&2
				notify "$(t "Bluetooth device not found")"
			fi
			;;
	esac
}

print_device_menu() {
	local mac="$1" info name paired connected trusted
	if ! info="$(timeout 4s bluetoothctl info "$mac" 2>&1)"; then
		printf 'bluetooth: could not read device %s: %s\n' "$mac" "$info" >&2
		printf '\0prompt\x1f%s\n\0message\x1f%s\n' "$(t "Bluetooth")" "$(t "Could not read this device")"
		printf '  %s\n' "$(t "Back")"
		return
	fi
	name="$(field Name "$info")"
	[[ -n $name ]] || name="$mac"
	paired="$(field Paired "$info")"
	connected="$(field Connected "$info")"
	trusted="$(field Trusted "$info")"

	printf '\0prompt\x1f%s\n' "$(pango_escape "$name")"
	printf '\0message\x1f%s · %s\n' \
		"$([[ $connected == yes ]] && t "Connected" || t "Disconnected")" \
		"$([[ $paired == yes ]] && t "Paired" || t "Not paired")"
	printf '\0active\x1f%s\n' "$([[ $connected == yes ]] && printf '0')"
	printf '\0keep-selection\x1ftrue\n'
	printf '\0no-custom\x1ftrue\n'
	if [[ $connected == yes ]]; then
		printf '󰂲  %s\n' "$(t "Disconnect")"
	else
		printf '󰂯  %s\n' "$(t "Connect")"
	fi
	if [[ $paired == yes ]]; then
		printf '  %s\n' "$(t "Forget this device")"
	else
		printf '  %s\n' "$(t "Pair device")"
	fi
	if [[ $trusted == yes ]]; then
		printf '  %s\n' "$(t "Untrust device")"
	else
		printf '  %s\n' "$(t "Trust device")"
	fi
	printf '  %s\n' "$(t "Back")"
}

print_menu() {
	local controller powered discovering all_devices paired_devices connected_devices
	local line mac name safe_name state label idx count=0
	local -a labels active_rows

	if ! controller="$(timeout 2s bluetoothctl show 2>&1)" ||
		[[ ! $controller =~ ^Controller[[:space:]] ]]; then
		printf 'bluetooth: no controller available: %s\n' "${controller:-bluetoothctl timed out}" >&2
		printf '\0prompt\x1f%s\n\0message\x1f%s\n' "$(t "Bluetooth off")" "$(t "Enable Bluetooth to find devices")"
		printf '\0no-custom\x1ftrue\n'
		printf '󰂯  %s\n' "$(t "Enable Bluetooth")"
		return
	fi
	powered="$(field Powered "$controller")"
	discovering="$(field Discovering "$controller")"
	if [[ $powered != yes ]]; then
		rm -f -- "$state_file"
		printf '\0prompt\x1f%s\n' "$(t "Bluetooth off")"
		printf '\0message\x1f%s\n' "$(t "Enable Bluetooth to find devices")"
		printf '\0no-custom\x1ftrue\n'
		printf '󰂯  %s\n' "$(t "Enable Bluetooth")"
		return
	fi

	state="$(cat "$state_file" 2>/dev/null)"
	if [[ $state == device:* ]] && valid_mac "${state#device:}"; then
		print_device_menu "${state#device:}"
		return
	fi
	rm -f -- "$state_file"

	if ! all_devices="$(timeout 4s bluetoothctl devices 2>&1)"; then
		printf 'bluetooth: could not list devices: %s\n' "$all_devices" >&2
		printf '\0prompt\x1f%s\n\0message\x1f%s\n' "$(t "Bluetooth on")" "$(t "Could not read the device list")"
		printf '\0no-custom\x1ftrue\n%s\n' "$(t "Refresh")"
		return
	fi
	if ! paired_devices="$(timeout 4s bluetoothctl devices Paired 2>&1)"; then
		printf 'bluetooth: could not list paired devices: %s\n' "$paired_devices" >&2
		paired_devices=""
	fi
	if ! connected_devices="$(timeout 4s bluetoothctl devices Connected 2>&1)"; then
		printf 'bluetooth: could not list connected devices: %s\n' "$connected_devices" >&2
		connected_devices=""
	fi

	if [[ $discovering == yes ]] || is_bg_scanning; then
		labels=("󰂲  $(t "Stop scanning")" "  $(t "Refresh")" "󰂲  $(t "Disable Bluetooth")")
	else
		labels=("  $(t "Search for devices")" "  $(t "Refresh")" "󰂲  $(t "Disable Bluetooth")")
	fi
	active_rows=()
	: > "$devices_file"

	while IFS= read -r line; do
		[[ $line == Device\ * ]] || continue
		read -r _ mac name <<<"$line"
		valid_mac "$mac" || continue
		state="Available"
		if device_in_list "$mac" "$connected_devices"; then
			state="Connected"
		elif device_in_list "$mac" "$paired_devices"; then
			state="Paired"
		elif [[ -z $name ]] || is_mac_like_name "$name"; then
			continue
		fi
		[[ -n $name ]] || name="$mac"
		safe_name="$(pango_escape "$name")"
		idx=${#labels[@]}
		[[ $state == Connected ]] && active_rows+=("$idx")
		label="󰂯  $safe_name · $(t "$state")"
		labels+=("$label")
		printf '%s\x1f%s\n' "$label" "$mac" >> "$devices_file"
		count=$((count + 1))
	done <<<"$all_devices"

	printf '\0prompt\x1f%s\n' "$(t "Bluetooth on")"
	if (( count == 0 )); then
		if [[ $discovering == yes ]] || is_bg_scanning; then
			printf '\0message\x1f%s\n' "$(t "Scanning for devices · click Refresh")"
		else
			printf '\0message\x1f%s\n' "$(t "No named devices found · start a scan")"
		fi
	else
		printf '\0message\x1f%s\n' "$(t "Select a device to see its actions")"
	fi
	printf '\0active\x1f%s\n' "$(IFS=,; echo "${active_rows[*]}")"
	printf '\0keep-selection\x1ftrue\n'
	printf '\0no-custom\x1ftrue\n'
	printf '\0theme\x1fentry { placeholder: "%s"; }\n' "$(t "Search for devices")"
printf '%s\n' "${labels[@]}"
}

if [[ -n ${ROFI_RETV:-} ]]; then
	[[ $ROFI_RETV == 1 ]] && do_action "${1:-}"
	print_menu
	exit 0
fi

# Toggle / switch: close this menu or another open rofi
rofi_toggle '-show bluetooth'

rm -f -- "$state_file" "$devices_file"
exec rofi -show bluetooth -modes "bluetooth:$(readlink -f "$0")" \
    -hover-select \
	-theme "$theme" \
	-theme-str "entry { placeholder: \"$(t "Search for devices")\"; }" \
	-me-select-entry '' -me-accept-entry MousePrimary