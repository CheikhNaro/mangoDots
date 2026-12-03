#!/usr/bin/env bash
set -euo pipefail

here="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
mango_target="$HOME/.config/mango"
noctalia_target="$HOME/.config/noctalia"

mkdir -p "$HOME/.config" "$noctalia_target"

if [ -e "$mango_target" ]; then
    backup="${mango_target}.bak.$(date +%Y%m%d-%H%M%S)"
    echo "Backing up existing mango config to $backup"
    mv "$mango_target" "$backup"
fi

cp -a "$here/mango" "$mango_target"
chmod +x "$mango_target/scripts/"*.sh "$mango_target/scripts/"*.py 2>/dev/null || true

# Install Noctalia templates, shell.toml, and theme.toml
cp -a "$here/noctalia/templates" "$noctalia_target/"
cp "$here/noctalia/shell.toml" "$noctalia_target/shell.toml"
sed "s|\$HOME|$HOME|g" "$here/noctalia/theme.toml" > "$noctalia_target/theme.toml"

echo "Installed mangoDots to $mango_target and Noctalia config to $noctalia_target"
echo "Make sure patched MangoWM (https://github.com/CheikhNaro/mangoWM) and Noctalia (https://github.com/noctalia-dev/noctalia-shell) are installed."
