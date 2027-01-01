#!/usr/bin/env bash
# mangoDots installer — fonctionne en local (./install.sh) ou via curl :
#   curl -fsSL https://raw.githubusercontent.com/CheikhNaro/mangoDots/main/install.sh | bash
#
# Variables d'environnement optionnelles :
#   SKIP_DEPS=1    ne pas installer les dépendances système (paquets)
#   SKIP_SYSTEM=1  ne pas installer les éléments système (MangoWM, SDDM, curseur système)
#   SKIP_MANGO=1   ne pas compiler/installer MangoWM patché (le reste est installé)
#   SKIP_ICONS=1   ne pas installer les thèmes d'icônes Gruvbox Plus / Adwaita Colors
set -euo pipefail

REPO_URL="https://github.com/CheikhNaro/mangoDots"
REPO_BRANCH="main"
MANGO_REPO="https://github.com/CheikhNaro/mangoWM.git"
MANGO_BRANCH="${MANGO_BRANCH:-perso-0.19.23}"
QUICKSCREENSHOT_REPO="https://github.com/CheikhNaro/quickScreenShot.git"
QUICKPAPER_REPO="https://github.com/CheikhNaro/quickPaper.git"
QUICKPAPER_BRANCH="${QUICKPAPER_BRANCH:-C}"
QUICKSOUNDWAVE_REPO="https://github.com/CheikhNaro/quickSoundWave.git"
GRUVBOX_ZIP="https://github.com/SylEleuth/gruvbox-plus-icon-pack/releases/download/v6.7.0/gruvbox-plus-icon-pack-6.7.0.zip"
ADWAITA_REPO="https://github.com/dpejoh/Adwaita-Colors.git"

DATA_HOME="${XDG_DATA_HOME:-$HOME/.local/share}"
CONFIG_HOME="${XDG_CONFIG_HOME:-$HOME/.config}"
STAMP="$(date +%Y%m%d-%H%M%S)"
ICON_BACKUP_DIR="$DATA_HOME/icons.bak.${STAMP}"

WORK_DIR="$(mktemp -d "${TMPDIR:-/tmp}/mangoDots-install.XXXXXX")"
cleanup() { rm -rf "$WORK_DIR"; }
trap cleanup EXIT

log()  { printf '[mangoDots] %s\n' "$*"; }
warn() { printf '[mangoDots] AVERTISSEMENT: %s\n' "$*" >&2; }

run_root() {
    if [ "$(id -u)" -eq 0 ]; then
        "$@"
    elif command -v sudo >/dev/null 2>&1; then
        sudo "$@"
    else
        return 1
    fi
}

# Sauvegarde un fichier/dossier en évitant d'écraser un backup existant.
backup_path() {
    local target="$1"
    if [ ! -e "$target" ] && [ ! -L "$target" ]; then
        return 0
    fi
    local base="${target}.bak.${STAMP}"
    local backup="$base"
    local n=1
    while [ -e "$backup" ] || [ -L "$backup" ]; do
        backup="${base}.${n}"
        n=$((n + 1))
    done
    mv -- "$target" "$backup"
    log "Sauvegarde de $target vers $backup"
}

# Sauvegarde un thème d'icônes/curseur existant hors du dossier analysé par le DE.
backup_icon_theme() {
    local name="$1"
    local src="$DATA_HOME/icons/$name"
    if [ ! -e "$src" ] && [ ! -L "$src" ]; then
        return 0
    fi
    mkdir -p "$ICON_BACKUP_DIR"
    local dest="$ICON_BACKUP_DIR/$name" n=1
    while [ -e "$dest" ] || [ -L "$dest" ]; do
        dest="$ICON_BACKUP_DIR/${name}.${n}"
        n=$((n + 1))
    done
    mv -- "$src" "$dest"
    log "Sauvegarde du thème $name vers $dest"
}

# ---------------------------------------------------------------------------
# 1. Source du dépôt (local ou téléchargement en mode curl | bash)
# ---------------------------------------------------------------------------
SOURCE_DIR=""
script_path="${BASH_SOURCE[0]:-}"
if [ -n "$script_path" ] && [ -f "$script_path" ]; then
    script_dir="$(cd "$(dirname "$script_path")" && pwd)"
    if [ -d "$script_dir/mango" ] && [ -d "$script_dir/local-bin" ]; then
        SOURCE_DIR="$script_dir"
    fi
fi

if [ -z "$SOURCE_DIR" ]; then
    log "Mode curl détecté : téléchargement du dépôt $REPO_URL ($REPO_BRANCH)..."
    if ! command -v curl >/dev/null 2>&1; then
        echo "[mangoDots] Erreur : curl est requis pour l'installation en mode piped." >&2
        exit 1
    fi
    if ! command -v tar >/dev/null 2>&1; then
        echo "[mangoDots] Erreur : tar est requis pour l'installation en mode piped." >&2
        exit 1
    fi
    tarball="$WORK_DIR/mangoDots.tar.gz"
    curl -fsSL --retry 3 "$REPO_URL/archive/refs/heads/$REPO_BRANCH.tar.gz" -o "$tarball" || {
        echo "[mangoDots] Erreur : impossible de télécharger $REPO_URL." >&2
        exit 1
    }
    tar -xzf "$tarball" -C "$WORK_DIR"
    SOURCE_DIR="$WORK_DIR/mangoDots-$REPO_BRANCH"
    if [ ! -d "$SOURCE_DIR/mango" ]; then
        echo "[mangoDots] Erreur : archive du dépôt invalide." >&2
        exit 1
    fi
