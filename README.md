# mangoDots

Modular configuration for **[MangoWM](https://github.com/cheikhNaro/mangoWM)** — a fast, feature-rich Wayland compositor.

> **Important:**
> 1. This configuration relies on features from my patched fork of MangoWM: **[CheikhNaro/mangoWM](https://github.com/cheikhNaro/mangoWM)** (branch `main` / `perso-0.19.9`).
> 2. **Theming is handled by [matugen](https://github.com/InioX/matugen)** (colors generated from the wallpaper) and the **wallpaper by [awww](https://codeberg.org/LGFae/awww)** (`awww-daemon`). Noctalia is no longer the theme/wallpaper engine — it is only used as the desktop shell (panels, notifications, control center).
> 3. **Install the requirements beforehand:** `mangoWM` (patched), `noctalia`, `matugen` and `awww` (`awww-daemon`). See [Theming & Wallpaper](#theming--wallpaper-matugen--awww).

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

Earlier versions of this setup used Noctalia as the theme generator **and** wallpaper daemon. That is no longer the case:

- **[matugen](https://github.com/InioX/matugen)** generates all color files from the current wallpaper, using `matugen/config.toml`, `matugen/templates/` and the post-hooks in `matugen/scripts/`.
- **[awww](https://codeberg.org/LGFae/awww)** is the Wayland wallpaper daemon (`awww-daemon`), started from `mango/modules/autostart.conf` via `mango/scripts/awww-autostart.sh` (it fades the wallpaper in instead of restoring it instantly from cache).

Noctalia still runs as the desktop shell (panels, notifications, control center), but its own theming and wallpaper engine are disabled: `noctalia/theme.toml` sets every `enable_*_templates = false`, and `noctalia/shell.toml` keeps `[wallpaper] enabled = false`.

### Installing the dependencies

Void Linux:

```bash
sudo xbps-install -S matugen awww imagemagick
```

Other distributions: install the equivalent `matugen` and `awww` packages (`awww` provides both `awww` and `awww-daemon`), plus ImageMagick for the Rofi preview images.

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
├── config.conf              # Main entry point sourcing all modules
├── modules/
│   ├── animations.conf      # Window, tag, layer, overview, and grow animations
│   ├── appearance.conf      # Borders, gaps, blur, shadows, corner radius
│   ├── autostart.conf       # Session services (awww, Noctalia, waybar, quickSoundWave, etc.)
│   ├── binds.conf           # Keybindings and mouse bindings
│   ├── env.conf             # Wayland / toolkit environment variables
│   ├── input.conf           # Keyboard, touchpad, and pointer settings
│   ├── layer_rules.conf     # Layer-shell rules (rofi, quickPaper, quickSoundWave, etc.)
│   ├── layout.conf          # Dwindle, scroller, master-stack, and tag layouts
│   ├── monitors.conf        # Monitor layout, scale, and refresh rates
│   └── rules.conf           # Per-app window rules
├── patches/
│   └── mangowm.patch        # Custom patch maintained against upstream MangoWM
└── scripts/
    ├── awww-autostart.sh    # Start awww-daemon and fade in the last wallpaper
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
├── templates/               # Color templates (rofi, kitty, GTK, waybar, swaync, swayosd, quickSoundWave, prism-lock, spicetify, ...)
└── scripts/                 # Post-hook helpers (restart-swayosd, gruvbox-plus-icons-apply, sddm-pixie-sync)

noctalia/
├── shell.toml               # Noctalia shell layout and widget configuration
├── theme.toml               # Noctalia theming disabled (matugen handles colors)
└── templates/               # Legacy Noctalia templates (no longer used)

# Installed separately from their own repositories (required by binds.conf & autostart.conf):
quickshell/                  # From https://github.com/CheikhNaro/quickWidgets
├── quickScreenShot/         # Wayland screenshot & capture overlay (Print)
├── quickPaper/              # Slanted wallpaper carousel (Super + W)
└── quickSoundWave/          # Audio-reactive bottom wave visualizer (autostart)

rofi/                        # From https://github.com/CheikhNaro/rofiDots
├── config.rasi              # Main Rofi config (rofiLauncher)
├── colors.rasi              # matugen-generated color palette
├── modules/                 # launcher/ and applets/ themes (control-center, powermenu, emoji, rofipaper, ...)
├── fonts/                   # Bundled fonts (Nerd Font, Noto Color Emoji, Ubuntu, Anton, Feather)
├── assets/                  # Side/powermenu artwork, feather icons & emoji category lists
└── scripts/
    ├── launcher.sh          # rofiLauncher (Alt + Space)
    ├── style-toggle.sh      # Transparency + blur toggle (Super + Alt + Space)
    ├── control-center.sh    # Control center (Super + Space)
    ├── powermenu.sh         # rofiPowerMenu (Super + L)
    ├── emoji.sh             # rofiMojiPicker (Super + .)
    ├── calculator.sh        # rofiCalculator (Super + C)
    ├── rofipaper.sh         # Wallpaper browser/applyer (Super + W)
    └── side-image.sh        # Syncs side.jpg & powermenu.jpg with wallpaper
```

> **Required Companion Repositories:** `quickshell/` and `rofi/` are not bundled directly in `mangoDots` — you **must install** **[CheikhNaro/quickWidgets](https://github.com/CheikhNaro/quickWidgets)** (into `$HOME/.config/quickshell/`) and **[CheikhNaro/rofiDots](https://github.com/CheikhNaro/rofiDots)** (into `$HOME/.config/rofi/`) so the launcher, power menu, emoji picker, wallpaper carousel, screenshot overlay, and sound wave visualizer work.

---

## Installing `mangoDots`

### Automated Install

```bash
git clone https://github.com/CheikhNaro/mangoDots.git
cd mangoDots
chmod +x install.sh
./install.sh
```

The script backs up any existing `$HOME/.config/mango` and `$HOME/.config/matugen` directories (to `*.bak.<timestamp>`), copies the MangoWM configuration into `$HOME/.config/mango`, installs the matugen `config.toml` (expanding `$HOME`), `templates/` and `scripts/`, makes all scripts executable, and installs the Noctalia `shell.toml` and `theme.toml` into `$HOME/.config/noctalia/` (Noctalia theming stays disabled; colors come from matugen).

### Manual Install

```bash
mkdir -p "$HOME/.config/noctalia" "$HOME/.config/matugen"

# MangoWM
cp -a mango "$HOME/.config/mango"
chmod +x "$HOME/.config/mango/scripts/"*.sh "$HOME/.config/mango/scripts/"*.py

# matugen (themes)
cp -a matugen/templates matugen/scripts "$HOME/.config/matugen/"
sed "s|\$HOME|$HOME|g" matugen/config.toml > "$HOME/.config/matugen/config.toml"
chmod +x "$HOME/.config/matugen/scripts/"*.sh

# Noctalia shell (theming disabled)
cp -a noctalia/templates "$HOME/.config/noctalia/"
cp noctalia/shell.toml "$HOME/.config/noctalia/shell.toml"
sed "s|\$HOME|$HOME|g" noctalia/theme.toml > "$HOME/.config/noctalia/theme.toml"
```

### Companion Widgets & Rofi (Required)

Install **[quickWidgets](https://github.com/CheikhNaro/quickWidgets)** and **[rofiDots](https://github.com/CheikhNaro/rofiDots)** so all keybindings and autostart services work:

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

All bindings are defined in [`mango/modules/binds.conf`](mango/modules/binds.conf).

### Applications & Tools
| Keybind | Action |
|---|---|
| `Super + Return` | Open `foot` terminal |
| `Super + K` | Open floating `foot` terminal (`860x530`) |
| `Super + E` | Open `luciole` file manager |
| `Super + Shift + E` | Open `yazi` in floating `kitty` |
| `Super + 2` | Open Zen Browser |
| `Super + C` | Open rofi calculator (`rofi-calc`, live result) |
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
| `Super + W` | Open `rofipaper` wallpaper browser ([rofiDots](https://github.com/CheikhNaro/rofiDots)) |
| `Print` | Toggle `quickScreenShot` overlay ([quickScreenShot](https://github.com/CheikhNaro/quickScreenShot)) |
| `Super + V` | Toggle Noctalia clipboard history |

### Window Management & Navigation
| Keybind | Action |
|---|---|
| `Super + Q` / `Ctrl + Q` | Close focused window (`killclient`) |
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
| `Super + Tab` | Cycle overview (`overcircle,prev` — patched MangoWM) |
| `Super` (tap) | Toggle workspace overview (`toggleworkspaceoverview,all`) |
| `Super + PageUp` / `PageDown` | Switch to previous/next tag (`+ Alt` moves window) |
| `Super + Scroll Up/Down` | Switch to previous/next tag |
| `3-finger Swipe Up/Down` | Switch to next/previous tag |
| `4-finger Swipe Up/Down` | Enter/leave overview |

### System, Monitors & Noctalia
| Keybind | Action |
|---|---|
| `Super + Space` | Open Rofi control center |
| `Super + N` | Toggle Noctalia Notifications |
| `Super + I` | Open Noctalia Settings |
| `Super + M` | Open monitor layout GUI (`mangomon_gui.py`) |
| `Super + P` | Toggle monitor output (`toggle-monitor.sh`) |
| `Super + Z` / `Super + G` | Rofi OCR (`ocr.sh`) / Noctalia screen-toolkit toggle |
| `Super + X` / `Super + Shift + X` | Rofi color picker (`colorpicker.sh`) / Noctalia color-picker panel |
| `Super + Shift + R` | Hot-reload MangoWM config |

---

## Ecosystem & Related Repositories

| Project | Repository | Role in this setup |
|---|---|---|
| **mangoWM** | [CheikhNaro/mangoWM](https://github.com/cheikhNaro/mangoWM) | Patched MangoWM Wayland compositor (`grow` animations, `overcircle`, scratchpad animations, live border IPC) |
| **rofiDots** | [CheikhNaro/rofiDots](https://github.com/CheikhNaro/rofiDots) | Rofi Wayland suite: `rofiLauncher`, `rofiPowerMenu`, and `rofiMojiPicker` |
| **quickWidgets** | [CheikhNaro/quickWidgets](https://github.com/CheikhNaro/quickWidgets) | Hub repository for all Quickshell widgets below |
| **quickScreenShot** | [CheikhNaro/quickScreenShot](https://github.com/CheikhNaro/quickScreenShot) | Wayland screenshot & screen-capture overlay bound to `Print` |
| **quickPaper** | [CheikhNaro/quickPaper](https://github.com/CheikhNaro/quickPaper) | Slanted wallpaper carousel bound to `Super + W` |
| **quickSoundWave** | [CheikhNaro/quickSoundWave](https://github.com/CheikhNaro/quickSoundWave) | Audio-reactive bottom wave visualizer launched in `autostart.conf` |
| **matugen** | [InioX/matugen](https://github.com/InioX/matugen) | Generates every color file from the current wallpaper (config + templates in `matugen/`) |
| **awww** | [LGFae/awww](https://codeberg.org/LGFae/awww) | Wayland wallpaper daemon (`awww-daemon`), started by `mango/scripts/awww-autostart.sh` |
| **prism-lock** | [Hellcat5011/prism-lock](https://github.com/Hellcat5011/prism-lock) | Lockscreen using the matugen-generated palette |
| **iris** | [CheikhNaro/iris](https://github.com/CheikhNaro/iris) | Wayland color picker (Rofi colorpicker applet) |
| **gpu-screen-recorder** | [gpu-screen-recorder](https://flathub.org/fr/apps/com.dec05eba.gpu_screen_recorder) | Screen recording (Rofi control center) |
| **SwayOSD** | [ErikReider/SwayOSD](https://github.com/ErikReider/SwayOSD) | On-screen display (`swayosd-client` / `swayosd-focused.sh`) |
| **umbriel** | [noctalia-dev/umbriel](https://github.com/noctalia-dev/umbriel) | Alternative compositor IPC |
| **Linksy** | [LinkSy-mg/linksy-desktop](https://github.com/LinkSy-mg/linksy-desktop/releases) | Control-center Linksy button (Flatpak app) |
| **Noctalia** | [noctalia-dev/noctalia-shell](https://github.com/noctalia-dev/noctalia-shell) | Optional desktop shell (theming and wallpapers disabled; matugen handles colors) |
