#!/usr/bin/env bash
# Presse-papiers rofi : cliphist + aperçu à droite + collage direct.
#   Entrée / clic : coller        Ctrl+Entrée : lire tout le contenu
#   Ctrl+D, Suppr ou bouton : supprimer   Ctrl+Maj+D : mode sélection
#   En mode sélection : Entrée / clic coche, Ctrl+D, Suppr ou le bouton supprime,
#   Ctrl+Maj+D ou Échap quitte le mode.
#   Le mode sélection change sans fermer la fenêtre.
# Lancement immédiat : la liste s'affiche tout de suite avec les aperçus déjà
# en cache ; les aperçus manquants sont générés en arrière-plan.
src="${BASH_SOURCE[0]}"
[[ $src == /* ]] || src="$PWD/$src"
DIR="${src%/*}"
ROFI_CONFIG_DIR="${ROFI_CONFIG_DIR:-${DIR%/*}}"

# Appelé par wl-paste --watch : enregistre la copie puis pré-rend son aperçu
# en arrière-plan, pour qu'il soit prêt avant même d'ouvrir le menu.
if [[ ${1:-} == --store ]]; then
	cliphist store || exit 0
	setsid -f "$src" --prerender >/dev/null 2>&1 </dev/null
	exit 0
fi
# shellcheck source=/dev/null
source "$ROFI_CONFIG_DIR/scripts/lib/settings.sh"
cache="${XDG_CACHE_HOME:-$HOME/.cache}/rofi/clipboard"
max=500 # nombre d'entrées affichées

# ---------- Liste (mode script : la fenêtre reste ouverte) ----------
print_list() {
	local id img label box
	printf '\0use-hot-keys\x1ftrue\n'
	printf '\0no-custom\x1ftrue\n'
	printf '\0keep-selection\x1ftrue\n' # garde la position
	printf '\0keep-filter\x1ftrue\n'    # garde la recherche
	printf '\0theme\x1fentry { placeholder: "󰅍 %s"; }\n' "$(t "Clipboard")"
	printf '\0theme\x1fbutton-delete { str: "󰆴 %s"; }\n' "$(t "Delete")"
	while IFS=$'\t' read -r id img label; do
		box=""
		if (( CLIP_SELECTING )); then
			box="󰝣  "
			grep -qxF -- "$id" "$CLIP_STATE/sel" && box="  "
		fi
		printf '%s\0icon\x1f%s\x1finfo\x1f%s\n' "$box$label" "$img" "$id"
	done <"$CLIP_STATE/list"
}

toggle_selected() {
	if grep -qxF -- "$1" "$CLIP_STATE/sel"; then
		sed -i "/^$1\$/d" "$CLIP_STATE/sel"
	else
		printf '%s\n' "$1" >>"$CLIP_STATE/sel"
	fi
}

delete_entry() {
	printf '%s\t\n' "$1" | cliphist delete
	sed -i "/^$1\t/d" "$CLIP_STATE/list"
}

# ne rien afficher ferme rofi ; le script principal lit alors l'action
leave() {
	printf '%s %s\n' "$1" "$ROFI_INFO" >"$CLIP_STATE/act"
	printf '%s' "${ROFI_INPUT:-}" >"$CLIP_STATE/query"
	exit 0
}

# le mode est gardé dans un fichier : rofi reste ouvert d'un appel à l'autre
set_selecting() {
	CLIP_SELECTING=$1
	printf '%s' "$1" >"$CLIP_STATE/mode"
	: >"$CLIP_STATE/sel"
}

delete_checked() {
	local id ids
	[ -s "$CLIP_STATE/sel" ] || return 1
	mapfile -t ids <"$CLIP_STATE/sel"
	for id in "${ids[@]}"; do delete_entry "$id"; done
	set_selecting 0
}

if [ -n "${ROFI_RETV:-}" ] && [ -n "${CLIP_STATE:-}" ]; then
	CLIP_SELECTING="$(cat "$CLIP_STATE/mode" 2>/dev/null)"
	case $ROFI_RETV in
		1) # Entrée / clic : coche, ou colle
			(( CLIP_SELECTING )) || leave paste
			toggle_selected "$ROFI_INFO" ;;
		10) leave read ;;
		11|13) # Ctrl+D, Suppr (11) ou bouton (13) : supprime
			if (( CLIP_SELECTING )); then
				delete_checked
			elif [ -n "${ROFI_INFO:-}" ]; then
				delete_entry "$ROFI_INFO"
			fi ;;
		12) set_selecting $(( ! CLIP_SELECTING )) ;; # Ctrl+Maj+D
		14) # Échap : quitte le mode, sinon ferme (liste vide)
			(( CLIP_SELECTING )) || exit 0
			set_selecting 0 ;;
	esac
	print_list
	exit 0
fi

for cmd in rofi cliphist wl-copy wtype pango-view; do
	command -v "$cmd" >/dev/null || { notify-send "$(t "Clipboard")" "$(t "Missing command: %s" "$cmd")"; exit 1; }
done
convert_cmd="$(command -v magick || command -v convert)" || exit 1

fg="#e6e6e6"

# même bascule opaque/transparent que le launcher (lecture sans fork)
style=""
style_file="${XDG_CACHE_HOME:-$HOME/.cache}/rofi-style"
[ -r "$style_file" ] && IFS= read -r style <"$style_file"
theme_args=()
if [ "$style" = off ]; then
	opaque=""
	while IFS= read -r cline; do
		if [[ $cline =~ ^[[:space:]]*(bg|bg-alt):[[:space:]]*(#[0-9a-fA-F]{6}) ]]; then
			opaque+="${BASH_REMATCH[1]}: ${BASH_REMATCH[2]}ff; "
		fi
	done <"$ROFI_CONFIG_DIR/colors.rasi"
	[ -n "$opaque" ] && theme_args=(-theme-str "* { $opaque }")
fi

if [ ! -d "$cache" ]; then
	mkdir -p "$cache" && chmod 700 "$cache"
fi
# Texte -> image carrée, avec retour à la ligne (rofi ne le fait pas)
render_text() {
	local line="$1" out="$2" tmp
	# fichiers cachés : ignorés par le nettoyage du cache pendant le rendu
	tmp="$cache/.$BASHPID-${out##*/}"
	printf '%s' "$line" | cliphist decode | head -c 4000 | head -n 40 | expand -t 4 |
		iconv -f utf-8 -t utf-8 -c >"$tmp.txt"
	pango-view --no-display -q --font="JetBrainsMono Nerd Font 14px" --pixels --dpi=72 \
		--width=420 --wrap=word-char --margin=0 --foreground="$fg" --background=transparent \
		-o "$tmp.raw.png" "$tmp.txt" 2>/dev/null &&
		"$convert_cmd" "$tmp.raw.png" -background none -gravity northwest -extent 420x420 "$tmp" &&
		mv -f -- "$tmp" "$out" # jamais d'aperçu à moitié écrit
	rm -f "$tmp" "$tmp.txt" "$tmp.raw.png"
}

