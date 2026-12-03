#!/bin/sh
# quickPaper — bascule l'instance résidente au lieu d'en lancer une seconde.
# On teste la présence via `ipc show` : le toggle lui-même ferme l'instance
# (Qt.quit), donc son code retour n'est pas fiable.
if qs ipc -c quickPaper show >/dev/null 2>&1; then
    qs ipc -c quickPaper call quickPaper toggle >/dev/null 2>&1
    exit 0
fi
# -n : garde-fou si une instance est déjà en cours de démarrage.
exec qs -n -c quickPaper
