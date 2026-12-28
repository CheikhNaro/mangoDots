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
	[FR]="French" [EN-US]="English (US)" [EN-GB]="English (UK)" [AR]="Arabic"
	[ES]="Spanish" [DE]="German" [IT]="Italian" [PT-BR]="Portuguese (Brazil)"
	[PT-PT]="Portuguese (Portugal)" [NL]="Dutch" [TR]="Turkish" [RU]="Russian"
	[ZH]="Chinese" [JA]="Japanese" [KO]="Korean" [PL]="Polish"
	[ID]="Indonesian" [SV]="Swedish"
)
lname() { t "${names[$1]:-$1}"; }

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
	(( ${#lines[@]} > 8 )) && lines=("${lines[@]:0:7}" "$(t "… (see Read in full)")")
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

notify() { notify-send "$(t "Translation")" "$1" 2>/dev/null || true; }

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
		tvar info "No response from DeepL (check connection)"
		return
	fi
	code="${response##*$'\n'}"
	response="${response%$'\n'*}"
	case "$code" in
		200) result="$(jq -r '.translations[0].text' <<<"$response")"
		     detected="$(jq -r '.translations[0].detected_source_language' <<<"$response")"
		     info="" ;;
		403) tvar info "API key rejected" ;;
		456) tvar info "Character quota exhausted" ;;
		429) tvar info "Too many requests, try again" ;;
		*)   tvar info "DeepL error (HTTP %s)" "$code" ;;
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
	local from code i n accent src_hint dst_hint src_view dst_view target_name
	tvar from "Original text"
	if [ -n "$detected" ]; then
		code="$(as_target "$detected")"
		from="$(lname "$code")"
	fi
	accent="$(sed -n 's/^[[:space:]]*accent:[[:space:]]*\(#[0-9a-fA-F]\{6\}\).*/\1/p' "$ROFI_CONFIG_DIR/colors.rasi" | head -n1)"
	accent="${accent:-#ffb3b3}"

	printf '\0use-hot-keys\x1ftrue\n'
	printf '\0keep-selection\x1ftrue\n'
	printf '\0new-selection\x1f%s\n' "${1:-0}"
	tvar src_hint "Type text then Enter (empty = clipboard)"
	tvar dst_hint "Translation appears here"
	target_name="$(lname "$target")"
	src_view="$(preview "${source_text:-$src_hint}")"
	dst_view="$(preview "${result:-${info:-$dst_hint}}")"
	printf '\0prompt\x1fDeepL\n'
	printf '\0theme\x1fentry { placeholder: "%s"; }\n' "$(t "Translate text")"
	printf '\0theme\x1fbutton-copy { str: "󰆏 %s"; }\n' "$(t "Copy")"
	printf '\0theme\x1fbutton-swap { str: "󰯎 %s"; }\n' "$(t "Invert")"
	printf '\0message\x1f<span foreground="%s">%s</span>&#10;%s&#10;&#10;<span foreground="%s">%s</span>&#10;%s\n' \
		"$accent" "$(esc "$from")" \
		"$(esc "$src_view")" \
		"$accent" "$(esc "$target_name")" \
		"$(esc "$dst_view")"

	case "$view" in
		langs)
			printf '%s\0info\x1fback\n' "← $(t "Back")"
			for code in "${langs[@]}"; do
				printf '%s\0info\x1f%s\n' "$(lname "$code")" "$code"
			done ;;
		read)
			row back "← $(t "Back")"
			i=0
			while IFS= read -r n; do
				printf '%s\0info\x1fcopy\n' "${n:- }"
			done < <(wrap "$result" 24) ;;   # colonne de gauche, plus étroite
		*)
			row translate "󰗊  $(t "Translate")"
			row langs "󰇧  $(t "To") : $(lname "$target")"
			row read "󰈈  $(t "Read in full")"
			row web "󰖟  $(t "Open on DeepL")" ;;
	esac
}

copy_result() {	# ne rien afficher ensuite ferme rofi
	printf '%s' "$result" | wl-copy >/dev/null 2>&1
	notify "$(t "Copied to clipboard")"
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
			tvar info "No translation to copy"
			action="" ;;
		11)	code="$(as_target "$detected")"
			if [ -n "$result" ] && [ -n "${names[$code]:-}" ]; then
				tmp="$source_text"; source_text="$result"; result="$tmp"
				detected="${target%%-*}"
				target="$code"
				printf '%s' "$target" >"$lang_file"
			else
				tvar info "Nothing to swap"; result=""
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
			if [ -z "$source_text" ]; then tvar info "Nothing to translate"; else translate; fi ;;
		langs)	view=langs ;;
		read)	if [ -n "$result" ]; then view=read; else tvar info "No translation to read"; selected=2; fi ;;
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

ts="entry { placeholder: \"$(t "Translate text")\"; }"$'\n'
ts+="button-copy { str: \"󰆏 $(t "Copy")\"; }"$'\n'
ts+="button-swap { str: \"󰯎 $(t "Invert")\"; }"$'\n'

rofi -show DeepL -modes "DeepL:bash $self" -theme "$theme" -theme-str "$ts" \
	-me-select-entry '' -me-accept-entry MousePrimary -i -no-sort