fi

# ---------------------------------------------------------------------------
# 2. Détection de la distribution et installation des dépendances
# ---------------------------------------------------------------------------
detect_pkg_manager() {
    local id="" like=""
    if [ -r /etc/os-release ]; then
        id="$(set +u; . /etc/os-release 2>/dev/null; printf '%s' "${ID:-}")"
        like="$(set +u; . /etc/os-release 2>/dev/null; printf '%s' "${ID_LIKE:-}")"
    fi
    case " $id $like " in
        *" void "*) echo xbps ;;
        *" debian "*|*" ubuntu "*|*" linuxmint "*|*" pop "*|*" elementary "*) echo apt ;;
        *" fedora "*|*" rhel "*|*" centos "*|*" rocky "*|*" almalinux "*) echo dnf ;;
        *" arch "*|*" manjaro "*|*" endeavouros "*|*" cachyos "*|*" garuda "*|*" artix "*) echo pacman ;;
        *) echo "" ;;
    esac
}

fill_mango_packages() {
    local pm="$1"
    PKGS_CORE=()
    PKGS_OPTIONAL=()
    case "$pm" in
        xbps)
            PKGS_CORE=(
                gcc make meson ninja pkgconf git curl unzip zip ca-certificates
                glib-devel cairo-devel pango-devel json-glib-devel libjpeg-turbo-devel
                wayland-devel wayland-protocols wlroots0.20-devel scenefx-devel
                libdrm-devel libxcb-devel xcb-util-wm-devel libxkbcommon-devel
                libinput-devel pcre2-devel pixman-devel cJSON-devel libglvnd-devel
                matugen awww jq python3 python3-gobject python3-cairo python3-Pillow
                gtk+3 gtk-layer-shell polkit rofi wl-clipboard cliphist pango
                qalculate swayidle SwayOSD pipewire wireplumber libnotify grim wtype
                gnome-keyring dbus xdg-desktop-portal xdg-desktop-portal-gtk
                xhost xrdb ImageMagick sddm adwaita-icon-theme
                gtk-update-icon-cache dconf fontconfig xorg-server-xwayland
                noto-fonts-ttf
            )
            PKGS_OPTIONAL=(
                Waybar kitty yazi nautilus luciole quickshell fastfetch cava clipse
                wlr-randr wl-mirror fzf slurp qrencode zbar tesseract-ocr
                tesseract-ocr-fra tesseract-ocr-eng
            )
            ;;
        apt)
            PKGS_CORE=(
                build-essential pkg-config meson ninja-build git curl unzip zip
                ca-certificates
                libwayland-dev libwayland-bin wayland-protocols
                libwlroots-0.20-dev scenefx-dev libscenefx-dev libdrm-dev
                libxcb1-dev libxcb-icccm4-dev libxcb-randr0-dev libxkbcommon-dev
                libinput-dev libpcre2-dev libpixman-1-dev libcjson-dev
                libpango1.0-dev libcairo2-dev libglib2.0-dev libjpeg-dev
                libglvnd-dev
                jq python3 python3-gi python3-gi-cairo python3-cairo python3-pil
                gir1.2-gtk-3.0 gir1.2-polkit-1.0 gir1.2-gtklayershell-0.1
                libgtk-layer-shell0
                rofi wl-clipboard cliphist pango1.0-tools qalc swayidle pipewire
                pipewire-pulse pipewire-bin libnotify-bin grim wtype gnome-keyring
                dbus dbus-bin xdg-desktop-portal xdg-desktop-portal-gtk
                x11-xserver-utils imagemagick sddm adwaita-icon-theme
                gtk-update-icon-cache dconf-cli fontconfig fonts-noto-core polkitd
                xwayland matugen awww
            )
            PKGS_OPTIONAL=(
                network-manager bluez wireplumber brightnessctl wlsunset upower
                power-profiles-daemon powertop playerctl mpv mpv-mpris khal
                vdirsyncer waybar cava btop kitty flatpak translate-shell wlr-randr
                wl-mirror fzf slurp tesseract-ocr tesseract-ocr-fra
                tesseract-ocr-eng qrencode zbar-tools sway-notification-center
                satty quickshell yazi luciole fastfetch swayosd wayfreeze
            )
            ;;
        dnf)
            PKGS_CORE=(
                gcc make pkgconf-pkg-config meson ninja-build git curl unzip zip
                ca-certificates
                glib2-devel cairo-devel pango-devel json-glib-devel
                libjpeg-turbo-devel wayland-devel wayland-protocols-devel
                wlroots-devel scenefx-devel libdrm-devel libxcb-devel
                xcb-util-wm-devel libxkbcommon-devel libinput-devel pcre2-devel
                pixman-devel cjson-devel mesa-libGL-devel
                jq python3 python3-gobject python3-cairo python3-pillow gtk3
                gtk-layer-shell polkit polkit-libs rofi wl-clipboard cliphist pango
                pango-devel qalculate swayidle pipewire pipewire-pulseaudio
                pipewire-utils waybar libnotify grim wtype gnome-keyring dbus
                dbus-tools xdg-desktop-portal xdg-desktop-portal-gtk xhost xrdb
                imagemagick sddm adwaita-icon-theme gtk-update-icon-cache dconf
                fontconfig google-noto-sans-fonts xorg-x11-server-Xwayland
                matugen awww
            )
            PKGS_OPTIONAL=(
                NetworkManager bluez wireplumber brightnessctl wlsunset upower
                power-profiles-daemon powertop playerctl mpv mpv-mpris khal
                vdirsyncer wlr-randr wl-mirror fzf cava slurp tesseract
                tesseract-langpack-fra qrencode zbar SwayNotificationCenter btop
                kitty flatpak translate-shell quickshell satty SwayOSD fastfetch
                yazi luciole wayfreeze
            )
            ;;
        pacman)
            PKGS_CORE=(
                gcc make pkgconf meson ninja git curl unzip zip ca-certificates
                glib2 cairo pango json-glib libjpeg-turbo wayland wayland-protocols
                wlroots0.20 scenefx libdrm libxcb xcb-util-wm libxkbcommon libinput
                pcre2 pixman cjson libglvnd
                jq python python-gobject python-cairo python-pillow gtk3
                gtk-layer-shell polkit rofi wl-clipboard cliphist qalculate
                swayidle swayosd pipewire pipewire-pulse waybar libnotify grim wtype
                gnome-keyring dbus xdg-desktop-portal xdg-desktop-portal-gtk
                xorg-xhost xorg-xrdb imagemagick sddm adwaita-icon-theme
                gtk-update-icon-cache dconf fontconfig noto-fonts xorg-xwayland
                matugen awww
            )
            PKGS_OPTIONAL=(
                networkmanager bluez wireplumber brightnessctl wlsunset upower
                power-profiles-daemon powertop playerctl mpv mpv-mpris khal
                vdirsyncer wlr-randr wl-mirror fzf cava slurp tesseract
                tesseract-data-fra tesseract-data-eng qrencode zbar swaync btop
                kitty flatpak translate-shell satty quickshell
                gpu-screen-recorder fastfetch luciole nautilus yazi
            )
            ;;
    esac
}

