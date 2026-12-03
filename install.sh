#!/usr/bin/env bash
set -euo pipefail

here="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
target="$HOME/.config/mango"

mkdir -p "$HOME/.config"

if [ -e "$target" ]; then
    backup="${target}.bak.$(date +%Y%m%d-%H%M%S)"
    echo "Backing up existing config to $backup"
    mv "$target" "$backup"
fi

cp -a "$here/mango" "$target"
chmod +x "$target/scripts/"*.sh "$target/scripts/"*.py 2>/dev/null || true

echo "Installed mangoDots to $target"
echo "Make sure patched MangoWM is installed: https://github.com/CheikhNaro/mangoWM"
