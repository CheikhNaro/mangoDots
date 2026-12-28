#!/usr/bin/env bash
# Shared settings loader + tiny translation helper for rofiDots scripts.
# Source this file, do not execute it:
#   source "$HOME/.config/rofi/scripts/lib/settings.sh"

ROFI_CONFIG_DIR="${ROFI_CONFIG_DIR:-$HOME/.config/rofi}"
ROFI_SETTINGS_FILE="${ROFI_SETTINGS_FILE:-$ROFI_CONFIG_DIR/settings.conf}"

# Shared toggle/switch helper for rofi applets
# shellcheck source=/dev/null
[[ -r "$ROFI_CONFIG_DIR/scripts/lib/rofi-toggle.sh" ]] && source "$ROFI_CONFIG_DIR/scripts/lib/rofi-toggle.sh"

# Load user settings (if present)
# shellcheck disable=SC1090
if [[ -r "$ROFI_SETTINGS_FILE" ]]; then
	source "$ROFI_SETTINGS_FILE"
fi

# --- Normalise language -----------------------------------------------------
_rofi_lang="${ROFI_LANG:-en}"
_rofi_lang="${_rofi_lang,,}"
_rofi_lang="${_rofi_lang//_/-}"
case "$_rofi_lang" in
	fr|fr-*|francais|français|french)   ROFI_LANG="fr" ;;
	ar|ar-*|arabe|arabic|العربية)        ROFI_LANG="ar" ;;
	es|es-*|espagnol|espanol|spanish)   ROFI_LANG="es" ;;
	de|de-*|allemand|german|deutsch)    ROFI_LANG="de" ;;
	it|it-*|italien|italian|italiano)   ROFI_LANG="it" ;;
	pt|pt-*|portugais|portuguese)       ROFI_LANG="pt" ;;
	zh|zh-*|chinois|chinese)            ROFI_LANG="zh" ;;
	en|en-*|english|anglais)            ROFI_LANG="en" ;;
	*)                                   ROFI_LANG="en" ;;
esac

# --- Load translations ------------------------------------------------------
declare -gA ROFI_TRANSLATIONS=()
if [[ "$ROFI_LANG" != "en" && -r "$ROFI_CONFIG_DIR/locales/$ROFI_LANG.sh" ]]; then
	# shellcheck disable=SC1090
	source "$ROFI_CONFIG_DIR/locales/$ROFI_LANG.sh"
fi

