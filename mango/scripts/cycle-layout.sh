#!/usr/bin/env bash
# cycle-layout.sh — cycle de layout (Mod+Shift+F) + notification du layout actif.
#
# Mango n'affiche pas d'OSD de layout : on lit le layout du tag actif du
# moniteur sous le curseur (`mmsg get all-monitors` : champ .layout des tags,
# un SYMBOLE genre "DW") puis on le traduit en nom complet via
# `mmsg get layouts` ("DW" → "dwindle"), et on le notifie via notify-send
# (daemon de notifications Noctalia).

set -uo pipefail

mmsg dispatch switch_layout 2>/dev/null
sleep 0.15

# Moniteur sous le curseur ({"x":..,"y":..,"monitor":"HDMI-A-1"}).
MON=$(mmsg get cursorpos 2>/dev/null | jq -r '.monitor // empty' 2>/dev/null)
MON=${MON:-$(mmsg get all-monitors 2>/dev/null | jq -r '.monitors[0].name // empty' 2>/dev/null)}
[[ -n "$MON" ]] || { notify-send -t 1500 "" "Layout : ?"; exit 0; }

# Layout du tag actif de ce moniteur : un SYMBOLE ("DW", "S", "T"...).
SYM=$(mmsg get all-monitors 2>/dev/null | jq -r --arg m "$MON" '
    .monitors[] | select(.name == $m)
    | .tags[] | select(.is_active) | .layout
' 2>/dev/null | head -n1)

# Symbole → nom complet ("DW" → "dwindle").
LAYOUT=$(mmsg get layouts 2>/dev/null | jq -r --arg s "$SYM" '
    .layouts[] | select(.symbol == $s) | .name
' 2>/dev/null | head -n1)
LAYOUT=${LAYOUT:-$SYM}

# Nom avec majuscule initiale (dwindle → Dwindle)
LAYOUT_DISP=$(printf '%s' "${LAYOUT^}")

if [[ -n "$LAYOUT" ]]; then
    # x-canonical-private-synchronous : remplace la notif précédente au lieu d'empiler
    notify-send -t 1500 -h string:x-canonical-private-synchronous:mango-layout "" "Layout : $LAYOUT_DISP"
else
    notify-send -t 1500 "" "Layout : ?"
fi
