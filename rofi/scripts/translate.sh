#!/usr/bin/env bash
## Rofi : traduction DeepL (mode dmenu)

ROFI_CONFIG_DIR="${ROFI_CONFIG_DIR:-$HOME/.config/rofi}"
# shellcheck source=/dev/null
source "$ROFI_CONFIG_DIR/scripts/lib/settings.sh"

theme="$ROFI_CONFIG_DIR/modules/translate.rasi"
key_file="${XDG_CONFIG_HOME:-$HOME/.config}/deepl/api_key"
lang_file="${XDG_CACHE_HOME:-$HOME/.cache}/rofi/translate-lang"
# Pour ajouter une langue : son code DeepL dans langs, son nom dans names
langs=(FR EN-US EN-GB AR ES DE IT PT-BR PT-PT NL TR RU ZH JA KO PL ID SV)
declare -A names=(
	[FR]="Français" [EN-US]="Anglais (US)" [EN-GB]="Anglais (UK)" [AR]="Arabe"
	[ES]="Espagnol" [DE]="Allemand" [IT]="Italien" [PT-BR]="Portugais (Brésil)"
	[PT-PT]="Portugais (Portugal)" [NL]="Néerlandais" [TR]="Turc" [RU]="Russe"
	[ZH]="Chinois" [JA]="Japonais" [KO]="Coréen" [PL]="Polonais"
	[ID]="Indonésien" [SV]="Suédois"
)

# seulement au lancement, pas quand rofi rappelle le script
[ -n "${ROFI_RETV:-}" ] || rofi_toggle 'modules/translate.rasi'

mkdir -p "${lang_file%/*}"
target="$(cat "$lang_file" 2>/dev/null)"
[[ -n $target && -n ${names[$target]:-} ]] || target=FR
source_text=""
result=""
detected=""
info=""

# Chaîne utilisable dans une propriété rasi
quote() {
	local s="${1//$'\r'/}"
	s="${s//$'\t'/ }"
	s="${s//\\/\\\\}"
	s="${s//\"/\\\"}"
	s="${s//$'\n'/\\n}"
	printf '"%s"' "$s"
}

# 8 lignes au maximum, pour que la fenêtre garde une hauteur fixe
preview() {
	local lines
	mapfile -t lines < <(wrap "$1")
	(( ${#lines[@]} > 8 )) && lines=("${lines[@]:0:7}" "… (voir « Lire en entier »)")
	printf '%s\n' "${lines[@]}"
}

# Code de langue détecté -> code utilisable comme cible
as_target() {
	case "$1" in
		EN) echo EN-US ;;
		PT) echo PT-BR ;;
		*)  echo "$1" ;;
	esac
}

# Coupe $1 en lignes de 40 caractères, aux espaces quand c'est possible
wrap() {
	local line cut w="${2:-40}"
	while IFS= read -r line || [ -n "$line" ]; do
		while (( ${#line} > w )); do
			cut="${line:0:w+1}"
			if [[ $cut == *" "* ]]; then cut="${cut% *}"; else cut="${line:0:w}"; fi
			printf '%s\n' "$cut"
			line="${line:${#cut}}"
			line="${line# }"
		done
		printf '%s\n' "$line"
	done <<<"$1"
}

notify() { notify-send "Traduction" "$1" 2>/dev/null || true; }

open_web() {
	local code="${target%%-*}" encoded
	# "/" doit être précédé d'un "\" dans l'URL de DeepL
	encoded="$(jq -rn --arg t "$1" '$t | gsub("/"; "\\/") | @uri')"
	xdg-open "https://www.deepl.com/translator#auto/${code,,}/$encoded" >/dev/null 2>&1 &
}

# Remplit $result et $info
translate() {
	local key host body response code
	result=""
	key="$(tr -d '[:space:]' <"$key_file" 2>/dev/null)"
	if [ -z "$key" ]; then
		open_web "$source_text"
		exit 0
	fi
	host=api.deepl.com
	[[ $key == *:fx ]] && host=api-free.deepl.com
	body="$(jq -n --arg t "$source_text" --arg l "$target" '{text: [$t], target_lang: $l}')"
	if ! response="$(curl -sS --max-time 10 -w '\n%{http_code}' \
		-H @<(printf 'Authorization: DeepL-Auth-Key %s\n' "$key") \
		-H 'Content-Type: application/json' \
		--data-binary "$body" "https://$host/v2/translate" 2>/dev/null)"; then
		info="Pas de réponse de DeepL (vérifie la connexion)"
		return
	fi
	code="${response##*$'\n'}"
	response="${response%$'\n'*}"
	case "$code" in
		200) result="$(jq -r '.translations[0].text' <<<"$response")"
		     detected="$(jq -r '.translations[0].detected_source_language' <<<"$response")"
		     info="" ;;
		403) info="Clé API refusée" ;;
		456) info="Quota de caractères épuisé" ;;
		429) info="Trop de requêtes, réessaie" ;;
		*)   info="Erreur DeepL (HTTP $code)" ;;
	esac
}

