#!/usr/bin/env bash
# redistribute-tags.sh — réplique le comportement Umbriel "5 workspaces par écran".
#
# Convention (tag_num=5) : tags 1-5 = écran principal, tags 1-5 du secondaire =
# workspaces 6-10 (secondaire détecté DYNAMIQUEMENT — jamais codé en dur).
#
# Débranchement : Mango rehome les clients du secondaire sur l'écran restant,
# avec leurs tags 1-5 — INDISCERNABLES des tags du principal. Pour pouvoir les
# rendre au rebranchement, ce daemon maintient un REGISTRE (id, tag) des
# clients posés sur le secondaire :
#   - snapshot continu tant que le secondaire existe (événements mmsg + filet
#     périodique) ;
#   - au rebranchement, tout client du registre encore hors secondaire y est
#     renvoyé (`mmsg dispatch tagcrossmon,<tag>,<sec> client,<id>`).
#
# À l'inverse, un client du registre que l'utilisateur a volontairement posé
# ailleurs PENDANT le débranchement serait rattrapé au rebranchement : c'est
# exactement la sémantique Umbriel (les workspaces 6-10 "réapparaissent").

set -uo pipefail
STATE="${XDG_STATE_HOME:-$HOME/.local/state}/mango/redistribute-tags.tsv"

mons() { mmsg get all-monitors 2>/dev/null; }
monitor_signature() {
    jq -r '[.monitors[].name] | sort | join("|")' <<< "$1"
}

# (sec, prim) : principal = eDP-1 sinon premier écran (all-monitors est wrappé
# {"monitors":[...]}, pas de champ .primary) ; secondaire = autre écran.
detect() {
    local m="$1" prim sec
    prim=$(echo "$m" | jq -r '.monitors
        | (if any(.[]; .name == "eDP-1") then "eDP-1" else (.[0].name // "") end)' 2>/dev/null)
    prim=${prim:-$(echo "$m" | jq -r '.monitors[0].name // empty' 2>/dev/null)}
    sec=$(echo "$m" | jq -r --arg p "$prim" '.monitors | map(select(.name != $p))[0].name // empty' 2>/dev/null)
    printf '%s\t%s\n' "$sec" "$prim"
}

# secondaire présent → écrase le registre avec l'état courant (id, tag).
snapshot() {
    local sec="$1" tmp
    mkdir -p "$(dirname "$STATE")"
    tmp="$STATE.tmp"
    # all-clients est wrappé {"clients":[...]} ; .tags = liste d'entiers.
    mmsg get all-clients 2>/dev/null | jq -r --arg s "$sec" '
        .clients[]
        | select(.monitor == $s)
        | .id as $i | .tags[]? | "\($i)\t\(.)"' > "$tmp" 2>/dev/null \
        && mv -f "$tmp" "$STATE"
}

# secondaire revenu → rend au secondaire chaque client du registre qui
# existe encore et n'y est pas.
send_back() {
    local sec="$1" id tag
    [[ -s "$STATE" ]] || return 0
    local tmpids
    tmpids=$(mktemp) || return 0
    mmsg get all-clients 2>/dev/null | jq -r --arg s "$sec" '
        .clients[] | select(.monitor != $s) | .id' > "$tmpids" 2>/dev/null
    while IFS=$'\t' read -r id tag; do
        [[ -n "$id" && -n "$tag" ]] || continue
        grep -qx -- "$id" "$tmpids" || continue
        mmsg dispatch tagcrossmon,"$tag","$sec" client,"$id" 2>/dev/null
    done < "$STATE"
    rm -f "$tmpids"
}

# État initial.
IFS=$'\t' read -r sec _ <<< "$(detect "$(mons)")"
if [[ -n "$sec" ]]; then
    send_back "$sec"
    snapshot "$sec"
fi

previous_signature=$(monitor_signature "$(mons)")

# all-monitors est aussi notifié au changement d'écran actif : ne redistribuer
# les clients qu'en cas de changement réel de la liste des écrans.
mmsg watch all-monitors 2>/dev/null | while read -r _; do
    current_mons=$(mons)
    current_signature=$(monitor_signature "$current_mons")
    if [[ "$current_signature" != "$previous_signature" ]]; then
        previous_signature=$current_signature
        IFS=$'\t' read -r sec _ <<< "$(detect "$current_mons")"
    else
        continue
    fi
    if [[ -n "$sec" ]]; then
        send_back "$sec"
        snapshot "$sec"
    fi
done &

# Filet : snapshot périodique, pour ne pas rater les mouvements survenus
# entre deux événements mmsg.
while sleep 10; do
    IFS=$'\t' read -r sec _ <<< "$(detect "$(mons)")"
    [[ -n "$sec" ]] && snapshot "$sec"
done