# t <English text> [printf args...]
# Prints the translation for <English text> in ROFI_LANG, or the English text
# itself when no translation is available.
t() {
	local key="$1"; shift
	local str="${ROFI_TRANSLATIONS["$key"]:-$key}"
	if (($#)); then
		# shellcheck disable=SC2059
		printf -- "$str" "$@"
	else
		printf '%s' "$str"
	fi
}

# tvar <variable> <English text> [printf args...]
# Same as t, but stores the result in <variable> without forking a subshell.
tvar() {
	local __out="$1" __key="$2"; shift 2
	local __str="${ROFI_TRANSLATIONS["$__key"]:-$__key}"
	if (($#)); then
		# shellcheck disable=SC2059
		printf -v "$__out" -- "$__str" "$@"
	else
		printf -v "$__out" '%s' "$__str"
	fi
}

# --- Path helpers (pure bash: no subshell/fork per value) -------------------
_rofi_path() {
	local p="$1" __out="${2:-}"
	case "$p" in
		"~")     p="$HOME" ;;
		"~/"*)   p="$HOME/${p#\~/}" ;;
	esac
	# strip trailing slashes (keep "/")
	while [[ "$p" != "/" && "$p" == */ ]]; do p="${p%/}"; done
	if [ -n "$__out" ]; then
		printf -v "$__out" '%s' "$p"
	else
		printf '%s' "$p"
	fi
}

_rofi_cmd() { # expand ~ / $HOME in a command, otherwise as-is
	local c="$1" __out="${2:-}"
	c="${c//\~\//$HOME/}"
	if [ -n "$__out" ]; then
		printf -v "$__out" '%s' "$c"
	else
		printf '%s' "$c"
	fi
}

# --- Defaults ---------------------------------------------------------------
: "${ROFI_WALLPAPER_DIR:=$HOME/Images/Wallpaper}"
: "${ROFI_WALLHAVEN_DIR:=$HOME/Images/Wallpaper}"
: "${ROFI_MUSIC_DIR:=$HOME/Musique}"
: "${ROFI_SCREENSHOT_DIR:=$HOME/Images/Screenshots}"
: "${ROFI_RECORDING_DIR:=$HOME/Vidéos/ScreenRecords}"
: "${ROFI_DOWNLOADS_DIR:=$HOME/Téléchargements}"
: "${ROFI_WALLPAPER_CMD=quickpaper}"
: "${ROFI_AVATAR_DIR:=$HOME/.faces}"
: "${ROFI_PHONE_CMD:=flatpak run mg.diary.linksy.Linksy}"
: "${ROFI_SYSMON_CMD:=kitty -1 -e btop}"
: "${ROFI_BATTERY_APP_CMD:=kitty -- sudo powertop}"
: "${ROFI_LOCK_CMD:=$HOME/.local/bin/prism-lock}"
: "${ROFI_LOCK_SLEEP_CMD:=$ROFI_LOCK_CMD -f}"
: "${ROFI_LOCK_HIBERNATE_CMD:=$ROFI_LOCK_CMD -f}"
: "${ROFI_OCR_LANG:=fra+eng}"
: "${ROFI_OSD_CLIENT:=$HOME/.config/mango/scripts/swayosd-focused.sh}"
: "${ROFI_QUICKSCREENSHOT_CONFIG:=$HOME/.config/quickshell/quickScreenShot/config.json}"

_rofi_path "$ROFI_WALLPAPER_DIR" ROFI_WALLPAPER_DIR
_rofi_path "$ROFI_WALLHAVEN_DIR" ROFI_WALLHAVEN_DIR
_rofi_path "$ROFI_MUSIC_DIR" ROFI_MUSIC_DIR
_rofi_path "$ROFI_SCREENSHOT_DIR" ROFI_SCREENSHOT_DIR
_rofi_path "$ROFI_RECORDING_DIR" ROFI_RECORDING_DIR
_rofi_path "$ROFI_DOWNLOADS_DIR" ROFI_DOWNLOADS_DIR
_rofi_path "$ROFI_AVATAR_DIR" ROFI_AVATAR_DIR
_rofi_path "$ROFI_OSD_CLIENT" ROFI_OSD_CLIENT
_rofi_path "$ROFI_QUICKSCREENSHOT_CONFIG" ROFI_QUICKSCREENSHOT_CONFIG
_rofi_cmd "$ROFI_WALLPAPER_CMD" ROFI_WALLPAPER_CMD
_rofi_cmd "$ROFI_PHONE_CMD" ROFI_PHONE_CMD
_rofi_cmd "$ROFI_SYSMON_CMD" ROFI_SYSMON_CMD
_rofi_cmd "$ROFI_BATTERY_APP_CMD" ROFI_BATTERY_APP_CMD
_rofi_cmd "$ROFI_LOCK_CMD" ROFI_LOCK_CMD
_rofi_cmd "$ROFI_LOCK_SLEEP_CMD" ROFI_LOCK_SLEEP_CMD
_rofi_cmd "$ROFI_LOCK_HIBERNATE_CMD" ROFI_LOCK_HIBERNATE_CMD

# Export for child processes (notifications, rofi modes, etc.)
export ROFI_LANG ROFI_OCR_LANG
export ROFI_WALLPAPER_DIR ROFI_WALLHAVEN_DIR ROFI_MUSIC_DIR
export ROFI_SCREENSHOT_DIR ROFI_RECORDING_DIR ROFI_DOWNLOADS_DIR ROFI_AVATAR_DIR
export ROFI_WALLPAPER_CMD
export ROFI_PHONE_CMD ROFI_SYSMON_CMD ROFI_BATTERY_APP_CMD ROFI_LOCK_CMD ROFI_LOCK_SLEEP_CMD ROFI_LOCK_HIBERNATE_CMD
export ROFI_OSD_CLIENT ROFI_QUICKSCREENSHOT_CONFIG
