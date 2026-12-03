#!/usr/bin/env bash
# ws.sh view|move N — workspaces 1-5 = écran principal, 6-10 = écran secondaire.
#
# tag_num=5 : chaque moniteur a mécaniquement ses tags 1-5. Les "workspaces"
# 6-10 SONT les tags 1-5 du second écran : ws.sh traduit N ∈ 6..10 en
# tag N-5 du secondaire, détecté DYNAMIQUEMENT à chaque appel (jamais codé en
# dur). Le principal est eDP-1, sinon le premier écran.
#
# Secondaire absent : les workspaces 6-10 n'existent pas (comportement Umbriel
# "les workspaces disparaissent") → la touche ne fait rien. Les fenêtres de la
# session débranchée deviennent momentanément inatteignables ;
# redistribute-tags.sh les renvoie sur le secondaire au rebranchement.

set -uo pipefail
[[ $# -eq 2 ]] || exit 1
mode="$1"; N="$2"
[[ "$mode" == "view" || "$mode" == "move" ]] || exit 1
[[ "$N" =~ ^[0-9]+$ ]] && (( N >= 1 && N <= 10 )) || exit 1

mons=$(mmsg get all-monitors 2>/dev/null)
[[ -n "$mons" ]] || exit 0

# Principal : eDP-1, sinon premier écran (all-monitors est wrappé
# {"monitors":[...]}, pas de champ .primary).
prim=$(echo "$mons" | jq -r '.monitors
    | (if any(.[]; .name == "eDP-1") then "eDP-1" else (.[0].name // "") end)' 2>/dev/null)
prim=${prim:-$(echo "$mons" | jq -r '.monitors[0].name // empty' 2>/dev/null)}
[[ -n "$prim" ]] || exit 0

# Secondaire : premier écran ≠ principal.
sec=$(echo "$mons" | jq -r --arg p "$prim" '.monitors | map(select(.name != $p))[0].name // empty' 2>/dev/null)

# Workspaces 1-5 → tag N du principal ; 6-10 → tag N-5 du secondaire.
if (( N <= 5 )); then
    T="$N"; DEST="$prim"
else
    T=$(( N - 5 )); DEST="$sec"
fi
[[ -n "$DEST" ]] || exit 0

if [[ "$mode" == "view" ]]; then
    mmsg dispatch viewcrossmon,"$T","$DEST"
else
    mmsg dispatch tagcrossmon,"$T","$DEST"
fi
