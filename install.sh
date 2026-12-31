#!/usr/bin/env bash
set -euo pipefail

here="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
mango_target="$HOME/.config/mango"
noctalia_target="$HOME/.config/noctalia"
matugen_target="$HOME/.config/matugen"

mkdir -p "$HOME/.config" "$noctalia_target"

if [ -e "$mango_target" ]; then
    backup="${mango_target}.bak.$(date +%Y%m%d-%H%M%S)"
    echo "Backing up existing mango config to $backup"
    mv "$mango_target" "$backup"
fi

cp -a "$here/mango" "$mango_target"
chmod +x "$mango_target/scripts/"*.sh "$mango_target/scripts/"*.py 2>/dev/null || true

# Install matugen config (themes generated from the wallpaper: templates, scripts, config)
if [ -e "$matugen_target" ]; then
    backup="${matugen_target}.bak.$(date +%Y%m%d-%H%M%S)"
    echo "Backing up existing matugen config to $backup"
    mv "$matugen_target" "$backup"
fi
mkdir -p "$matugen_target"
cp -a "$here/matugen/templates" "$here/matugen/scripts" "$matugen_target/"
sed "s|\$HOME|$HOME|g" "$here/matugen/config.toml" > "$matugen_target/config.toml"
chmod +x "$matugen_target/scripts/"*.sh 2>/dev/null || true

# Install app configs used by keybindings in mango/modules/binds.toml
for app in rofi kitty foot yazi luciole snappy-switcher swaync quickpaper quickSoundWave telegram-desktop spicetify swayosd cava btop fastfetch prism-lock Vencord; do
    src="$here/$app"
    [ -d "$src" ] || continue
    target="$HOME/.config/$app"
    if [ -e "$target" ]; then
        backup="${target}.bak.$(date +%Y%m%d-%H%M%S)"
        echo "Backing up existing $app config to $backup"
        mv "$target" "$backup"
    fi
    mkdir -p "$target"
    cp -a "$src/." "$target/"
    for f in "$target/config-xpui.ini" "$target/config.toml"; do
        [ -f "$f" ] && sed -i "s|\$HOME|$HOME|g" "$f"
    done
    chmod +x "$target/scripts/"*.sh "$target/"*.sh 2>/dev/null || true
done

# Theme-only apps: copy themes/ into the existing config directory (do not replace the whole config)
for app in zapfast zed; do
    src="$here/$app/themes"
    [ -d "$src" ] || continue
    target="$HOME/.config/$app/themes"
    mkdir -p "$target"
    cp -a "$src/." "$target/"
done

# Install bundled helper scripts/binaries into ~/.local/bin (awwwStart, gtk-theme-reload, adwaita-icon-sync, wallpaper-set, prism-lock, quickpaper, iris, gen-fetes.py)
if [ -d "$here/local-bin" ]; then
    mkdir -p "$HOME/.local/bin"
    cp -a "$here/local-bin/." "$HOME/.local/bin/"
    find "$HOME/.local/bin" -maxdepth 1 -type f -exec chmod +x {} +
    echo "Installed local helpers to $HOME/.local/bin"
fi

# Install bundled avatar images (~/.faces)
if [ -d "$here/faces" ]; then
    if [ -e "$HOME/.faces" ]; then
        backup="$HOME/.faces.bak.$(date +%Y%m%d-%H%M%S)"
        echo "Backing up existing $HOME/.faces to $backup"
        mv "$HOME/.faces" "$backup"
    fi
    cp -a "$here/faces" "$HOME/.faces"
    echo "Installed avatar images to $HOME/.faces"
fi

# Install bundled fonts (rofi fonts are also maintained in rofiDots)
if [ -d "$here/rofi/fonts" ]; then
    font_dest="${XDG_DATA_HOME:-$HOME/.local/share}/fonts/rofiDots"
    mkdir -p "$font_dest"
    cp -a "$here/rofi/fonts/." "$font_dest/"
    command -v fc-cache >/dev/null 2>&1 && fc-cache -f "$font_dest" >/dev/null 2>&1 || true
    echo "Installed fonts to $font_dest"
fi

