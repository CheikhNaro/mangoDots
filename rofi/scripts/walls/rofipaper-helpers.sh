#!/usr/bin/env bash
## rofipaper-helpers.sh: shared functions (source, do not execute)
##   get_current_wallpaper     -> prints the current wallpaper path (awww)
##   apply_wallpaper <image>   -> awww + prism-lock, then matugen/side-image/sddm in parallel (detached)
##   relaunch <local|wallhaven>-> closes rofi and relaunches rofipaper in the requested mode

ROFI_CONFIG_DIR="${ROFI_CONFIG_DIR:-$HOME/.config/rofi}"
# shellcheck source=/dev/null
source "$ROFI_CONFIG_DIR/scripts/lib/settings.sh"

cache_dir="${XDG_CACHE_HOME:-$HOME/.cache}/rofipaper"
side_image_script="$ROFI_CONFIG_DIR/scripts/side-image.sh"
sddm_sync_script="$HOME/.config/matugen/scripts/sddm-pixie-sync.sh"
matugen_user_cfg="$HOME/.config/matugen/config.toml"
prism_cfg="$HOME/.config/prism-lock/config.toml"
transition=3      # awww transition duration (s)

mkdir -p "$cache_dir"

_helpers_dir="$(dirname "$(readlink -f "${BASH_SOURCE[0]}")")"

get_current_wallpaper() {
    local q re
    q="$(awww query 2>/dev/null || true)"
    re=$'currently displaying: image: ([^\n]*)'
    if [[ $q =~ $re ]]; then
        printf '%s' "${BASH_REMATCH[1]}"
    fi
    return 0
}

# Relaunch rofi in another mode (the theme is static: changing mode
# or button state requires a new rofi instance).
relaunch() {
    local main="${ROFIPAPER_MAIN:-$_helpers_dir/rofipaper.sh}"
    setsid -f env ROFIPAPER_RELAUNCH=1 "$main" "$1" >/dev/null 2>&1 </dev/null
    pkill -x rofi 2>/dev/null || true
}

apply_wallpaper() {
    local orig=$1 mode scheme matugen_cfg wp tmp val req lock

    # Light/dark mode
    scheme=$(gsettings get org.gnome.desktop.interface color-scheme 2>/dev/null || true)
    case "$scheme" in
        *light*) mode="light" ;;
        *)       mode="dark" ;;
    esac

    # Derived matugen config: set_wallpaper=false (awww handles it)
    matugen_cfg="$cache_dir/matugen-rofipaper.toml"
    if [ -r "$matugen_user_cfg" ] && { [ ! -s "$matugen_cfg" ] || [ "$matugen_user_cfg" -nt "$matugen_cfg" ]; }; then
        sed -E 's/^([[:space:]]*set_wallpaper[[:space:]]*=[[:space:]]*).*/\1false/' \
            "$matugen_user_cfg" > "$matugen_cfg"
    fi
    [ -s "$matugen_cfg" ] || matugen_cfg="$matugen_user_cfg"

    # 1. Wallpaper animation via awww
    awww img --transition-fps 60 --transition-step 150 --transition-duration "$transition" \
        --transition-type random "$orig"

    # 2. prism-lock lock background (atomic write)
    if [ -f "$prism_cfg" ]; then
        wp="$orig"
        case "$wp" in "$HOME"/*) wp="~/${wp#"$HOME"/}" ;; esac
        wp=${wp//\\/\\\\}
        wp=${wp//\"/\\\"}
        tmp=$(mktemp "$prism_cfg.XXXXXX" 2>/dev/null || true)
        if [ -n "$tmp" ]; then
            if val="$wp" awk '
                !done && /^[[:space:]]*wallpaper[[:space:]]*=/ {
                    match($0, /^[[:space:]]*/)
                    print substr($0, 1, RLENGTH) "wallpaper = \"" ENVIRON["val"] "\""
                    done = 1
                    next
                }
                { print }
            ' "$prism_cfg" > "$tmp" && [ -s "$tmp" ]; then
                if cmp -s "$tmp" "$prism_cfg"; then
                    rm -f "$tmp"
                else
                    chmod --reference="$prism_cfg" "$tmp" 2>/dev/null || true
                    mv -f "$tmp" "$prism_cfg"
                fi
            else
                rm -f "$tmp"
            fi
        fi
    fi

    # 3. Detached worker (coalesced via flock): side-image, matugen and sddm
    #    run in parallel, immediately (no waiting for the awww transition).
    req="$cache_dir/matugen.request"
    lock="$cache_dir/matugen.lock"
    printf '%s\n%s\n' "$orig" "$mode" > "$req"

    setsid -f bash -c '
        req=$1 lock=$2 matugen_cfg=$3 side_image=$4 sddm_sync=$5
        exec 9>"$lock"
        flock 9

        while [ -f "$req" ]; do
            orig=$(sed -n "1p" "$req")
            mode=$(sed -n "2p" "$req")
            rm -f "$req"
            [ -n "$orig" ] || continue
            [ -n "$mode" ] || mode="dark"

            # Independent outputs: launch everything at once.
            if [ -f "$side_image" ]; then
                nice -n 10 bash "$side_image" "$orig" >/dev/null 2>&1 9>&- &
            fi
            nice -n 19 ionice -c3 matugen image "$orig" -c "$matugen_cfg" \
                -t scheme-smart -m "$mode" --source-color-index 0 >"${lock%.lock}.log" 2>&1 9>&- &
            if [ -f "$sddm_sync" ]; then
                nice -n 19 ionice -c3 sh "$sddm_sync" "$orig" >/dev/null 2>&1 9>&- &
            fi
            wait

            # A newer wallpaper may have arrived while these were running.
        done
    ' bash "$req" "$lock" "$matugen_cfg" "$side_image_script" "$sddm_sync_script" \
        >/dev/null 2>&1 </dev/null

    return 0
}