decode_image() {
	local line="$1" out="$2" tmp
	tmp="$cache/.$BASHPID-${out##*/}"
	printf '%s' "$line" | cliphist decode >"$tmp" 2>/dev/null &&
		[ -s "$tmp" ] && mv -f -- "$tmp" "$out"
	rm -f "$tmp"
}

# génère les aperçus restants, 4 à la fois, en arrière-plan
render_rest() {
	(
		sleep 0.12 # laisse rofi s'afficher avant de lancer le rendu
		exec 9>"$cache/.lock"
		flock 9
		n=0
		for i in "${!todo_out[@]}"; do
			[ -s "${todo_out[i]}" ] && continue
			if [[ ${todo_kind[i]} == image ]]; then
				decode_image "${todo_line[i]}" "${todo_out[i]}" &
			else
				render_text "${todo_line[i]}" "${todo_out[i]}" &
			fi
			(( ++n % 4 == 0 )) && wait
		done
		wait
	) >/dev/null 2>&1 </dev/null &
}

binary='\[\[ binary data .* (png|jpe?g|bmp|gif|webp) ([0-9]+x[0-9]+) \]\]'

# Pré-rendu au moment de la copie : les aperçus des nouvelles entrées sont
# déjà en cache quand le menu s'ouvre (aucune attente liée au rendu).
if [[ ${1:-} == --prerender ]]; then
	while IFS=$'\t' read -r id rest; do
		[ -n "$id" ] || continue
		if [[ $rest =~ $binary ]]; then
			img="$cache/$id.${BASH_REMATCH[1]}"
			[ -s "$img" ] || decode_image "$id"$'\t'"$rest" "$img"
		else
			img="$cache/$id-v2-${fg#\#}.png"
			[ -s "$img" ] || render_text "$id"$'\t'"$rest" "$img"
		fi
	done < <(cliphist list 2>/dev/null | head -n 3)
	exit 0
fi

