#!/usr/bin/env bash
# spotify-live-apply.sh — copie la palette matugen dans le dossier xpui de
# Spotify, à côté de l'app, pour que le thème spicetify "Matugen" la lise en
# direct (theme.js la recharge toutes les quelques secondes, sans redémarrage).
#
# Lit le fichier rendu par matugen et l'installe dans chaque installation de
# Spotify trouvée : paquet natif (/usr/share, /opt, ~/.local/share) et Flatpak
# (utilisateur et système).
set -u

src="${XDG_CACHE_HOME:-$HOME/.cache}/matugen/spicetify-live.json"
[ -f "$src" ] || exit 0

targets=(
    "/usr/share/spotify/Apps/xpui"
    "/opt/spotify/Apps/xpui"
    "$HOME/.local/share/spotify/Apps/xpui"
)

# Flatpak : .../com.spotify.Client/<arch>/<branch>/active/files/extra/share/spotify/Apps/xpui
for base in "$HOME/.local/share/flatpak/app/com.spotify.Client" \
            "/var/lib/flatpak/app/com.spotify.Client"; do
    [ -d "$base" ] || continue
    while IFS= read -r dir; do
        targets+=("$dir")
    done < <(find "$base" -type d -path "*/active/files/extra/share/spotify/Apps/xpui" 2>/dev/null)
done

for dir in "${targets[@]}"; do
    [ -d "$dir" ] || continue
    cp -- "$src" "$dir/matugen-colors.json" 2>/dev/null || true
done
