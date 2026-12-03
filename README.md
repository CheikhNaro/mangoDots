# mangoDots

Modular configuration for **[MangoWM](https://github.com/CheikhNaro/mangoWM)** — a fast, feature-rich Wayland compositor.

> **Important:** This configuration relies on features from my patched fork of MangoWM: **[CheikhNaro/mangoWM](https://github.com/CheikhNaro/mangoWM)** (branch `main` / `perso-0.19.9`). Install the patched compositor first so all animations, bindings, and IPC commands work as intended.

---

## Patched MangoWM (`CheikhNaro/mangoWM`)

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
```

---

## Installing `mangoDots`

### Automated Install

```bash
git clone https://github.com/CheikhNaro/mangoDots.git
cd mangoDots
chmod +x install.sh
./install.sh
```

The script backs up any existing `$HOME/.config/mango` directory (to `$HOME/.config/mango.bak.<timestamp>`) and copies the configuration into `$HOME/.config/mango`, making all scripts in `$HOME/.config/mango/scripts/` executable.

### Manual Install

```bash
mkdir -p "$HOME/.config"
cp -a mango "$HOME/.config/mango"
chmod +x "$HOME/.config/mango/scripts/"*.sh "$HOME/.config/mango/scripts/"*.py
```

---

## Ecosystem & Integrations

- **[quickWidgets](https://github.com/CheikhNaro/quickWidgets)** — Quickshell widgets (`quickScreenShot`, `quickPaper`, `quickSoundWave`) bound in `binds.conf` and `autostart.conf`.
- **[rofiDots](https://github.com/CheikhNaro/rofiDots)** — Rofi launcher, power menu, and emoji picker bound in `binds.conf`.
- **[Noctalia](https://github.com/noctalia-dev/noctalia-shell)** — `config.conf` optionally sources `$HOME/.cache/noctalia/mango-border.conf` for live theme border color updates via MangoWM's config watcher.
