#!/usr/bin/env bash
set -euo pipefail

config_file="${XDG_CONFIG_HOME:-$HOME/.config}/fastfetch/config.jsonc"
colors_file="${XDG_CONFIG_HOME:-$HOME/.config}/fastfetch/matugen-colors.jsonc"

[ -f "$config_file" ] && [ -f "$colors_file" ] || exit 0

tmp_file="$(mktemp "${config_file}.tmp.XXXXXX")"
jq -s '.[0] * .[1]' "$config_file" "$colors_file" > "$tmp_file"
if ! cmp -s "$config_file" "$tmp_file"; then
    cat "$tmp_file" > "$config_file"
fi
rm -f "$tmp_file"
