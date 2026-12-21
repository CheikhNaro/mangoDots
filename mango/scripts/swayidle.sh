#!/usr/bin/env bash
# swayidle : verrouillage (300s), extinction écran (480s), veille (600s)

pkill -x -u "$UID" swayidle 2>/dev/null || true

dpms_off='for o in $(wlr-randr | awk "/^[^ ]/{print \$1}"); do wlr-randr --output "$o" --off; done'
dpms_on='for o in $(wlr-randr | awk "/^[^ ]/{print \$1}"); do wlr-randr --output "$o" --on; done'

exec swayidle -w \
	timeout 300 'prism-lock' \
	timeout 480 "$dpms_off" \
	resume "$dpms_on" \
	timeout 600 'prism-lock && sleep 0.3 && loginctl suspend' \
	before-sleep 'prism-lock'
