#!/usr/bin/env bash
# spicetify-deferred-apply.sh — remplace le post_hook bloquant du template
# communautaire spicetify dans le pipeline de thème Noctalia.
#
# Problème : `spicetify apply` coûte ~6 s, le template l'exécute avec
# hook_async = false sur DEUX entrées (~12 s), et Noctalia attend ses hooks avant
# d'appliquer le changement de thème suivant → les changements de fond rapprochés
# se suivent dans la file et les couleurs mettent 10-12 s à arriver.
#
# Solution : le hook rentre immédiatement (il ne pose qu'une demande), et un seul
# worker détaché, sérialisé par flock, applique la DERNIÈRE palette en date ~2 s
# après le dernier changement. Les applications non-Spotify ne sont plus retenues.
#
# Utilisation : post_hook = "~/.config/noctalia/scripts/spicetify-deferred-apply.sh"
set -u

req="${XDG_RUNTIME_DIR:-/tmp}/noctalia-spicetify.request"
lock="${XDG_RUNTIME_DIR:-/tmp}/noctalia-spicetify.lock"

if [ "${1:-}" = "--worker" ]; then
    # Un seul worker à la fois ; les demandes arrivées pendant l'attente ou
    # pendant l'apply sont reprises tant que le fichier request existe.
    exec 9>"$lock"
    flock 9
    while [ -f "$req" ]; do
        rm -f "$req"
        sleep 2                       # fusionne les changements rapprochés
        [ -f "$req" ] && continue     # nouveau fond pendant l'attente → on re-attend
        command -v spicetify >/dev/null 2>&1 || exit 0
        spicetify -q apply --no-restart
    done
    exit 0
fi

# Croisement verrouillé : chaque appel écrit sa demande AVANT de tenter de prendre
# le lock, et le worker qui prend le lock revérifie la demande APRÈS l'avoir pris.
# Aucune demande ne peut rester orpheline.
: > "$req"
setsid -f "$0" --worker >/dev/null 2>&1 < /dev/null