pkg_available() {
    local pm="$1" p="$2"
    case "$pm" in
        apt) apt-cache show "$p" >/dev/null 2>&1 ;;
        dnf) dnf -q info "$p" >/dev/null 2>&1 ;;
        pacman) pacman -Si "$p" >/dev/null 2>&1 || pacman -Qi "$p" >/dev/null 2>&1 ;;
        xbps) xbps-query -R --property=pkgver "$p" >/dev/null 2>&1 || \
              xbps-query --property=pkgver "$p" >/dev/null 2>&1 ;;
        *) return 1 ;;
    esac
}

prepare_pkg_manager() {
    local pm="$1"
    case "$pm" in
        apt)
            command -v apt-get >/dev/null 2>&1 || { warn "apt-get introuvable ; dépendances ignorées."; return 1; }
            run_root apt-get update -qq || warn "apt-get update a échoué, tentative avec le cache existant."
            ;;
        dnf)
            command -v dnf >/dev/null 2>&1 || { warn "dnf introuvable ; dépendances ignorées."; return 1; }
            run_root dnf -q -y makecache || warn "dnf makecache a échoué."
            ;;
        pacman)
            command -v pacman >/dev/null 2>&1 || { warn "pacman introuvable ; dépendances ignorées."; return 1; }
            run_root pacman -Sy --noconfirm || warn "pacman -Sy a échoué, tentative avec la base existante."
            ;;
        xbps)
            command -v xbps-install >/dev/null 2>&1 || { warn "xbps-install introuvable ; dépendances ignorées."; return 1; }
            run_root xbps-install -Sy || warn "xbps-install -Sy a échoué, tentative avec les index existants."
            ;;
        *) return 1 ;;
    esac
}

MISSING_PKGS=()

install_pkg_group() {
    local pm="$1" label="$2" list_name="$3"
    local -n list="$list_name"
    local avail=() missing=() p failed=()
    [ "${#list[@]}" -gt 0 ] || return 0

    for p in "${list[@]}"; do
        if pkg_available "$pm" "$p"; then
            avail+=("$p")
        else
            missing+=("$p")
            MISSING_PKGS+=("$p")
        fi
    done
    [ "${#avail[@]}" -gt 0 ] || return 0

    log "Installation des paquets ($label, $pm) : ${avail[*]}"
    if ! run_root "${INSTALL_CMD[@]}" "${avail[@]}"; then
        warn "Installation groupée ($label) échouée ; nouvelle tentative paquet par paquet..."
        for p in "${avail[@]}"; do
            run_root "${INSTALL_CMD[@]}" "$p" >/dev/null 2>&1 || failed+=("$p")
        done
        if [ "${#failed[@]}" -gt 0 ]; then
            warn "Paquets non installés ($label) : ${failed[*]}"
        fi
    fi
}

