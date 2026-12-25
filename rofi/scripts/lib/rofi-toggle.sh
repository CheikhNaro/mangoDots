#!/usr/bin/env bash
# Shared toggle/switch helper for rofi applets.
#
# Usage: rofi_toggle "<unique substring of this menu's rofi command line>"
#
# - Launched from the control center (ROFI_FROM_CONTROL_CENTER=1): no-op,
#   the control center already handles closing itself.
# - No rofi running: returns immediately so the caller opens its menu.
# - Rofi already showing THIS menu (marker found in rofi's cmdline): closes
#   it and exits 0 (toggle off).
# - Another rofi menu is open: closes it, waits until it is gone, then
#   returns so the caller opens its own menu in one keypress (switch).
# Source this file, do not execute it.

rofi_menu_open_with() {
	local marker="$1" pid pids cmdline
	pids="$(pgrep -x rofi 2>/dev/null || true)"
	for pid in $pids; do
		cmdline="$(tr '\0' ' ' <"/proc/$pid/cmdline" 2>/dev/null || true)"
		[[ $cmdline == *"$marker"* ]] && return 0
	done
	return 1
}

rofi_toggle() {
	local marker="${1:?rofi_toggle: missing marker}"

	[[ ${ROFI_FROM_CONTROL_CENTER:-} == 1 ]] && return 0
	pgrep -x rofi >/dev/null 2>&1 || return 0

	if rofi_menu_open_with "$marker"; then
		pkill -x rofi 2>/dev/null || true
		exit 0
	fi

	pkill -x rofi 2>/dev/null || true
	local _
	for _ in {1..50}; do
		pgrep -x rofi >/dev/null 2>&1 || break
		sleep 0.02
	done
	return 0
}