# Install bundled cursor themes (volantes is used by MangoWM and SDDM)
if [ -d "$here/cursors" ]; then
    icons_dest="${XDG_DATA_HOME:-$HOME/.local/share}/icons"
    for theme in "$here/cursors"/*; do
        [ -d "$theme" ] || continue
        name="$(basename "$theme")"
        rm -rf "$icons_dest/$name"
        mkdir -p "$icons_dest/$name"
        cp -a "$theme/." "$icons_dest/$name/"
    done
    echo "Installed cursor themes (volantes, skyrim) to $icons_dest"
fi

# Install SDDM Pixie theme, /etc/sddm configs and system cursor theme (needs root)
run_root() {
    if [ "$(id -u)" -eq 0 ]; then
        "$@"
    elif command -v sudo >/dev/null 2>&1; then
        sudo "$@"
    else
        return 1
    fi
}

if [ "${SKIP_SYSTEM:-0}" = "1" ]; then
    echo "SKIP_SYSTEM=1: skipping SDDM theme and system cursor install"
elif [ -d "$here/sddm" ]; then
    echo "Installing SDDM theme and system cursor theme (sudo required)..."
    if run_root true; then
        if [ -d "$here/cursors/volantes" ]; then
            run_root mkdir -p /usr/share/icons
            run_root rm -rf /usr/share/icons/volantes
            run_root cp -a "$here/cursors/volantes" /usr/share/icons/volantes
        fi
        run_root mkdir -p /usr/share/sddm/themes
        run_root rm -rf /usr/share/sddm/themes/pixie
        run_root cp -a "$here/sddm/themes/pixie" /usr/share/sddm/themes/pixie
        run_root mkdir -p /etc/sddm.conf.d /etc/sddm
        for conf in /etc/sddm.conf /etc/sddm.conf.d/theme.conf /etc/sddm.conf.d/cursor.conf /etc/sddm/Xsetup; do
            [ -e "$conf" ] && run_root cp -a "$conf" "${conf}.bak.$(date +%Y%m%d-%H%M%S)"
        done
        run_root cp -a "$here/sddm/conf.d/theme.conf" /etc/sddm.conf.d/theme.conf
        run_root cp -a "$here/sddm/conf.d/cursor.conf" /etc/sddm.conf.d/cursor.conf
        run_root cp -a "$here/sddm/sddm.conf" /etc/sddm.conf
        run_root cp -a "$here/sddm/Xsetup" /etc/sddm/Xsetup
        run_root chmod +x /etc/sddm/Xsetup
        # Allow the user to update theme.conf and current-wallpaper.jpg from matugen without sudo
        run_root chown "$(id -un):$(id -gn)" \
            /usr/share/sddm/themes/pixie/theme.conf \
            /usr/share/sddm/themes/pixie/assets/current-wallpaper.jpg
        echo "Installed SDDM pixie theme, /etc/sddm configs and /usr/share/icons/volantes"
    else
        echo "WARNING: sudo unavailable; install sddm/ and cursors/volantes manually" >&2
    fi
fi

# Install bundled shell layout/templates (theming is handled by matugen)
cp -a "$here/noctalia/templates" "$noctalia_target/"
cp "$here/noctalia/shell.toml" "$noctalia_target/shell.toml"
sed "s|\$HOME|$HOME|g" "$here/noctalia/theme.toml" > "$noctalia_target/theme.toml"

echo "Installed mangoDots to $mango_target"
echo "Installed matugen config to $matugen_target"
echo "Installed shell config to $noctalia_target"
echo "Installed avatar images to $HOME/.faces"
echo "Installed app configs (rofi, kitty, foot, yazi, luciole, snappy-switcher, swaync, quickpaper, quickSoundWave, telegram-desktop, spicetify, swayosd, cava, btop, fastfetch, prism-lock, Vencord, zapfast/zed themes) to $HOME/.config"
echo "Installed local helpers (local-bin) to $HOME/.local/bin"
echo "Requirements: patched MangoWM (https://github.com/CheikhNaro/mangoWM),"
echo "  matugen, awww (+ awwwStart helper), jq, python3/PyGObject/Cairo/Pillow,"
echo "  rofi + rofiDots, wl-clipboard, clipse, swayidle, wlr-randr, prism-lock,"
echo "  SwayOSD/PipeWire, waybar, snappy-switcher, libnotify, grim, wtype,"
echo "  gnome-keyring, dbus, xdg-desktop-portal(-gtk), xhost/xrdb, kitty, yazi,"
echo "  nautilus, quickshell/quickpaper/quickSoundWave, cava, btop, fastfetch, zapfast, zed. See README.md."
