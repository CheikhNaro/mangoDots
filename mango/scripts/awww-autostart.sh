#!/usr/bin/env bash
# awww-autostart.sh — démarre awww-daemon sans restauration instantanée,
# puis réaffiche le dernier wallpaper avec un fondu.

set -u

awww-daemon --no-cache >/dev/null 2>&1 &
sleep 0.4

img=$(tr '\0' '\n' < "$(ls ~/.cache/awww/*/* 2>/dev/null | head -1)" | tail -n1)
[ -f "$img" ] || exit 0

awww img --transition-step 255 --transition-type any --transition-duration 1 "$img"