install_mango_deps() {
    local pm="$1"
    fill_mango_packages "$pm"
    if [ "${#PKGS_CORE[@]}" -eq 0 ] && [ "${#PKGS_OPTIONAL[@]}" -eq 0 ]; then
        return 0
    fi
    if ! run_root true; then
        warn "sudo est requis pour installer les paquets ; dépendances ignorées."
        return 0
    fi
    if ! prepare_pkg_manager "$pm"; then
        return 0
    fi

    INSTALL_CMD=()
    case "$pm" in
        apt) INSTALL_CMD=(env DEBIAN_FRONTEND=noninteractive apt-get install -y) ;;
        dnf) INSTALL_CMD=(dnf -y install) ;;
        pacman) INSTALL_CMD=(pacman -S --needed --noconfirm) ;;
        xbps) INSTALL_CMD=(xbps-install -y) ;;
    esac

    MISSING_PKGS=()
    install_pkg_group "$pm" "session et compilation" PKGS_CORE
    install_pkg_group "$pm" "apps optionnelles" PKGS_OPTIONAL

    if [ "${#MISSING_PKGS[@]}" -gt 0 ]; then
        log "Paquets non disponibles dans les dépôts de cette distribution (ignorés) : ${MISSING_PKGS[*]}"
        log "Ces outils sont optionnels ou à installer manuellement depuis les sources (voir README.md)."
    fi
}

if [ "${SKIP_DEPS:-0}" = "1" ]; then
    log "Installation des dépendances ignorée (SKIP_DEPS=1)."
else
    PKG_MANAGER="$(detect_pkg_manager)"
    if [ -z "$PKG_MANAGER" ]; then
        warn "Distribution non reconnue via /etc/os-release : dépendances non installées (voir README.md)."
    else
        log "Distribution détectée : gestionnaire de paquets $PKG_MANAGER"
        install_mango_deps "$PKG_MANAGER"
    fi
fi

# ---------------------------------------------------------------------------
# 3. MangoWM patché (branche perso-0.19.23)
# ---------------------------------------------------------------------------
MANGO_STATUS="non installé"

build_mango() {
    if [ "${SKIP_SYSTEM:-0}" = "1" ]; then
        log "SKIP_SYSTEM=1 : MangoWM patché non compilé/installé."
        return 0
    fi
    if [ "${SKIP_MANGO:-0}" = "1" ]; then
        log "SKIP_MANGO=1 : MangoWM patché non compilé/installé."
        return 0
    fi
    local missing_cmd=() c
    for c in git meson ninja pkg-config cc; do
        command -v "$c" >/dev/null 2>&1 || missing_cmd+=("$c")
    done
    if [ "${#missing_cmd[@]}" -gt 0 ]; then
        warn "outils de compilation manquants (${missing_cmd[*]}) : MangoWM patché ignoré."
        return 0
    fi
    if ! run_root true; then
        warn "sudo est requis pour installer MangoWM (/usr/bin/mango, /usr/bin/mmsg) ; ignoré."
        return 0
    fi

    local dir="$WORK_DIR/mangoWM"
    log "Clonage de MangoWM patché (branche $MANGO_BRANCH)..."
    if ! git clone --depth 1 --branch "$MANGO_BRANCH" "$MANGO_REPO" "$dir" \
            >"$WORK_DIR/mango-clone.log" 2>&1; then
        warn "impossible de cloner $MANGO_REPO ($MANGO_BRANCH) :"
        tail -n 15 "$WORK_DIR/mango-clone.log" >&2 || true
        return 0
    fi
    if ! meson setup "$dir/build" "$dir" --prefix=/usr --sysconfdir=/etc \
            --buildtype=release >"$WORK_DIR/mango-meson.log" 2>&1; then
        warn "échec de la configuration de MangoWM (wlroots 0.20, scenefx 0.5 et libinput >= 1.27.1 requis ?) :"
        tail -n 30 "$WORK_DIR/mango-meson.log" >&2 || true
        return 0
    fi
    if ! ninja -C "$dir/build" >"$WORK_DIR/mango-ninja.log" 2>&1; then
        warn "échec de la compilation de MangoWM :"
        tail -n 30 "$WORK_DIR/mango-ninja.log" >&2 || true
        return 0
    fi

    # Sauvegarde les configs système par défaut avant qu'elles ne soient écrasées.
    local conf
    for conf in /etc/mango/config.conf /etc/mango/config.toml; do
        if [ -e "$conf" ]; then
            run_root cp -a "$conf" "${conf}.bak.${STAMP}" || \
                warn "impossible de sauvegarder $conf."
        fi
    done

    if ! run_root ninja -C "$dir/build" install >"$WORK_DIR/mango-install.log" 2>&1; then
        warn "échec de l'installation de MangoWM :"
        tail -n 30 "$WORK_DIR/mango-install.log" >&2 || true
        return 0
    fi
    local version=""
    if command -v mango >/dev/null 2>&1; then
        version="$(mango -v 2>/dev/null | head -n 1 || true)"
    fi
    MANGO_STATUS="installé${version:+ ($version)}"
    log "MangoWM patché installé : $MANGO_STATUS"
}

build_mango

# ---------------------------------------------------------------------------
# 4. Configuration utilisateur (avec sauvegarde des configs existantes)
# ---------------------------------------------------------------------------
mango_target="$CONFIG_HOME/mango"
noctalia_target="$CONFIG_HOME/noctalia"
matugen_target="$CONFIG_HOME/matugen"

mkdir -p "$CONFIG_HOME"

backup_path "$mango_target"
cp -a "$SOURCE_DIR/mango" "$mango_target"
find "$mango_target/scripts" -type f \( -name '*.sh' -o -name '*.py' \) -exec chmod +x {} + 2>/dev/null || true

