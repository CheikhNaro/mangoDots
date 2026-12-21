#!/usr/bin/env bash
set -euo pipefail

pgrep -x swayosd-server >/dev/null 2>&1 || exit 0
pkill -x swayosd-server

for _ in {1..20}; do
	pgrep -x swayosd-server >/dev/null 2>&1 || break
	sleep 0.05
done

if pgrep -x swayosd-server >/dev/null 2>&1; then
	printf 'restart-swayosd: server did not stop\n' >&2
	exit 1
fi

setsid -f swayosd-server 9>&- >/dev/null 2>&1 </dev/null
