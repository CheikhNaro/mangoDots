#!/usr/bin/env bash
# swayidle : verrouillage (300s), extinction écran (480s), veille (600s)

pkill -x -u "$UID" swayidle 2>/dev/null || true

# Lance prism-lock en arrière-plan (une seule instance) pour ne pas bloquer swayidle -w
lock='pgrep -x -u "$(id -u)" prism-lock >/dev/null || { prism-lock & sleep 0.5; }'

# wlopm coupe seulement l'alimentation : la sortie reste dans la disposition
dpms_off="wlopm --off '*'"
dpms_on="wlopm --on '*'"

exec swayidle -w \
	timeout 300 "$lock" \
	timeout 480 "$dpms_off" \
	resume "$dpms_on" \
	timeout 600 'loginctl suspend' \
	before-sleep "$lock" \
	after-resume "$dpms_on"