# matugen : config (avec expansion de $HOME), templates et scripts
backup_path "$matugen_target"
mkdir -p "$matugen_target"
cp -a "$SOURCE_DIR/matugen/templates" "$SOURCE_DIR/matugen/scripts" "$matugen_target/"
sed "s|\$HOME|$HOME|g" "$SOURCE_DIR/matugen/config.toml" > "$matugen_target/config.toml"
find "$matugen_target/scripts" -type f -name '*.sh' -exec chmod +x {} + 2>/dev/null || true

# Configs applicatives utilisées par les keybindings de mango/modules/binds.toml
for app in rofi kitty foot yazi luciole snappy-switcher swaync quickpaper quickSoundWave telegram-desktop spicetify swayosd cava btop fastfetch prism-lock Vencord; do
    src="$SOURCE_DIR/$app"
    [ -d "$src" ] || continue
    target="$CONFIG_HOME/$app"
    backup_path "$target"
    mkdir -p "$target"
    cp -a "$src/." "$target/"
    for f in "$target/config-xpui.ini" "$target/config.toml"; do
        [ -f "$f" ] && sed -i "s|\$HOME|$HOME|g" "$f"
    done
    find "$target" -maxdepth 2 -type f \( -name '*.sh' -o -name '*.py' \) -exec chmod +x {} + 2>/dev/null || true
done

# Apps thème seul : copie themes/ dans la config existante sans écraser le reste
for app in zapfast zed; do
    src="$SOURCE_DIR/$app/themes"
    [ -d "$src" ] || continue
    target="$CONFIG_HOME/$app/themes"
    backup_path "$target"
    mkdir -p "$target"
    cp -a "$src/." "$target/"
done

# Helpers/binaires locaux (~/.local/bin)
if [ -d "$SOURCE_DIR/local-bin" ]; then
    mkdir -p "$HOME/.local/bin"
    while IFS= read -r -d '' f; do
        name="$(basename "$f")"
        backup_path "$HOME/.local/bin/$name"
        cp -a "$f" "$HOME/.local/bin/$name"
        chmod +x "$HOME/.local/bin/$name"
    done < <(find "$SOURCE_DIR/local-bin" -mindepth 1 -maxdepth 1 -type f -print0)
    log "Helpers locaux installés dans $HOME/.local/bin"
fi

# Avatars (~/.faces)
if [ -d "$SOURCE_DIR/faces" ]; then
    backup_path "$HOME/.faces"
    cp -a "$SOURCE_DIR/faces" "$HOME/.faces"
    log "Avatars installés dans $HOME/.faces"
fi

# Polices rofi (JetBrainsMono Nerd Font, Noto Color Emoji, Ubuntu, Anton, ...)
FONT_DEST="$DATA_HOME/fonts/rofiDots"
if [ -d "$SOURCE_DIR/rofi/fonts" ]; then
    backup_path "$FONT_DEST"
    mkdir -p "$FONT_DEST"
    cp -a "$SOURCE_DIR/rofi/fonts/." "$FONT_DEST/"
    if command -v fc-cache >/dev/null 2>&1; then
        fc-cache -f "$FONT_DEST" >/dev/null 2>&1 || true
    fi
    log "Polices installées dans $FONT_DEST"
fi

