# mangoDots

Modular configuration for **[MangoWM](https://github.com/CheikhNaro/mangoWM)** — a fast, feature-rich Wayland compositor.

> **Important:**
> 1. This configuration relies on features from my patched fork of MangoWM: **[CheikhNaro/mangoWM](https://github.com/CheikhNaro/mangoWM)** (branch `main` / `perso-0.19.9`).
> 2. MangoWM is used here together with **[Noctalia](https://github.com/noctalia-dev/noctalia-shell)** (desktop shell, control center, notifications, wallpaper daemon, and live color/template generator). **Install both `mangoWM` and `noctalia` beforehand** so autostart, keybindings, and dynamic theming work out of the box.

---

## Showcase

| | |
|:---:|:---:|
| ![showcase_1](showcase/images/showcase_1.png) | ![showcase_2](showcase/images/showcase_2.png) |
| ![showcase_3](showcase/images/showcase_3.png) | ![showcase_4](showcase/images/showcase_4.png) |
| ![showcase_5](showcase/images/showcase_5.png) | ![showcase_6](showcase/images/showcase_6.png) |

<video src="showcase/videos/demo.mp4" controls poster="showcase/images/showcase_1.png" width="100%"></video>

[Watch the demo video](showcase/videos/demo.mp4)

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
   git clone https://github.com/CheikhNaro/mangoWM.git "$HOME/mangoWM"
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

## Configuration Structure

```text
mango/
├── config.conf              # Main entry point sourcing all modules
├── modules/
│   ├── animations.conf      # Window, tag, layer, overview, and grow animations
│   ├── appearance.conf      # Borders, gaps, blur, shadows, corner radius
│   ├── autostart.conf       # Session services (Noctalia, waybar, quickSoundWave, etc.)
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
    ├── cycle-layout.sh      # Cycle through active layouts
    ├── gtk-dark.sh          # Apply dark GTK theme preference
    ├── mangomon_gui.py      # GUI monitor configuration helper
    ├── quickpaper.sh        # Toggle quickPaper wallpaper picker
    ├── redistribute-tags.sh # Redistribute tags across connected monitors
    ├── toggle-monitor.sh    # Toggle monitor output state
    ├── ws.sh                # Workspace / tag helper
    └── xft-dpi.sh           # Sync Xft DPI for XWayland apps

noctalia/
├── shell.toml               # Noctalia shell layout and widget configuration
├── theme.toml               # Noctalia template hooks and output paths
└── templates/               # Color templates (mango-border, rofi, quickWidgets, waybar, etc.)

# Installed separately from their own repositories (required by binds.conf & autostart.conf):
quickshell/                  # From https://github.com/CheikhNaro/quickWidgets
├── quickScreenShot/         # Wayland screenshot & capture overlay (Print)
├── quickPaper/              # Slanted wallpaper carousel (Super + W)
└── quickSoundWave/          # Audio-reactive bottom wave visualizer (autostart)

rofi/                        # From https://github.com/CheikhNaro/rofiDots
├── config.rasi              # Main Rofi config (rofiLauncher)
├── colors.rasi              # Noctalia-generated color palette
├── noctalia.rasi            # Noctalia theme overrides
├── modules/                 # Modular themes (mainbox, powermenu, emoji, etc.)
├── assets/                  # Side/powermenu artwork & emoji category lists
└── scripts/
    ├── rofi-launcher.sh     # rofiLauncher (Alt + Space)
    ├── rofi-style-toggle.sh # Transparency + blur toggle (Super + Alt + Space)
    ├── rofi-powermenu.sh    # rofiPowerMenu (Super + L)
    ├── rofi-emoji.sh        # rofiMojiPicker (Super + .)
    └── rofi-side-image.sh   # Syncs side.jpg & powermenu.jpg with wallpaper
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

The script backs up any existing `$HOME/.config/mango` directory (to `$HOME/.config/mango.bak.<timestamp>`), copies the MangoWM configuration into `$HOME/.config/mango`, makes all scripts in `$HOME/.config/mango/scripts/` executable, and installs the Noctalia `shell.toml`, `theme.toml` (expanding `$HOME`), and `templates/` into `$HOME/.config/noctalia/`.

### Manual Install

```bash
mkdir -p "$HOME/.config/noctalia"
cp -a mango "$HOME/.config/mango"
chmod +x "$HOME/.config/mango/scripts/"*.sh "$HOME/.config/mango/scripts/"*.py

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
| `Super + C` | Open GNOME Calculator |
| `Super + B` | Open Junction |
| `Super + S` | Open Spotify |
| `Super + T` | Open Telegram |
| `Super + D` | Open Discord (Wayland) |

### Launchers, Menus & Widgets
| Keybind | Action |
|---|---|
| `Alt + Space` | Toggle `rofiLauncher` ([rofiDots](https://github.com/CheikhNaro/rofiDots)) |
| `Super + Alt + Space` | Toggle Rofi transparency + blur (`rofi-style-toggle.sh`) |
| `Super + L` | Toggle `rofiPowerMenu` ([rofiDots](https://github.com/CheikhNaro/rofiDots)) |
| `Super + .` | Toggle `rofiMojiPicker` ([rofiDots](https://github.com/CheikhNaro/rofiDots)) |
| `Super + W` | Toggle `quickPaper` wallpaper carousel ([quickPaper](https://github.com/CheikhNaro/quickPaper)) |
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
| `Super + Space` | Toggle Noctalia Control Center |
| `Super + N` | Toggle Noctalia Notifications |
| `Super + I` | Open Noctalia Settings |
| `Super + M` | Open monitor layout GUI (`mangomon_gui.py`) |
| `Super + P` | Toggle monitor output (`toggle-monitor.sh`) |
| `Super + Z` / `Super + G` | Noctalia Screen Toolkit OCR / toggle |
| `Super + X` / `Super + Shift + X` | Noctalia Color Picker pick / panel |
| `Super + Shift + R` | Hot-reload MangoWM config |

---

## Ecosystem & Related Repositories

| Project | Repository | Role in this setup |
|---|---|---|
| **mangoWM** | [CheikhNaro/mangoWM](https://github.com/CheikhNaro/mangoWM) | Patched MangoWM Wayland compositor (`grow` animations, `overcircle`, scratchpad animations, live border IPC) |
| **rofiDots** | [CheikhNaro/rofiDots](https://github.com/CheikhNaro/rofiDots) | Rofi Wayland suite: `rofiLauncher`, `rofiPowerMenu`, and `rofiMojiPicker` |
| **quickWidgets** | [CheikhNaro/quickWidgets](https://github.com/CheikhNaro/quickWidgets) | Hub repository for all Quickshell widgets below |
| **quickScreenShot** | [CheikhNaro/quickScreenShot](https://github.com/CheikhNaro/quickScreenShot) | Wayland screenshot & screen-capture overlay bound to `Print` |
| **quickPaper** | [CheikhNaro/quickPaper](https://github.com/CheikhNaro/quickPaper) | Slanted wallpaper carousel bound to `Super + W` |
| **quickSoundWave** | [CheikhNaro/quickSoundWave](https://github.com/CheikhNaro/quickSoundWave) | Audio-reactive bottom wave visualizer launched in `autostart.conf` |
| **Noctalia** | [noctalia-dev/noctalia-shell](https://github.com/noctalia-dev/noctalia-shell) | Desktop shell, control center, and live palette source (`$HOME/.cache/noctalia/mango-border.conf`) |