# (re)lit l'historique : appelé au lancement et après chaque suppression
load_entries() {
	labels=() previews=()
	local line id img f all_lines=()
	local todo_line=() todo_out=() todo_kind=()
	if [ -n "${1:-}" ]; then
		mapfile -t all_lines <"$1"
	else
		mapfile -t all_lines < <(cliphist list)
	fi
	lines=("${all_lines[@]:0:max}")
	for line in "${lines[@]}"; do
		id="${line%%$'\t'*}"
		if [[ ${line#*$'\t'} =~ $binary ]]; then
			labels+=("󰋩  $(t "Image") ${BASH_REMATCH[2]}")
			img="$cache/$id.${BASH_REMATCH[1]}"
			if [ ! -s "$img" ]; then
				todo_kind+=(image) todo_line+=("$line") todo_out+=("$img")
			fi
		else
			labels+=("${line#*$'\t'}")
			img="$cache/$id-v2-${fg#\#}.png"
			if [ ! -s "$img" ]; then
				todo_kind+=(text) todo_line+=("$line") todo_out+=("$img")
			fi
		fi
		previews+=("$img")
	done

	# supprime les aperçus des entrées qui ne sont plus affichées
	local -A keep=()
	for f in "${previews[@]}"; do keep["$f"]=1; done
	for f in "$cache"/*; do
		[ -e "$f" ] || continue
		[[ -n ${keep["$f"]+x} ]] || rm -f -- "$f"
	done
	unset keep
	(( ${#todo_out[@]} )) && render_rest
}

# État de la session rofi, créé avant le chargement pour lancer en parallèle
# la détection de la fenêtre active et la lecture de cliphist.
self="$src"
export CLIP_STATE
CLIP_STATE="$(mktemp -d "${XDG_RUNTIME_DIR:-/tmp}/rofi-clip.XXXXXX")" || exit 1
trap 'rm -rf -- "$CLIP_STATE"' EXIT
: >"$CLIP_STATE/sel"
printf 0 >"$CLIP_STATE/mode"

# fenêtre active avant rofi : un terminal colle avec Ctrl+Maj+V
( mmsg get focusing-client 2>/dev/null | jq -r '.appid // empty' >"$CLIP_STATE/app" ) &
app_job=$!
( cliphist list >"$CLIP_STATE/raw" 2>/dev/null ) &
list_job=$!

# Toggle / switch: close this menu or another open rofi (pendant ce temps,
# cliphist et la détection de la fenêtre active tournent en arrière-plan).
rofi_toggle 'clipboard.rasi'

wait "$list_job" 2>/dev/null || true
load_entries "$CLIP_STATE/raw"
wait "$app_job" 2>/dev/null || true
app="$(<"$CLIP_STATE/app" 2>/dev/null)"
[ "${#lines[@]}" -gt 0 ] || { notify-send "$(t "Clipboard")" "$(t "History empty")"; exit 0; }

common=(-dmenu -i -no-sort -me-select-entry '' -me-accept-entry MousePrimary
	-theme "$ROFI_CONFIG_DIR/modules/clipboard.rasi" "${theme_args[@]}"
	-theme-str "entry { placeholder: \"󰅍 $(t "Clipboard")\"; }"$'\n'"button-delete { str: \"󰆴 $(t "Delete")\"; }"
	# libère Ctrl+Entrée, Ctrl+D et Suppr, pris par défaut par rofi
	-kb-accept-custom '' -kb-remove-char-forward '')

row=0 query=""
while true; do
	for i in "${!lines[@]}"; do
		printf '%s\t%s\t%s\n' "${lines[i]%%$'\t'*}" "${previews[i]}" "${labels[i]}"
	done >"$CLIP_STATE/list"
	rm -f "$CLIP_STATE/act" "$CLIP_STATE/query"
	rofi -show clip "${common[@]:1}" -modes "clip:bash \"$self\"" -show-icons \
		-selected-row "$row" -filter "$query" \
		-kb-custom-1 Control+Return -kb-custom-2 'Control+d,Delete' -kb-custom-3 Control+D \
		-kb-cancel 'Control+g,Control+bracketleft' -kb-custom-5 Escape

	[ -s "$CLIP_STATE/act" ] || exit 0 # Échap ou clic à l'extérieur
	read -r action id <"$CLIP_STATE/act"
	query="$(<"$CLIP_STATE/query" 2>/dev/null)"
	load_entries # tient compte des suppressions faites dans la fenêtre
	(( ${#lines[@]} )) || { notify-send "$(t "Clipboard")" "$(t "History empty")"; exit 0; }
	for i in "${!lines[@]}"; do
		[[ ${lines[i]%%$'\t'*} == "$id" ]] && { row=$i; break; }
	done
	(( row < ${#lines[@]} )) || row=$(( ${#lines[@]} - 1 ))

	case $action in
		paste) break ;;
		read) # lecture complète, défilable ; Entrée colle, Échap revient
			[[ ${previews[row]} == *-"${fg#\#}".png ]] || continue
			printf '%s' "${lines[row]}" | cliphist decode | expand -t 4 | fold -s -w 72 |
				rofi "${common[@]}" -format i -theme-str '
					mainbox { children: [ "imagebox" ]; }
					button-delete { enabled: false; }
					imagebox { expand: true; border-radius: 14px; }
					listview { lines: 16; spacing: 0px; }
					element { padding: 1px 8px; }' >/dev/null && break ;;
	esac
done

printf '%s' "${lines[row]}" | cliphist decode | wl-copy
sleep 0.15 # laisse le focus revenir à la fenêtre
case "${app,,}" in
	kitty|foot|footclient|alacritty|*wezterm*|*ghostty*|*konsole*|*terminal*)
		wtype -M ctrl -M shift -k v -m shift -m ctrl ;;
	*)  wtype -M ctrl -k v -m ctrl ;;
esac