# Thèmes de curseurs (volantes est utilisé par MangoWM et SDDM)
if [ -d "$SOURCE_DIR/cursors" ]; then
    icons_dest="$DATA_HOME/icons"
    for theme in "$SOURCE_DIR/cursors"/*; do
        [ -d "$theme" ] || continue
        name="$(basename "$theme")"
        backup_icon_theme "$name"
        mkdir -p "$icons_dest/$name"
        cp -a "$theme/." "$icons_dest/$name/"
    done
    log "Thèmes de curseurs (volantes, skyrim) installés dans $icons_dest"
fi

# Noctalia (shell.toml, theme.toml, templates)
backup_path "$noctalia_target"
mkdir -p "$noctalia_target"
cp -a "$SOURCE_DIR/noctalia/templates" "$noctalia_target/"
cp "$SOURCE_DIR/noctalia/shell.toml" "$noctalia_target/shell.toml"
sed "s|\$HOME|$HOME|g" "$SOURCE_DIR/noctalia/theme.toml" > "$noctalia_target/theme.toml"

# ---------------------------------------------------------------------------
# 5. quickScreenShot, quickPaper (branche C), quickSoundWave
# ---------------------------------------------------------------------------
QUICKSCREENSHOT_STATUS="non installé"
QUICKPAPER_STATUS="non installé"
QUICKSOUNDWAVE_STATUS="non installé"

build_quick_screenshot() {
    if ! command -v git >/dev/null 2>&1 || ! command -v make >/dev/null 2>&1; then
        warn "git/make requis pour compiler quickScreenShot ; ignoré."
        return 0
    fi
    local dir="$WORK_DIR/quickScreenShot"
    log "Compilation de quickScreenShot..."
    if ! git clone --depth 1 "$QUICKSCREENSHOT_REPO" "$dir" \
            >"$WORK_DIR/quickScreenShot-clone.log" 2>&1; then
        warn "impossible de cloner quickScreenShot :"
        tail -n 15 "$WORK_DIR/quickScreenShot-clone.log" >&2 || true
        return 0
    fi
    if ! make -C "$dir" >"$WORK_DIR/quickScreenShot-build.log" 2>&1; then
        warn "échec de la compilation de quickScreenShot :"
        tail -n 20 "$WORK_DIR/quickScreenShot-build.log" >&2 || true
        return 0
    fi
    local target="$CONFIG_HOME/quickscreenshot"
    backup_path "$target"
    mkdir -p "$target"
    install -Dm755 "$dir/qss" "$target/qss"
    install -Dm644 "$dir/config.json" "$target/config.json"
    QUICKSCREENSHOT_STATUS="installé ($target/qss)"
    log "quickScreenShot installé dans $target"
}

build_quick_paper() {
    if ! command -v git >/dev/null 2>&1 || ! command -v make >/dev/null 2>&1; then
        warn "git/make requis pour compiler quickPaper ; ignoré."
        return 0
    fi
    local dir="$WORK_DIR/quickPaper"
    log "Compilation de quickPaper (branche $QUICKPAPER_BRANCH)..."
    if ! git clone --depth 1 --branch "$QUICKPAPER_BRANCH" "$QUICKPAPER_REPO" "$dir" \
            >"$WORK_DIR/quickPaper-clone.log" 2>&1; then
        warn "impossible de cloner quickPaper ($QUICKPAPER_BRANCH) :"
        tail -n 15 "$WORK_DIR/quickPaper-clone.log" >&2 || true
        return 0
    fi
    if ! make -C "$dir" >"$WORK_DIR/quickPaper-build.log" 2>&1; then
        warn "échec de la compilation de quickPaper :"
        tail -n 20 "$WORK_DIR/quickPaper-build.log" >&2 || true
        return 0
    fi
    if ! make -C "$dir" install PREFIX="$HOME/.local" CONFDIR="$CONFIG_HOME/quickpaper" \
            >"$WORK_DIR/quickPaper-install.log" 2>&1; then
        warn "échec de l'installation de quickPaper :"
        tail -n 20 "$WORK_DIR/quickPaper-install.log" >&2 || true
        return 0
    fi
    QUICKPAPER_STATUS="installé ($HOME/.local/bin/quickpaper)"
    log "quickPaper installé dans $HOME/.local/bin/quickpaper"
}

build_quick_soundwave() {
    if ! command -v git >/dev/null 2>&1 || ! command -v make >/dev/null 2>&1; then
        warn "git/make requis pour compiler quickSoundWave ; ignoré."
        return 0
    fi
    local dir="$WORK_DIR/quickSoundWave"
    log "Compilation de quickSoundWave..."
    if ! git clone --depth 1 "$QUICKSOUNDWAVE_REPO" "$dir" \
            >"$WORK_DIR/quickSoundWave-clone.log" 2>&1; then
        warn "impossible de cloner quickSoundWave :"
        tail -n 15 "$WORK_DIR/quickSoundWave-clone.log" >&2 || true
        return 0
    fi
    make -C "$dir" clean >/dev/null 2>&1 || true
    if ! make -C "$dir" >"$WORK_DIR/quickSoundWave-build.log" 2>&1; then
        warn "échec de la compilation de quickSoundWave :"
        tail -n 20 "$WORK_DIR/quickSoundWave-build.log" >&2 || true
        return 0
    fi
    mkdir -p "$HOME/.local/bin" "$CONFIG_HOME/quickSoundWave"
    backup_path "$HOME/.local/bin/quickSoundWave"
    install -Dm755 "$dir/quickSoundWave" "$HOME/.local/bin/quickSoundWave"
    # L'autostart de mangoDots lance ~/.config/quickSoundWave/quickSoundWave
    install -Dm755 "$dir/quickSoundWave" "$CONFIG_HOME/quickSoundWave/quickSoundWave"
    if [ ! -f "$CONFIG_HOME/quickSoundWave/config.json" ]; then
        install -Dm644 "$dir/config.json" "$CONFIG_HOME/quickSoundWave/config.json"
    fi
    QUICKSOUNDWAVE_STATUS="installé ($HOME/.local/bin/quickSoundWave)"
    log "quickSoundWave installé dans $HOME/.local/bin/quickSoundWave et $CONFIG_HOME/quickSoundWave/quickSoundWave"
}

build_quick_screenshot
build_quick_paper
build_quick_soundwave

# ---------------------------------------------------------------------------
# 6. Thèmes d'icônes Gruvbox Plus et Adwaita Colors
# ---------------------------------------------------------------------------
GRUVBOX_STATUS="non installé"
ADWAITA_STATUS="non installé"

install_gruvbox_icons() {
    if [ "${SKIP_ICONS:-0}" = "1" ]; then
        log "SKIP_ICONS=1 : icônes Gruvbox Plus ignorées."
        return 0
    fi
    if ! command -v curl >/dev/null 2>&1 || ! command -v unzip >/dev/null 2>&1; then
        warn "curl et unzip sont requis pour installer Gruvbox Plus ; ignoré."
        return 0
    fi
    local icons_dest="$DATA_HOME/icons"
    local zip="$WORK_DIR/gruvbox-plus.zip"
    local extract="$WORK_DIR/gruvbox-plus"
    log "Téléchargement et installation des icônes Gruvbox Plus (archive ~48 Mo)..."
    if ! curl -fsSL --retry 3 "$GRUVBOX_ZIP" -o "$zip"; then
        warn "impossible de télécharger Gruvbox Plus ; ignoré."
        return 0
    fi
    rm -rf "$extract"
    mkdir -p "$extract" "$icons_dest"
    if ! unzip -q "$zip" -d "$extract"; then
        warn "impossible de décompresser Gruvbox Plus ; ignoré."
        return 0
    fi
    local installed=0 variant src dir
    for variant in Gruvbox-Plus-Dark Gruvbox-Plus-Light; do
        src="$(find "$extract" -type d -name "$variant" -print -quit)"
        if [ -z "$src" ]; then
            warn "dossier $variant introuvable dans l'archive Gruvbox Plus."
            continue
        fi
        backup_icon_theme "$variant"
        dir="$icons_dest/$variant"
        rm -rf "$dir"
        cp -a "$src" "$dir"
        if command -v gtk-update-icon-cache >/dev/null 2>&1; then
            gtk-update-icon-cache -f -t "$dir" >/dev/null 2>&1 || true
        fi
        installed=1
    done
    if [ "$installed" = "1" ]; then
        GRUVBOX_STATUS="installé (Gruvbox-Plus-Dark, Gruvbox-Plus-Light)"
        log "Icônes Gruvbox Plus installées dans $icons_dest"
    else
        warn "aucune icône Gruvbox Plus installée."
    fi
}

install_adwaita_icons() {
    if [ "${SKIP_ICONS:-0}" = "1" ]; then
        log "SKIP_ICONS=1 : icônes Adwaita Colors ignorées."
        return 0
    fi
    if ! command -v git >/dev/null 2>&1; then
        warn "git est requis pour installer Adwaita Colors ; ignoré."
        return 0
    fi
    if [ ! -d /usr/share/icons/Adwaita/scalable ] && \
       [ ! -d /usr/local/share/icons/Adwaita/scalable ] && \
       [ ! -d "$DATA_HOME/icons/Adwaita/scalable" ]; then
        warn "thème Adwaita introuvable (paquet adwaita-icon-theme) : Adwaita Colors ignoré."
        return 0
    fi
    local dir="$WORK_DIR/Adwaita-Colors"
    log "Installation des variantes Adwaita Colors..."
    if ! git clone --depth 1 "$ADWAITA_REPO" "$dir" \
            >"$WORK_DIR/adwaita-clone.log" 2>&1; then
        warn "impossible de cloner Adwaita Colors :"
        tail -n 15 "$WORK_DIR/adwaita-clone.log" >&2 || true
        return 0
    fi

    # Sauvegarde les variantes Adwaita-* existantes avant de les remplacer.
    local existing=() d
    while IFS= read -r -d '' d; do
        existing+=("$d")
    done < <(find "$DATA_HOME/icons" -maxdepth 1 -mindepth 1 -type d -name 'Adwaita-*' -print0 2>/dev/null || true)
    if [ "${#existing[@]}" -gt 0 ]; then
        for d in "${existing[@]}"; do
            backup_icon_theme "$(basename "$d")"
        done
    fi

    if (cd "$dir" && bash setup -i -u -f -p="$DATA_HOME/icons") >"$WORK_DIR/adwaita-setup.log" 2>&1; then
        local count=0
        count="$(find "$DATA_HOME/icons" -maxdepth 1 -mindepth 1 -type d -name 'Adwaita-*' 2>/dev/null | wc -l | tr -d ' ')"
        ADWAITA_STATUS="installé ($count variantes + dossiers personnalisés)"
        log "Icônes Adwaita Colors installées dans $DATA_HOME/icons ($count variantes)"
    else
        warn "échec de l'installation d'Adwaita Colors :"
        tail -n 20 "$WORK_DIR/adwaita-setup.log" >&2 || true
    fi
}

install_gruvbox_icons
install_adwaita_icons

# ---------------------------------------------------------------------------
# 7. SDDM Pixie + curseur système (root)
# ---------------------------------------------------------------------------
install_sddm_system() {
    if [ -d "$SOURCE_DIR/cursors/volantes" ]; then
        run_root mkdir -p /usr/share/icons || return 1
        run_root rm -rf /usr/share/icons/volantes || return 1
        run_root cp -a "$SOURCE_DIR/cursors/volantes" /usr/share/icons/volantes || return 1
    fi
    run_root mkdir -p /usr/share/sddm/themes || return 1
    run_root rm -rf /usr/share/sddm/themes/pixie || return 1
    run_root cp -a "$SOURCE_DIR/sddm/themes/pixie" /usr/share/sddm/themes/pixie || return 1
    run_root mkdir -p /etc/sddm.conf.d /etc/sddm || return 1
    local conf
    for conf in /etc/sddm.conf /etc/sddm.conf.d/theme.conf /etc/sddm.conf.d/cursor.conf /etc/sddm/Xsetup; do
        if [ -e "$conf" ]; then
            run_root cp -a "$conf" "${conf}.bak.${STAMP}" || return 1
        fi
    done
    run_root cp -a "$SOURCE_DIR/sddm/conf.d/theme.conf" /etc/sddm.conf.d/theme.conf || return 1
    run_root cp -a "$SOURCE_DIR/sddm/conf.d/cursor.conf" /etc/sddm.conf.d/cursor.conf || return 1
    run_root cp -a "$SOURCE_DIR/sddm/sddm.conf" /etc/sddm.conf || return 1
    run_root cp -a "$SOURCE_DIR/sddm/Xsetup" /etc/sddm/Xsetup || return 1
    run_root chmod +x /etc/sddm/Xsetup || return 1
    run_root mkdir -p /var/lib/sddm/.config || return 1
    if [ -e /var/lib/sddm/.config/kwinoutputconfig.json ]; then
        run_root cp -a /var/lib/sddm/.config/kwinoutputconfig.json \
            "/var/lib/sddm/.config/kwinoutputconfig.json.bak.${STAMP}" || return 1
    fi
    run_root cp -a "$SOURCE_DIR/sddm/kwinoutputconfig.json" \
        /var/lib/sddm/.config/kwinoutputconfig.json || return 1
    if getent passwd sddm >/dev/null 2>&1; then
        run_root chown sddm:sddm /var/lib/sddm/.config/kwinoutputconfig.json || return 1
    fi
    # Permet au post-hook matugen de mettre à jour ces fichiers sans sudo
    run_root chown "$(id -un):$(id -gn)" \
        /usr/share/sddm/themes/pixie/theme.conf \
        /usr/share/sddm/themes/pixie/assets/current-wallpaper.jpg || return 1
    return 0
}

if [ "${SKIP_SYSTEM:-0}" = "1" ]; then
    log "SKIP_SYSTEM=1 : thème SDDM et curseur système ignorés."
elif [ -d "$SOURCE_DIR/sddm" ]; then
    log "Installation du thème SDDM et du curseur système (sudo requis)..."
    if run_root true; then
        if install_sddm_system; then
            log "Thème SDDM pixie, configs /etc/sddm et curseur /usr/share/icons/volantes installés"
        else
            warn "installation système SDDM incomplète ; vérifiez les permissions sudo."
        fi
    else
        warn "sudo indisponible ; installez sddm/ et cursors/volantes manuellement."
    fi
fi

# ---------------------------------------------------------------------------
# 8. Récapitulatif
# ---------------------------------------------------------------------------
echo
echo "mangoDots installé dans $mango_target"
echo "Configs applicatives, matugen et noctalia installées dans $CONFIG_HOME"
echo "MangoWM patché       : $MANGO_STATUS"
echo "quickScreenShot      : $QUICKSCREENSHOT_STATUS"
echo "quickPaper           : $QUICKPAPER_STATUS"
echo "quickSoundWave       : $QUICKSOUNDWAVE_STATUS"
echo "Icônes Gruvbox Plus  : $GRUVBOX_STATUS"
echo "Icônes Adwaita Colors: $ADWAITA_STATUS"
echo
echo "Sauvegardes des configs existantes : *.bak.${STAMP} dans $CONFIG_HOME et $HOME"
if [ -d "$ICON_BACKUP_DIR" ]; then
    echo "Sauvegardes des thèmes remplacés    : $ICON_BACKUP_DIR"
fi
echo
echo "Commandes principales pour lancer rofiDots (configuré dans $CONFIG_HOME/rofi) :"
echo "  Launcher rofi        : bash $CONFIG_HOME/rofi/scripts/launcher.sh"
echo "  Control center rofi  : bash $CONFIG_HOME/rofi/scripts/control-center.sh"
echo
echo "Autres scripts rofi :"
echo "  Power menu           : bash $CONFIG_HOME/rofi/scripts/powermenu.sh"
echo "  Emoji picker         : bash $CONFIG_HOME/rofi/scripts/emoji.sh"
echo "  Calculatrice         : bash $CONFIG_HOME/rofi/scripts/calculator.sh"
echo "  Presse-papiers       : bash $CONFIG_HOME/rofi/scripts/clipboard.sh"
echo "  Capture d'écran      : bash $CONFIG_HOME/rofi/scripts/screenshot.sh"
echo
echo "Pour le plugin rofi-blocks (calculatrice) et les dépendances complètes de rofiDots :"
echo "  curl -fsSL https://raw.githubusercontent.com/CheikhNaro/rofiDots/main/install.sh | bash"
echo
echo "Fournis/installés par mangoDots (pas besoin de les installer) :"
echo "  - prism-lock, iris, quickpaper, quickSoundWave dans ~/.local/bin"
echo "  - quickScreenShot dans $CONFIG_HOME/quickscreenshot"
echo "  - polices rofi dans $FONT_DEST"
echo "  - curseurs volantes/skyrim et icônes Gruvbox Plus / Adwaita Colors dans $DATA_HOME/icons"
echo "  - thème SDDM pixie dans /usr/share/sddm/themes/pixie (sauf SKIP_SYSTEM=1)"
echo
echo "Outils externes optionnels à installer manuellement si absents :"
echo "  - snappy-switcher (Alt+Tab) : https://github.com/OpalAayan/snappy-switcher"
echo "  - clipse / clipse-gui (presse-papiers) : https://github.com/savedra1/clipse"
echo "  - wayfreeze (gel de l'écran pendant les captures) : https://github.com/Jappie3/wayfreeze"
echo "  - quickshell (overlays rofiDots, si absent des dépôts) : https://github.com/quickshell-mirror/quickshell"
echo "  - Linksy (Flatpak mg.diary.linksy.Linksy) : bouton Phone Connect de rofiDots"
echo "  - awww, matugen, SwayOSD, waybar, satty, yazi, luciole : à installer depuis les sources si absents des dépôts"
echo "  - Voir README.md pour les liens et les détails."
if [[ ":$PATH:" != *":$HOME/.local/bin:"* ]]; then
    echo
    echo "Note : ajoutez ~/.local/bin à votre PATH pour utiliser quickpaper, quickSoundWave, iris et prism-lock."
fi
