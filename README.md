# mangoDots

Modular configuration for **[MangoWM](https://github.com/cheikhNaro/mangoWM)** — a fast, feature-rich Wayland compositor.

> **Important:**
> 1. This configuration relies on features from my patched fork of MangoWM: **[CheikhNaro/mangoWM](https://github.com/cheikhNaro/mangoWM)** (branch `perso-0.19.23`; `main` is upstream). `install.sh` clones, builds and installs this fork automatically (skip with `SKIP_MANGO=1` or `SKIP_SYSTEM=1`).
> 2. **Theming is handled by [matugen](https://github.com/InioX/matugen)** (colors generated from the wallpaper) and the **wallpaper by [awww](https://codeberg.org/LGFae/awww)** (`awww-daemon`).
> 3. **`install.sh` installs everything else:** distribution packages, quickScreenShot, quickPaper, quickSoundWave, the Gruvbox Plus and Adwaita Colors icon themes, and the SDDM theme. See [Automated Install](#automated-install).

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

## Automated Install

One-liner (downloads the repository to a temporary directory, requires `curl` and `tar`):

```bash
curl -fsSL https://raw.githubusercontent.com/CheikhNaro/mangoDots/main/install.sh | bash
```

Or from a local clone:

```bash
git clone https://github.com/CheikhNaro/mangoDots.git
cd mangoDots
./install.sh
```

What `install.sh` does:
- Detects the distribution and package manager (`xbps`, `apt`, `dnf`, `pacman`), installs the core and optional packages available in the repositories, and lists the unavailable ones at the end.
- Clones, builds and installs the patched **MangoWM** on branch `perso-0.19.23` into `/usr` (existing `/etc/mango/config.*` files are backed up first). Skip with `SKIP_MANGO=1`; `SKIP_SYSTEM=1` skips MangoWM as well as the SDDM/cursor system setup.
- Backs up existing targeted configs to `*.bak.<timestamp>` (config directories, `~/.faces`, fonts directory, replaced `~/.local/bin` helpers, replaced cursor/icon themes in `${XDG_DATA_HOME:-$HOME/.local/share}/icons.bak.<timestamp>`).
- Copies `mango/` to `~/.config/mango`, the matugen `config.toml` (expanding `$HOME`), `templates/` and `scripts/`, the bundled app configs (`rofi`, `kitty`, `foot`, `yazi`, `luciole`, `snappy-switcher`, `swaync`, `quickpaper`, `quickSoundWave`, `telegram-desktop`, `spicetify`, `swayosd`, `cava`, `btop`, `fastfetch`, `prism-lock`, `Vencord`), `noctalia/`, the avatar images (`faces/` → `~/.faces`), fonts into `${XDG_DATA_HOME:-$HOME/.local/share}/fonts/rofiDots`, cursor themes (`volantes`, `skyrim`) into `${XDG_DATA_HOME:-$HOME/.local/share}/icons`, `local-bin/` helpers into `~/.local/bin/`, and the theme-only directories (`zapfast/themes`, `zed/themes`) without overwriting the rest of those configs. All scripts are marked executable and paths stored as `$HOME/...` in `matugen/config.toml`, `spicetify/config-xpui.ini`, `swayosd/config.toml` and `prism-lock/config.toml` are expanded at install time.
- Builds and installs **quickScreenShot** (`main`) into `~/.config/quickscreenshot/` (`qss` + `config.json`), **quickPaper** (branch `C`) into `~/.local/bin/quickpaper` + `~/.config/quickpaper/`, and **quickSoundWave** into `~/.local/bin/quickSoundWave` + `~/.config/quickSoundWave/` (where the autostart expects it); existing configs are backed up beforehand.
- Downloads and installs **Gruvbox Plus** v6.7.0 (`Gruvbox-Plus-Dark`, `Gruvbox-Plus-Light`) and **[Adwaita Colors](https://github.com/dpejoh/Adwaita-Colors)** (via `setup -i -u -f`) into `${XDG_DATA_HOME:-$HOME/.local/share}/icons`; skip with `SKIP_ICONS=1`. Adwaita Colors requires the base `adwaita-icon-theme` package.
- With sudo, installs the SDDM `pixie` theme to `/usr/share/sddm/themes/pixie`, `/etc/sddm.conf`, `/etc/sddm.conf.d/{theme,cursor}.conf`, `/etc/sddm/Xsetup` and the `volantes` cursor to `/usr/share/icons/volantes` (existing `/etc/sddm*` files are backed up first), and gives the user ownership of `theme.conf`/`current-wallpaper.jpg` so matugen can refresh them.
- Prints a summary (status of MangoWM, quick tools and icons, backup locations), the rofi commands, and the optional external tools to install manually.

Environment variables: `SKIP_DEPS=1` (skip distribution packages), `SKIP_SYSTEM=1` (skip MangoWM + SDDM/cursor system setup), `SKIP_MANGO=1` (skip only patched MangoWM), `SKIP_ICONS=1` (skip Gruvbox Plus / Adwaita Colors). `MANGO_BRANCH` and `QUICKPAPER_BRANCH` can override the default branches.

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

`install.sh` performs these steps automatically on branch `perso-0.19.23`. For a manual build:

1. **Install build dependencies** (names vary by distribution; `install.sh` knows the equivalents for Void, Debian/Ubuntu, Fedora and Arch):
   - `meson`, `ninja`, `gcc`, `pkg-config`
   - `wlroots` **0.20** (dev), `scenefx` **0.5** (dev), `wayland` (dev + scanner), `wayland-protocols`
   - `libinput` >= 1.27.1 (dev), `libxkbcommon` (dev), `pixman` (dev), `libdrm` (dev), `pcre2` (dev), `cJSON` (dev)
   - `pangocairo` (dev), `GLESv2` (dev), `libjpeg` (dev)
   - `libxcb`, `xcb-icccm`, `xcb-randr` + `xwayland` (enabled by default in meson for XWayland support)

2. **Clone, build, and install** (branch `perso-0.19.23`):
   ```bash
   git clone --branch perso-0.19.23 https://github.com/cheikhNaro/mangoWM.git "$HOME/mangoWM"
   cd "$HOME/mangoWM"

   meson setup build --prefix=/usr --sysconfdir=/etc --buildtype=release
   ninja -C build
   sudo ninja -C build install
   ```

3. **Verify the installation**:
   ```bash
   mango -v
   strings /usr/bin/mango | grep scratchpad_animation_type
   ```

> **Version requirements:** MangoWM 0.19.23 needs `wlroots-0.20`, `scenefx-0.5`, `libinput >= 1.27.1`, `wayland-server >= 1.23.1` and XWayland (`xcb`, `xcb-icccm`, `xcb-randr`). If your distribution does not provide these versions (for example Ubuntu 24.04 lacks wlroots 0.20 / scenefx 0.5 dev packages), `install.sh` skips the MangoWM build with a warning; build the dependencies from source or use a newer distribution release.

---

## Theming & Wallpaper (`matugen` + `awww`)

- **[matugen](https://github.com/InioX/matugen)** generates all color files from the current wallpaper, using `matugen/config.toml`, `matugen/templates/` and the post-hooks in `matugen/scripts/`.
- **[awww](https://codeberg.org/LGFae/awww)** is the Wayland wallpaper daemon (`awww-daemon`). `mango/modules/autostart.toml` runs `awwwStart` (a small helper installed in `~/.local/bin/awwwStart`, equivalent to `mango/scripts/awww-autostart.sh`) which starts `awww-daemon --no-cache` and fades in the last wallpaper.

### Installing the dependencies

The configuration is **MangoWM + bash/Python + matugen**. Core requirements:

| Dependency | Used for | Void Linux package |
|---|---|---|
| patched **MangoWM** (`mango`, `mmsg`) | Compositor and IPC | built from source by `install.sh` (branch `perso-0.19.23`) |
| **matugen** | Color generation from wallpaper | `matugen` |
| **awww** (`awww`, `awww-daemon`) | Wallpaper daemon; `awwwStart` helper in `~/.local/bin` | `awww` |
| **jq** | Parsing `mmsg` / `wlr-randr` / matugen JSON | `jq` |
| **python3** + PyGObject + Cairo + Pillow | `mangomon_gui.py`, `polkit-agent-rofi.py`, `polkit-eye-overlay.py` | `python3` `python3-gobject` `python3-cairo` `python3-Pillow` |
| GTK3 + layer-shell + polkit GIR | Polkit agent and monitor GUI | `gtk+3` `gtk-layer-shell` `polkit` |
| **rofi** (+ `rofiDots`) | Polkit prompt, launcher, menus, screenshot/clipboard applets | `rofi` |
| **wl-clipboard** (`wl-paste`) | Clipboard watchers in `autostart.toml` | `wl-clipboard` |
| **clipse** / `clipse-gui` | Clipboard daemon from `autostart.toml` | `clipse` (upstream/source on other distros) |
| **swayidle** + **wlr-randr** | Idle/lock/suspend and DPMS control | `swayidle` `wlr-randr` |
| **prism-lock** | Screen locker (`swayidle.sh`) | bundled in `local-bin/` → `~/.local/bin/prism-lock` |
| **SwayOSD** (`swayosd-server`, `swayosd-client`) + PipeWire (`pw-play`) | Volume/brightness/media OSD | `SwayOSD` `pipewire` |
| **waybar** | Status bar | `waybar` |
| **snappy-switcher** | Alt+Tab window switcher | upstream/source (not packaged) |
| **libnotify** (`notify-send`) | Layout/monitor notifications | `libnotify` |
| **grim** + **wtype** + **wayfreeze** | Polkit eye-overlay capture, input forwarding and rofi screenshot freeze | `grim` `wtype` `wayfreeze` (upstream/source) |
| **gnome-keyring** | Secret service / SSH agent | `gnome-keyring` |
| **dbus** (`dbus-update-activation-environment`) | Session activation environment | `dbus` |
| **xdg-desktop-portal** (+ GTK backend) | File pickers / portals | `xdg-desktop-portal` `xdg-desktop-portal-gtk` |
| **xhost** + **xrdb** | XWayland access and DPI sync (`xft-dpi.sh`) | `xhost` `xrdb` |
| **kitty**, **yazi**, **nautilus**, **luciole** | Terminal and file-manager keybindings / autostart service | `kitty` `yazi` `nautilus` `luciole` |
| **quickScreenShot** / **quickPaper** / **quickSoundWave** | Screenshot tool (`Print`), wallpaper picker (`Super + W`), audio wave visualizer (autostart) | built and installed by `install.sh` |
| **Gruvbox Plus** / **Adwaita Colors** | Icon themes (`Gruvbox-Plus-{Dark,Light}`, `Adwaita-*`) | installed by `install.sh` (needs `adwaita-icon-theme`) |
| **ImageMagick** | Optional image conversion (Rofi previews in companion `rofiDots`) | `ImageMagick` |
| **SDDM** + bundled `pixie` theme | Login screen; theme, fonts (`FlexRounded`, `MaterialDesignIcons`) and cursor (`volantes`) are bundled in this repo | `sddm` |

One-liner for the common session packages on Void Linux:

```bash
sudo xbps-install -S git curl unzip zip ca-certificates meson ninja gcc make pkgconf \
  matugen awww jq python3 python3-gobject python3-cairo python3-Pillow \
  gtk+3 gtk-layer-shell polkit rofi wl-clipboard cliphist swayidle wlr-randr SwayOSD \
  pipewire wireplumber libnotify grim wtype gnome-keyring dbus \
  xdg-desktop-portal xdg-desktop-portal-gtk xhost xrdb \
  kitty yazi nautilus luciole ImageMagick sddm adwaita-icon-theme clipse
```

Other distributions: install the equivalent packages; `install.sh` supports Debian/Ubuntu (`apt`), Fedora (`dnf`) and Arch (`pacman`) too and skips packages unavailable in their repositories. `snappy-switcher` and `wayfreeze` are not packaged and must be installed from upstream/source (links below). `prism-lock`, `quickpaper`, `iris` and the helper scripts (`awwwStart`, `gtk-theme-reload`, `adwaita-icon-sync`, `wallpaper-set`, `gen-fetes.py`) are bundled in `local-bin/` and installed to `~/.local/bin/`. `quickshell` is optional — it is only needed by the overlays of companion `rofiDots` (window picker/recording), not by `mangoDots` itself.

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
├── kwinoutputconfig.json    # /var/lib/sddm/.config/kwinoutputconfig.json (KWin monitor layout)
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

# Installed/built by install.sh in addition to the bundled configs:
~/.config/quickscreenshot/{qss,config.json}        # quickScreenShot (Print key)
~/.config/quickSoundWave/{quickSoundWave,config.json}  # quickSoundWave (autostart)
~/.local/bin/quickSoundWave                        # built quickSoundWave binary
~/.local/share/icons/Gruvbox-Plus-{Dark,Light}/    # Gruvbox Plus icon theme
~/.local/share/icons/Adwaita-*/                    # Adwaita Colors variants
```

> **Companion tools:** `install.sh` builds and installs **[quickScreenShot](https://github.com/CheikhNaro/quickScreenShot)** (`main`), **[quickPaper](https://github.com/CheikhNaro/quickPaper)** (branch `C`), **[quickSoundWave](https://github.com/CheikhNaro/quickSoundWave)** and the icon themes **[Gruvbox Plus](https://github.com/SylEleuth/gruvbox-plus-icon-pack)** (v6.7.0) and **[Adwaita Colors](https://github.com/dpejoh/Adwaita-Colors)** automatically. No external Quickshell widget repository is required. The `rofi/` configuration is bundled in `mangoDots` and also maintained standalone in **[CheikhNaro/rofiDots](https://github.com/CheikhNaro/rofiDots)**; running the `rofiDots` installer additionally provides the full rofi dependency set and the `rofi-blocks` plugin used by the calculator.

---

## Manual Install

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
sudo mkdir -p /var/lib/sddm/.config
sudo cp -a sddm/kwinoutputconfig.json /var/lib/sddm/.config/kwinoutputconfig.json
sudo chown sddm:sddm /var/lib/sddm/.config/kwinoutputconfig.json
# Keep theme.conf and current-wallpaper.jpg writable so matugen can refresh them
sudo chown "$USER:$USER" /usr/share/sddm/themes/pixie/theme.conf \
  /usr/share/sddm/themes/pixie/assets/current-wallpaper.jpg

# Theme-only configs (keep the rest of the app config)
mkdir -p "$HOME/.config/zapfast/themes" "$HOME/.config/zed/themes"
cp -a zapfast/themes/. "$HOME/.config/zapfast/themes/"
cp -a zed/themes/. "$HOME/.config/zed/themes/"

# Noctalia
mkdir -p "$HOME/.config/noctalia"
cp -a noctalia/templates "$HOME/.config/noctalia/"
cp noctalia/shell.toml "$HOME/.config/noctalia/shell.toml"
sed "s|\$HOME|$HOME|g" noctalia/theme.toml > "$HOME/.config/noctalia/theme.toml"

# quickScreenShot (main) -> ~/.config/quickscreenshot
git clone https://github.com/CheikhNaro/quickScreenShot.git /tmp/quickScreenShot
make -C /tmp/quickScreenShot
mkdir -p "$HOME/.config/quickscreenshot"
install -Dm755 /tmp/quickScreenShot/qss "$HOME/.config/quickscreenshot/qss"
install -Dm644 /tmp/quickScreenShot/config.json "$HOME/.config/quickscreenshot/config.json"

# quickPaper (branch C)
git clone --branch C https://github.com/CheikhNaro/quickPaper.git /tmp/quickPaper
make -C /tmp/quickPaper
make -C /tmp/quickPaper install PREFIX="$HOME/.local" CONFDIR="$HOME/.config/quickpaper"

# quickSoundWave
git clone https://github.com/CheikhNaro/quickSoundWave.git /tmp/quickSoundWave
make -C /tmp/quickSoundWave
install -Dm755 /tmp/quickSoundWave/quickSoundWave "$HOME/.local/bin/quickSoundWave"
install -Dm755 /tmp/quickSoundWave/quickSoundWave "$HOME/.config/quickSoundWave/quickSoundWave"
test -f "$HOME/.config/quickSoundWave/config.json" || \
  install -Dm644 /tmp/quickSoundWave/config.json "$HOME/.config/quickSoundWave/config.json"

# Icônes Gruvbox Plus (v6.7.0)
curl -fsSL -o /tmp/gruvbox-plus.zip \
  https://github.com/SylEleuth/gruvbox-plus-icon-pack/releases/download/v6.7.0/gruvbox-plus-icon-pack-6.7.0.zip
unzip -q /tmp/gruvbox-plus.zip -d /tmp/gruvbox-plus
mkdir -p "${XDG_DATA_HOME:-$HOME/.local/share}/icons"
cp -a /tmp/gruvbox-plus/Gruvbox-Plus-Dark /tmp/gruvbox-plus/Gruvbox-Plus-Light \
  "${XDG_DATA_HOME:-$HOME/.local/share}/icons/"

# Icônes Adwaita Colors (nécessite le paquet adwaita-icon-theme)
git clone https://github.com/dpejoh/Adwaita-Colors.git /tmp/Adwaita-Colors
(cd /tmp/Adwaita-Colors && bash setup -i -u -f -p="${XDG_DATA_HOME:-$HOME/.local/share}/icons")
```

---

## Rofi Suite (bundled)

The Rofi suite is bundled in `rofi/` and installed automatically into `~/.config/rofi`. It is also maintained standalone in **[rofiDots](https://github.com/CheikhNaro/rofiDots)**. For the complete rofi dependency set (including optional applets) and the `rofi-blocks` plugin required by the calculator, run the rofiDots installer:

```bash
curl -fsSL https://raw.githubusercontent.com/CheikhNaro/rofiDots/main/install.sh | bash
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
| `Super + C` | Open rofi calculator (`rofi-blocks` + `qalc`, live result) |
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
| `Super + W` | Open `quickpaper` wallpaper picker (`~/.local/bin/quickpaper`) |
| `Super + Shift + W` | Open `quickpaper wallhaven` |
| `Print` | Open screenshot tool (`quickScreenShot` : `~/.config/quickscreenshot/qss`) |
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
| **mangoWM** | [CheikhNaro/mangoWM](https://github.com/cheikhNaro/mangoWM) | Patched MangoWM Wayland compositor (branch `perso-0.19.23`; `grow` animations, `overcircle`, scratchpad animations, live border IPC) |
| **rofiDots** | [CheikhNaro/rofiDots](https://github.com/CheikhNaro/rofiDots) | Rofi Wayland suite: launcher, control center, power menu, emoji picker, clipboard, calculator (`rofi-blocks`), etc. |
| **rofi-blocks** | [OmarCastro/rofi-blocks](https://github.com/OmarCastro/rofi-blocks) | Rofi plugin used by the calculator (vendored in `rofiDots/rofi-blocks`, installed by the rofiDots installer) |
| **quickScreenShot** | [CheikhNaro/quickScreenShot](https://github.com/CheikhNaro/quickScreenShot) | Standalone Wayland screenshot tool bound to `Print` (built from `main`, installed to `~/.config/quickscreenshot/`) |
| **quickPaper** | [CheikhNaro/quickPaper](https://github.com/CheikhNaro/quickPaper) | Wallpaper picker bound to `Super + W` / `Super + Shift + W` (built from branch `C`, installed to `~/.local/bin/quickpaper`) |
| **quickSoundWave** | [CheikhNaro/quickSoundWave](https://github.com/CheikhNaro/quickSoundWave) | Audio-reactive bottom wave visualizer launched in `autostart.toml` (built and installed to `~/.local/bin/quickSoundWave` and `~/.config/quickSoundWave/`) |
| **gruvbox-plus-icon-pack** | [SylEleuth/gruvbox-plus-icon-pack](https://github.com/SylEleuth/gruvbox-plus-icon-pack) | Icon theme (`Gruvbox-Plus-Dark`, `Gruvbox-Plus-Light`) downloaded by `install.sh` |
| **Adwaita-Colors** | [dpejoh/Adwaita-Colors](https://github.com/dpejoh/Adwaita-Colors) | Colored Adwaita icon variants installed by `install.sh` |
| **matugen** | [InioX/matugen](https://github.com/InioX/matugen) | Generates every color file from the current wallpaper (config + templates in `matugen/`) |
| **awww** | [LGFae/awww](https://codeberg.org/LGFae/awww) | Wayland wallpaper daemon (`awww-daemon`), started by `mango/scripts/awww-autostart.sh` |
| **prism-lock** | [Hellcat5011/prism-lock](https://github.com/Hellcat5011/prism-lock) | Lockscreen using the matugen-generated palette |
| **iris** | [CheikhNaro/iris](https://github.com/CheikhNaro/iris) | Wayland color picker (Rofi colorpicker applet) |
| **gpu-screen-recorder** | [gpu-screen-recorder](https://flathub.org/fr/apps/com.dec05eba.gpu_screen_recorder) | Screen recording (Rofi control center) |
| **SwayOSD** | [ErikReider/SwayOSD](https://github.com/ErikReider/SwayOSD) | On-screen display (`swayosd-client` / `swayosd-focused.sh`) |
| **umbriel** | [noctalia-dev/umbriel](https://github.com/noctalia-dev/umbriel) | Alternative compositor IPC |
| **Linksy** | [LinkSy-mg/linksy-desktop](https://github.com/LinkSy-mg/linksy-desktop/releases) | Control-center Linksy button (Flatpak app) |
