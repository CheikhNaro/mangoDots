# mangoDots

Modular configuration for **[MangoWM](https://github.com/cheikhNaro/mangoWM)** — a fast, feature-rich Wayland compositor.

> **Important:**
> 1. This configuration relies on features from my patched fork of MangoWM: **[CheikhNaro/mangoWM](https://github.com/cheikhNaro/mangoWM)** (branch `main` / `perso-0.19.9`).
> 2. **Theming is handled by [matugen](https://github.com/InioX/matugen)** (colors generated from the wallpaper) and the **wallpaper by [awww](https://codeberg.org/LGFae/awww)** (`awww-daemon`).
> 3. **Install the requirements beforehand:** `mangoWM` (patched), `matugen` and `awww` (`awww-daemon`). See [Theming & Wallpaper](#theming--wallpaper-matugen--awww).

---

## Showcase

| | |
|:---:|:---:|
| ![1](showcase/images/1.png) | ![2](showcase/images/2.png) |
| ![3](showcase/images/3.png) | ![4](showcase/images/4.png) |
| ![5](showcase/images/5.png) | ![6](showcase/images/6.png) |

<video src="showcase/video.mp4" controls poster="showcase/images/1.png" width="100%"></video>

[Watch the demo video](https://mangowm.github.io/showcase/CheikhNaro-video-555e07a225.mp4)

---

## Patched MangoWM

The patched fork extends upstream MangoWM with:
- **`grow` window open/close animations** (`animation_type_open`, `animation_type_close`, `animation_duration_grow`, `animation_curve_grow`)
- **Scratchpad animations** (`scratchpad_animation_type=slide|fade`)
- **Tag, layer, and overview animations**
- **`overcircle` binding** — opens/cycles the overview with `current_next` / `current_prev`, `Escape` to cancel, and confirmation on the focused window
- **Live border color IPC** — `mmsg dispatch set_border_colors,<inactive>,<focus>`
- **Dwindle layout & client/monitor refinements**

The raw patch file is also tracked in [`mango/patches/mangowm.patch`](mango/patches/mangowm.patch).

### Installing Patched MangoWM

1. **Install build dependencies** (Fedora example — adjust package names for Arch/Debian/etc.):
   - `meson`, `ninja-build`, `gcc`, `pkgconf`
   - `wlroots` (0.19/0.20 dev), `scenefx` (dev), `wayland-devel`, `wayland-protocols-devel`
   - `libinput-devel`, `libxkbcommon-devel`, `pixman-devel`, `libdrm-devel`, `pcre2-devel`
   - `xorg-x11-server-Xwayland-devel`, `libxcb-devel` (for XWayland support)

2. **Clone, build, and install**:
   ```bash
   git clone https://github.com/cheikhNaro/mangoWM.git "$HOME/mangoWM"
   cd "$HOME/mangoWM"

   meson setup build --prefix=/usr --sysconfdir=/etc
   ninja -C build
   sudo ninja -C build install
   ```

3. **Verify the installation**:
   ```bash
   mango -v
   strings /usr/bin/mango | grep scratchpad_animation_type
   ```

---

## Theming & Wallpaper (`matugen` + `awww`)

- **[matugen](https://github.com/InioX/matugen)** generates all color files from the current wallpaper, using `matugen/config.toml`, `matugen/templates/` and the post-hooks in `matugen/scripts/`.
- **[awww](https://codeberg.org/LGFae/awww)** is the Wayland wallpaper daemon (`awww-daemon`). `mango/modules/autostart.toml` runs `awwwStart` (a small helper installed in `~/.local/bin/awwwStart`, equivalent to `mango/scripts/awww-autostart.sh`) which starts `awww-daemon --no-cache` and fades in the last wallpaper.

### Installing the dependencies

The configuration is **MangoWM + bash/Python + matugen**. Core requirements:

| Dependency | Used for | Void Linux package |
|---|---|---|
| patched **MangoWM** (`mango`, `mmsg`) | Compositor and IPC | built from source (see above) |
| **matugen** | Color generation from wallpaper | `matugen` |
| **awww** (`awww`, `awww-daemon`) | Wallpaper daemon; `awwwStart` helper in `~/.local/bin` | `awww` |
| **jq** | Parsing `mmsg` / `wlr-randr` / matugen JSON | `jq` |
| **python3** + PyGObject + Cairo + Pillow | `mangomon_gui.py`, `polkit-agent-rofi.py`, `polkit-eye-overlay.py` | `python3` `python3-gobject` `python3-cairo` `python3-Pillow` |
| GTK3 + layer-shell + polkit GIR | Polkit agent and monitor GUI | `gtk+3` `gtk-layer-shell` `polkit` |
| **rofi** (+ `rofiDots`) | Polkit prompt, launcher, menus, screenshot/clipboard applets | `rofi` |
| **wl-clipboard** (`wl-paste`) | Clipboard watchers in `autostart.toml` | `wl-clipboard` |
| **clipse** / `clipse-gui` | Clipboard daemon from `autostart.toml` | upstream/source |
| **swayidle** + **wlr-randr** | Idle/lock/suspend and DPMS control | `swayidle` `wlr-randr` |
| **prism-lock** | Screen locker (`swayidle.sh`) | bundled in `local-bin/` → `~/.local/bin/prism-lock` |
| **SwayOSD** (`swayosd-server`, `swayosd-client`) + PipeWire (`pw-play`) | Volume/brightness/media OSD | `swayosd` `pipewire` |
| **waybar** | Status bar | `waybar` |
| **snappy-switcher** | Alt+Tab window switcher | external binary |
| **libnotify** (`notify-send`) | Layout/monitor notifications | `libnotify` |
| **grim** + **wtype** + **wayfreeze** | Polkit eye-overlay capture, input forwarding and rofi screenshot freeze | `grim` `wtype` `wayfreeze` |
| **gnome-keyring** | Secret service / SSH agent | `gnome-keyring` |
| **dbus** (`dbus-update-activation-environment`) | Session activation environment | `dbus` |
| **xdg-desktop-portal** (+ GTK backend) | File pickers / portals | `xdg-desktop-portal` `xdg-desktop-portal-gtk` |
| **xhost** + **xrdb** | XWayland access and DPI sync (`xft-dpi.sh`) | `xorg-xhost` `xorg-xrdb` |
| **kitty**, **yazi**, **nautilus**, **luciole** | Terminal and file-manager keybindings / autostart service | `kitty` `yazi` `nautilus` |
| **quickshell** / `quickpaper` / `quickSoundWave` | Wallpaper carousel and desktop sound wave widget | `quickshell` + bundled `quickpaper` (`local-bin/`) |
| **ImageMagick** | Optional image conversion (Rofi previews in companion `rofiDots`) | `ImageMagick` |
| **SDDM** + bundled `pixie` theme | Login screen; theme, fonts (`FlexRounded`, `MaterialDesignIcons`) and cursor (`volantes`) are bundled in this repo | `sddm` |

One-liner for the common session packages on Void Linux:

```bash
sudo xbps-install -S matugen awww jq python3 python3-gobject python3-cairo python3-Pillow \
  gtk+3 gtk-layer-shell polkit rofi wl-clipboard swayidle wlr-randr swayosd \
  pipewire waybar libnotify grim wtype wayfreeze gnome-keyring dbus \
  xdg-desktop-portal xdg-desktop-portal-gtk xorg-xhost xorg-xrdb \
  kitty yazi nautilus quickshell ImageMagick
```

Other distributions: install the equivalent packages; `clipse`, `snappy-switcher`, the patched MangoWM and quickWidgets widgets are not packaged everywhere and must be installed from upstream/source. `prism-lock`, `quickpaper`, `iris` and the helper scripts (`awwwStart`, `gtk-theme-reload`, `adwaita-icon-sync`, `wallpaper-set`, `gen-fetes.py`) are bundled in `local-bin/` and installed to `~/.local/bin/`.

### Applying a wallpaper

```bash
matugen image /path/to/wallpaper -t scheme-smart -m dark
awww img /path/to/wallpaper --transition-type any --transition-duration 1.5
```

### Lockscreen and Spotify

- **[prism-lock](https://github.com/Hellcat5011/prism-lock)** — `templates/prism-lock-palette.json` is rendered to
  `~/.cache/quickpaper/prism-lock-palette.json`. Point prism-lock at it in
  `~/.config/prism-lock/config.toml`:

  ```toml
  [colors]
  palette = "/home/you/.cache/quickpaper/prism-lock-palette.json"
  ```

- **Spotify / spicetify** — `templates/spicetify.ini` writes the `Matugen`
  spicetify theme (`~/.config/spicetify/Themes/Matugen/color.ini`), while
  `templates/spicetify-live.json` is rendered directly into Spotify's `xpui`
  folder (Flatpak path configured in `matugen/config.toml`). The theme reloads
  that palette live, so colours change without restarting Spotify.

---

## Configuration Structure

```text
mango/
├── config.toml              # Main entry point listing the modules
├── modules/
│   ├── animations.toml      # Window, tag, layer, overview, and grow animations
│   ├── appearance.toml      # Borders, gaps, blur, shadows, corner radius
│   ├── autostart.toml       # Session services (awwwStart, waybar, swayosd, cliphist watchers, etc.)
│   ├── binds.toml           # Keybindings and mouse bindings
│   ├── env.toml             # Wayland / toolkit environment variables
│   ├── input.toml           # Keyboard, touchpad, and pointer settings
│   ├── layer_rules.toml     # Layer-shell rules (rofi, quickPaper, quickSoundWave, etc.)
│   ├── layout.toml          # Dwindle, scroller, master-stack, and tag layouts
│   ├── monitors.toml        # Monitor layout, scale, and refresh rates
│   └── rules.toml           # Per-app window rules
├── patches/
│   └── mangowm.patch        # Custom patch maintained against upstream MangoWM
└── scripts/
    ├── awww-autostart.sh    # Reference helper for awwwStart (start daemon + fade wallpaper)
    ├── cycle-layout.sh      # Cycle through active layouts
    ├── mangomon_gui.py      # GTK monitor configuration helper
    ├── polkit-agent-rofi.py # Rofi-based polkit authentication agent
    ├── polkit-eye-overlay.py
    ├── quickpaper.sh        # Toggle quickPaper wallpaper picker
    ├── redistribute-tags.sh # Redistribute tags across connected monitors
    ├── swayidle.sh          # Idle daemon (lock/suspend)
    ├── swayosd-focused.sh   # SwayOSD volume/brightness helper for the focused output
    ├── toggle-monitor.sh    # Toggle monitor output state
    ├── ws.sh                # Workspace / tag helper
    └── xft-dpi.sh           # Sync Xft DPI for XWayland apps

matugen/
├── config.toml              # matugen hooks (template input/output paths, post-hooks)
├── templates/               # Color templates (rofi, kitty, GTK, waybar, swaync, swayosd, quickSoundWave, starship, prism-lock, spicetify, ...)
└── scripts/                 # Post-hook helpers (restart-swayosdd, gruvbox-plus-icons-apply, sddm-pixie-sync)

# Application configs for apps launched by keybindings in mango/modules/binds.toml
faces/                       # Avatar images installed to ~/.faces (control center avatar)
rofi/                        # Rofi menus, scripts and assets (also available standalone in rofiDots)
├── config.rasi              # Main Rofi config (rofiLauncher)
├── colors.rasi              # matugen-generated color palette
├── fonts/                   # Bundled fonts (JetBrainsMono Nerd Font, Noto Color Emoji, Ubuntu, Anton, ...)
├── modules/                 # flat theme modules (launcher, control-center, clipboard, powermenu, screenshot, ...)
├── locales/                 # Rofi locale catalogues (7 languages, 426 keys each; en built-in fallback)
├── assets/                  # Side/powermenu artwork, feather icons & emoji category lists
└── scripts/                 # launcher.sh, control-center.sh, clipboard.sh, screenshot.sh, etc.
kitty/                       # Terminal (Super + Return, Super + K, Super + Shift + E)
foot/                        # Optional terminal config (foot binds are commented out in binds.toml)
yazi/                        # File manager (Super + Shift + E)
luciole/                     # File manager (Super + E)
snappy-switcher/             # Alt + Tab window switcher
swaync/                      # Notification center (Super + N)
quickpaper/                  # Wallpaper picker (Super + W / Super + Shift + W)
quickSoundWave/              # Audio-reactive bottom wave visualizer (config + source, autostart)
telegram-desktop/            # Telegram themes (Super + T)
spicetify/                   # Spotify theme (Super + S)
swayosd/                     # Volume/brightness OSD (media keys)
cava/                        # Audio visualizer (config, themes, shaders)
btop/                        # System monitor (config + matugen theme)
fastfetch/                   # System info (config, anime themes, selector scripts)
prism-lock/                  # Screen locker palette config
Vencord/                     # Discord mod config (settings + themes)
zapfast/                     # Zapfast themes only (themes/)
zed/                         # Zed editor themes only (themes/)

# Cursor themes and SDDM login screen (dependencies of mango/modules + matugen)
cursors/
├── volantes/                # Cursor theme used by MangoWM (env.toml/appearance.toml) and SDDM
└── skyrim/                  # Alternate cursor theme
sddm/
├── themes/pixie/            # Pixie SDDM theme (QML + bundled FlexRounded/MaterialDesignIcons fonts)
├── conf.d/                  # /etc/sddm.conf.d/theme.conf and cursor.conf
├── sddm.conf                # /etc/sddm.conf (X11 greeter, pixie theme, volantes cursor)
└── Xsetup                   # /etc/sddm/Xsetup (xrandr monitor layout)

# Helpers and binaries installed to ~/.local/bin (required by binds.toml, autostart.toml, matugen)
local-bin/
├── adwaita-icon-sync        # Adwaita folder icon theme sync (matugen/adwaita)
├── awwwStart                # Start awww-daemon and fade in the last wallpaper (autostart)
├── gen-fetes.py             # Generate French public holiday ICS calendar
├── gtk-theme-reload         # Hot-reload GTK after matugen color changes (matugen post-hook)
├── wallpaper-set            # Set wallpaper via quickpaper/theme.sh
├── iris                     # Color picker binary (rofiDots)
├── prism-lock               # Screen locker binary (swayidle.sh / rofi)
└── quickpaper               # Wallpaper picker binary (Super + W)

# Installed separately from their own repositories (required by binds.toml & autostart.toml):
quickshell/                  # Optional QML runtime used by quickWidgets

```

> **Required Companion Repositories:** you **must install** **[CheikhNaro/quickWidgets](https://github.com/CheikhNaro/quickWidgets)** (into `$HOME/.config/`) so the wallpaper carousel and sound wave visualizer work. The `rofi/` configuration is bundled in `mangoDots` and also maintained standalone in **[CheikhNaro/rofiDots](https://github.com/CheikhNaro/rofiDots)**.

---

## Installing `mangoDots`

### Automated Install

```bash
git clone https://github.com/CheikhNaro/mangoDots.git
cd mangoDots
chmod +x install.sh
./install.sh
```

The script backs up any existing targeted directories (to `*.bak.<timestamp>`), copies the MangoWM configuration into `$HOME/.config/mango`, installs the matugen `config.toml` (expanding `$HOME`), `templates/` and `scripts/`, installs the bundled app configs (`rofi`, `kitty`, `foot`, `yazi`, `luciole`, `snappy-switcher`, `swaync`, `quickpaper`, `quickSoundWave`, `telegram-desktop`, `spicetify`, `swayosd`, `cava`, `btop`, `fastfetch`, `prism-lock`, `Vencord`) into `$HOME/.config/` installs the avatar images (`faces/` → `$HOME/.faces`), installs the bundled fonts into `${XDG_DATA_HOME:-$HOME/.local/share}/fonts/rofiDots`, installs the cursor themes (`volantes`, `skyrim`) into `${XDG_DATA_HOME:-$HOME/.local/share}/icons`, installs `local-bin/` into `$HOME/.local/bin/`, and copies the theme-only directories (`zapfast/themes`, `zed/themes`) without overwriting the rest of those configs, and makes all scripts executable. With `sudo` available it also installs the SDDM `pixie` theme to `/usr/share/sddm/themes/pixie`, `/etc/sddm.conf`, `/etc/sddm.conf.d/{theme,cursor}.conf`, `/etc/sddm/Xsetup` and the `volantes` cursor to `/usr/share/icons/volantes` (set `SKIP_SYSTEM=1` to skip this system-wide step). Paths stored as `$HOME/...` in `matugen/config.toml`, `spicetify/config-xpui.ini`, `swayosd/config.toml` and `prism-lock/config.toml` are expanded at install time.

### Manual Install

```bash
mkdir -p "$HOME/.config/matugen"

# MangoWM
cp -a mango "$HOME/.config/mango"
chmod +x "$HOME/.config/mango/scripts/"*.sh "$HOME/.config/mango/scripts/"*.py

# matugen (themes)
cp -a matugen/templates matugen/scripts "$HOME/.config/matugen/"
sed "s|\$HOME|$HOME|g" matugen/config.toml > "$HOME/.config/matugen/config.toml"
chmod +x "$HOME/.config/matugen/scripts/"*.sh

# App configs (rofi, kitty, foot, yazi, luciole, snappy-switcher, swaync, quickpaper, quickSoundWave, telegram-desktop, spicetify, swayosd, cava, btop, fastfetch, prism-lock, Vencord)
for app in rofi kitty foot yazi luciole snappy-switcher swaync quickpaper quickSoundWave telegram-desktop spicetify swayosd cava btop fastfetch prism-lock Vencord; do
  cp -a "$app" "$HOME/.config/$app"
done
chmod +x "$HOME/.config/rofi/scripts/"*.sh "$HOME/.config/rofi/scripts/"*.py
sed -i "s|\$HOME|$HOME|g" "$HOME/.config/spicetify/config-xpui.ini" "$HOME/.config/swayosd/config.toml" "$HOME/.config/prism-lock/config.toml"
chmod +x "$HOME/.config/kitty/scripts/"*.sh "$HOME/.config/fastfetch/"*.sh

# Helpers and binaries (~/.local/bin)
mkdir -p "$HOME/.local/bin"
cp -a local-bin/. "$HOME/.local/bin/"
find "$HOME/.local/bin" -maxdepth 1 -type f -exec chmod +x {} +

# Avatar images for rofi control center (~/.faces)
cp -a faces "$HOME/.faces"

# Fonts (rofi, waybar; the SDDM pixie theme bundles its own FlexRounded/MaterialDesignIcons fonts)
mkdir -p "${XDG_DATA_HOME:-$HOME/.local/share}/fonts/rofiDots"
cp -a rofi/fonts/. "${XDG_DATA_HOME:-$HOME/.local/share}/fonts/rofiDots/"
fc-cache -f "${XDG_DATA_HOME:-$HOME/.local/share}/fonts/rofiDots"

# Cursor themes (~/.local/share/icons)
mkdir -p "${XDG_DATA_HOME:-$HOME/.local/share}/icons"
cp -a cursors/volantes cursors/skyrim "${XDG_DATA_HOME:-$HOME/.local/share}/icons/"

# SDDM pixie theme, configs and system cursor theme (system-wide, sudo)
sudo mkdir -p /usr/share/icons
sudo rm -rf /usr/share/icons/volantes
sudo cp -a cursors/volantes /usr/share/icons/volantes
sudo mkdir -p /usr/share/sddm/themes
sudo rm -rf /usr/share/sddm/themes/pixie
sudo cp -a sddm/themes/pixie /usr/share/sddm/themes/pixie
sudo mkdir -p /etc/sddm.conf.d /etc/sddm
sudo cp -a sddm/conf.d/theme.conf sddm/conf.d/cursor.conf /etc/sddm.conf.d/
sudo cp -a sddm/sddm.conf /etc/sddm.conf
sudo cp -a sddm/Xsetup /etc/sddm/Xsetup && sudo chmod +x /etc/sddm/Xsetup
# Keep theme.conf and current-wallpaper.jpg writable so matugen can refresh them
sudo chown "$USER:$USER" /usr/share/sddm/themes/pixie/theme.conf \
  /usr/share/sddm/themes/pixie/assets/current-wallpaper.jpg

# Theme-only configs (keep the rest of the app config)
mkdir -p "$HOME/.config/zapfast/themes" "$HOME/.config/zed/themes"
cp -a zapfast/themes/. "$HOME/.config/zapfast/themes/"
cp -a zed/themes/. "$HOME/.config/zed/themes/"
```

### Companion Widgets & Rofi (Required)

Install **[quickWidgets](https://github.com/CheikhNaro/quickWidgets)** so all keybindings and autostart services work (the Rofi suite is bundled in `rofi/` and installed by `install.sh`; it can also be installed standalone from **[rofiDots](https://github.com/CheikhNaro/rofiDots)**):

```bash
# 1. Install Quickshell widgets -> $HOME/.config/quickshell/
git clone https://github.com/CheikhNaro/quickWidgets.git /tmp/quickWidgets
/tmp/quickWidgets/install.sh
rm -rf /tmp/quickWidgets

# 2. Install Rofi suite -> $HOME/.config/rofi/
git clone https://github.com/CheikhNaro/rofiDots.git /tmp/rofiDots
/tmp/rofiDots/install.sh
rm -rf /tmp/rofiDots
```

---

## Essential Keybindings

All bindings are defined in [`mango/modules/binds.toml`](mango/modules/binds.toml).

### Applications & Tools
| Keybind | Action |
|---|---|
| `Super + Return` | Open `kitty` terminal |
| `Super + K` | Open floating `kitty` terminal (`860x530`) |
| `Super + E` | Open the current directory with `xdg-open` |
| `Super + Shift + E` | Open `yazi` in floating `monstar` |
| `Super + 2` | Open Zen Browser |
| `Super + C` | Open rofi calculator (`rofi-calc`, live result) |
| `Super + G` | Open rofi Google Lens (`google-lens.sh`) |
| `Super + B` | Open Junction |
| `Super + S` | Open Spotify |
| `Super + T` | Open Telegram |
| `Super + D` | Open Discord (Wayland) |

### Launchers, Menus & Widgets
| Keybind | Action |
|---|---|
| `Alt + Space` | Toggle `rofiLauncher` ([rofiDots](https://github.com/CheikhNaro/rofiDots)) |
| `Super + Alt + Space` | Toggle Rofi transparency + blur (`style-toggle.sh`) |
| `Super + L` | Toggle `rofiPowerMenu` ([rofiDots](https://github.com/CheikhNaro/rofiDots)) |
| `Super + .` | Toggle `rofiMojiPicker` ([rofiDots](https://github.com/CheikhNaro/rofiDots)) |
| `Super + W` | Open `quickpaper` wallpaper picker |
| `Super + Shift + W` | Open `quickpaper wallhaven` |
| `Print` | Open screenshot tool (`quickScreenShot`, or rofi `screenshot.sh` — see `binds.toml`) |
| `Super + V` | Open rofi clipboard history (`clipboard.sh`, [rofiDots](https://github.com/CheikhNaro/rofiDots)) |
| `Super + ;` | Open rofi QR-code menu (`qrcode.sh`, [rofiDots](https://github.com/CheikhNaro/rofiDots)) |

### Window Management & Navigation
| Keybind | Action |
|---|---|
| `Ctrl + Q` | Close focused window (`killclient`) |
| `Super + F` | Toggle floating mode |
| `Super + Shift + F` | Cycle active layout (`dwindle`, `tile`, etc.) |
| `Super + Up` / `Super + Down` | Toggle maximize |
| `Alt + Tab` | Window switcher (`snappy-switcher`) |
| `Alt + Arrows` | Focus window directionally |
| `Super + Alt + Arrows` | Move window directionally (cross-monitor) |
| `Super + Shift + Arrows` | Resize focused window (`±50px`) |
| `Super + Left Click` | Move window with mouse |
| `Super + Right Click` | Resize window with mouse |

### Tags, Scratchpad & Overview
| Keybind | Action |
|---|---|
| `Super + 1..0` | Switch to tag `1..10` (`ws.sh` — `1–5` primary, `6–10` secondary) |
| `Super + Shift + 1..0` | Move focused window to tag `1..10` |
| `Super + H` | Toggle scratchpad (`toggle_special_tag`) |
| `Super + Shift + H` | Send window to scratchpad (`tag_special_tag`) |
| `Super + Tab` | Toggle workspace overview (`toggleworkspaceoverview,all`) |
| `Super + ,` | Cycle previous overview (`overcircle,prev` — patched MangoWM) |
| `Super` (tap) | Toggle overview (`toggleoverview`) |
| `Super + PageUp` / `PageDown` | Switch to previous/next tag (`+ Alt` moves window) |
| `Super + Scroll Up/Down` | Switch to previous/next tag |
| `3-finger Swipe Up/Down` | Switch to next/previous tag |
| `4-finger Swipe Down` | Toggle workspace overview (`scroll_all`) |

### System & Monitors
| Keybind | Action |
|---|---|
| `Super + Space` | Open Rofi control center |
| `Super + N` | Toggle notifications |
| `Super + M` | Open monitor layout GUI (`mangomon_gui.py`) |
| `Super + P` | Toggle monitor output (`toggle-monitor.sh`) |
| `Super + Z` / `Super + G` | Rofi OCR (`ocr.sh`) / Google Lens (`google-lens.sh`) |
| `Super + X` / `Super + Shift + X` | Rofi color picker (`colorpicker.sh`) / color-picker history |
| `Super + Shift + R` | Hot-reload MangoWM config (`auto_reload_config=1` is enabled) |

---

## Ecosystem & Related Repositories

| Project | Repository | Role in this setup |
|---|---|---|
| **mangoWM** | [CheikhNaro/mangoWM](https://github.com/cheikhNaro/mangoWM) | Patched MangoWM Wayland compositor (`grow` animations, `overcircle`, scratchpad animations, live border IPC) |
| **rofiDots** | [CheikhNaro/rofiDots](https://github.com/CheikhNaro/rofiDots) | Rofi Wayland suite: `rofiLauncher`, `rofiPowerMenu`, and `rofiMojiPicker` |
| **quickWidgets** | [CheikhNaro/quickWidgets](https://github.com/CheikhNaro/quickWidgets) | Hub repository for all Quickshell widgets below |
| **quickScreenShot** | [CheikhNaro/quickScreenShot](https://github.com/CheikhNaro/quickScreenShot) | Legacy Quickshell screenshot overlay (current `Print` uses rofiDots `screenshot.sh`) |
| **quickPaper** | [CheikhNaro/quickPaper](https://github.com/CheikhNaro/quickPaper) | Slanted wallpaper carousel bound to `Super + W` |
| **quickSoundWave** | [CheikhNaro/quickSoundWave](https://github.com/CheikhNaro/quickSoundWave) | Audio-reactive bottom wave visualizer launched in `autostart.toml` |
| **matugen** | [InioX/matugen](https://github.com/InioX/matugen) | Generates every color file from the current wallpaper (config + templates in `matugen/`) |
| **awww** | [LGFae/awww](https://codeberg.org/LGFae/awww) | Wayland wallpaper daemon (`awww-daemon`), started by `mango/scripts/awww-autostart.sh` |
| **prism-lock** | [Hellcat5011/prism-lock](https://github.com/Hellcat5011/prism-lock) | Lockscreen using the matugen-generated palette |
| **iris** | [CheikhNaro/iris](https://github.com/CheikhNaro/iris) | Wayland color picker (Rofi colorpicker applet) |
| **gpu-screen-recorder** | [gpu-screen-recorder](https://flathub.org/fr/apps/com.dec05eba.gpu_screen_recorder) | Screen recording (Rofi control center) |
| **SwayOSD** | [ErikReider/SwayOSD](https://github.com/ErikReider/SwayOSD) | On-screen display (`swayosd-client` / `swayosd-focused.sh`) |
| **umbriel** | [noctalia-dev/umbriel](https://github.com/noctalia-dev/umbriel) | Alternative compositor IPC |
| **Linksy** | [LinkSy-mg/linksy-desktop](https://github.com/LinkSy-mg/linksy-desktop/releases) | Control-center Linksy button (Flatpak app) |