# ---------- Mode script : rofi reste ouvert et rappelle ce script ----------
save_state() { declare -p source_text result detected info target view >"$TR_STATE"; }

esc() {
	local s="${1//$'\r'/}"
	s="${s//&/\&amp;}"
	s="${s//</\&lt;}"
	s="${s//>/\&gt;}"
	printf '%s' "${s//$'\n'/\&#10;}" # une option rofi tient sur une ligne
}

row() { printf '%s\0info\x1f%s\x1fpermanent\x1ftrue\n' "$2" "$1"; }

print_menu() {	# $1 = ligne sélectionnée
	local from="Texte d'origine" code i n accent
	if [ -n "$detected" ]; then
		code="$(as_target "$detected")"
		from="${names[$code]:-$detected}"
	fi
	accent="$(sed -n 's/^[[:space:]]*accent:[[:space:]]*\(#[0-9a-fA-F]\{6\}\).*/\1/p' "$ROFI_CONFIG_DIR/colors.rasi" | head -n1)"
	accent="${accent:-#ffb3b3}"

	printf '\0use-hot-keys\x1ftrue\n'
	printf '\0keep-selection\x1ftrue\n'
	printf '\0new-selection\x1f%s\n' "${1:-0}"
	printf '\0prompt\x1fDeepL\n'
	printf '\0message\x1f<span foreground="%s">%s</span>&#10;%s&#10;&#10;<span foreground="%s">%s</span>&#10;%s\n' \
		"$accent" "$(esc "$from")" \
		"$(esc "$(preview "${source_text:-Tape un texte puis Entrée (vide = presse-papiers)}")")" \
		"$accent" "$(esc "${names[$target]}")" \
		"$(esc "$(preview "${result:-${info:-La traduction s’affiche ici}}")")"

	case "$view" in
		langs)
			printf '%s\0info\x1fback\n' "← Retour"
			for code in "${langs[@]}"; do
				printf '%s\0info\x1f%s\n' "${names[$code]}" "$code"
			done ;;
		read)
			row back "← Retour"
			i=0
			while IFS= read -r n; do
				printf '%s\0info\x1fcopy\n' "${n:- }"
			done < <(wrap "$result" 24) ;;   # colonne de gauche, plus étroite
		*)
			row translate "󰗊  Traduire"
			row langs "󰇧  Vers : ${names[$target]}"
			row read "󰈈  Lire en entier"
			row web "󰖟  Ouvrir sur DeepL" ;;
	esac
}

copy_result() {	# ne rien afficher ensuite ferme rofi
	printf '%s' "$result" | wl-copy >/dev/null 2>&1
	notify "Copié dans le presse-papiers"
	exit 0
}

if [ -n "${ROFI_RETV:-}" ]; then
	# shellcheck source=/dev/null
	source "$TR_STATE"
	selected=0
	action="${ROFI_INFO:-}"
	typed="${ROFI_INPUT:-}"
	case $ROFI_RETV in
		0)	action="" ;;
		2)	action=translate typed="$1" ;; # texte libre
		10)	[ -n "$result" ] && copy_result
			info="Aucune traduction à copier" action="" ;;
		11)	code="$(as_target "$detected")"
			if [ -n "$result" ] && [ -n "${names[$code]:-}" ]; then
				tmp="$source_text"; source_text="$result"; result="$tmp"
				detected="${target%%-*}"
				target="$code"
				printf '%s' "$target" >"$lang_file"
			else
				info="Rien à inverser" result=""
			fi
			action="" view=main ;;
	esac

	case "$action" in
		"")	;;
		translate)
			if [ -n "$typed" ]; then
				source_text="$typed"
			else
				source_text="$(wl-paste --no-newline --type text 2>/dev/null)"
			fi
			result="" detected=""
			if [ -z "$source_text" ]; then info="Rien à traduire"; else translate; fi ;;
		langs)	view=langs ;;
		read)	if [ -n "$result" ]; then view=read; else info="Aucune traduction à lire" selected=2; fi ;;
		web)	[ -n "$source_text" ] || source_text="$(wl-paste --no-newline --type text 2>/dev/null)"
			open_web "$source_text"
			exit 0 ;;
		back)	view=main ;;
		copy)	copy_result ;;
		*)	# code de langue choisi
			if [ -n "${names[$action]:-}" ]; then
				target="$action" view=main selected=1
				printf '%s' "$target" >"$lang_file"
				[ -n "$source_text" ] && translate
			fi ;;
	esac
	save_state
	print_menu "$selected"
	exit 0
fi

self="$(readlink -f "${BASH_SOURCE[0]}")"
export TR_STATE
TR_STATE="$(mktemp "${XDG_RUNTIME_DIR:-/tmp}/rofi-translate.XXXXXX")" || exit 1
trap 'rm -f -- "$TR_STATE"' EXIT
view=main
save_state

rofi -show DeepL -modes "DeepL:bash $self" -theme "$theme" \
	-me-select-entry '' -me-accept-entry MousePrimary -i -no-sort