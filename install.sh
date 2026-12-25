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

# Install app configs used by keybindings in mango/modules/binds.conf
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

# Install bundled helper scripts/binaries into ~/.local/bin (awwwStart, gtk-theme-reload, adwaita-icon-sync, theme-switch, wallpaper-set, prism-lock, quickpaper, iris, gen-fetes.py)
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
