#!/usr/bin/env bash
## Google Lens: area selection (slurp + grim) → anonymous upload → lens.google.com
##
## Optimizations:
##   - JPEG capture (much faster encoding than PNG, smaller file to send)
##   - all 3 hosts are queried IN PARALLEL: the first one to respond wins,
##     the browser opens immediately and the other uploads are cancelled
##   - no more cumulative waiting if a host is slow or down

set -u
set -m   # each background job gets its own process group (clean cancellation)

ROFI_CONFIG_DIR="${ROFI_CONFIG_DIR:-$HOME/.config/rofi}"
# shellcheck source=/dev/null
source "$ROFI_CONFIG_DIR/scripts/lib/settings.sh"

notify() {
	command -v notify-send >/dev/null 2>&1 && notify-send -u low "$(t "Google Lens")" "$1" &
	disown 2>/dev/null
}

for dep in slurp grim curl jq; do
	command -v "$dep" >/dev/null 2>&1 || { notify "$(t "Missing dependency: %s" "$dep")"; exit 1; }
done

opener="${BROWSER:-xdg-open}"   # tip: `export BROWSER=firefox` avoids the xdg-open script (slower)
command -v "${opener%% *}" >/dev/null 2>&1 || { notify "$(t "Missing dependency: %s" "$opener")"; exit 1; }

# Temporary directory in RAM if possible
dir="$(mktemp -d "${XDG_RUNTIME_DIR:-/tmp}/google-lens.XXXXXX")" || exit 1
img="$dir/capture.jpg"
cleanup() {
	local pid
	for pid in $(jobs -p); do kill -TERM -- "-$pid" 2>/dev/null; done
	rm -rf -- "$dir"
}
trap cleanup EXIT

region="$(slurp 2>/dev/null)" || exit 0
[[ -n $region ]] || exit 0

grim -t jpeg -q 90 -g "$region" "$img" || { notify "$(t "Screenshot failed")"; exit 1; }

UA='Mozilla/5.0'
CURL=(curl -sS -f -A "$UA" --connect-timeout 3 --max-time 20)
CURL_NOFAIL=(curl -sS -A "$UA" --connect-timeout 3 --max-time 20)

upload_uguu() {
	local resp url st
	if ! resp=$("${CURL[@]}" -F "files[]=@$img" 'https://uguu.se/upload' 2>/dev/null); then
		st=$?
		[[ $st == 22 ]] || return 1
		resp=$("${CURL_NOFAIL[@]}" -F "files[]=@$img" 'https://uguu.se/upload.php' 2>/dev/null) || return 1
	fi
	url=$(jq -r '.files[0].url // empty' <<<"$resp" 2>/dev/null)
	[[ $url == http* ]] && printf '%s\n' "$url"
}

upload_pomf() {
	local resp url
	resp=$("${CURL[@]}" -F "files[]=@$img" 'https://pomf.lain.la/upload.php' 2>/dev/null) || return 1
	url=$(jq -r '.files[0].url // empty' <<<"$resp" 2>/dev/null)
	[[ $url == http* ]] && printf '%s\n' "$url"
}

upload_catbox() {
	local resp
	resp=$(curl -sS -f --connect-timeout 3 --max-time 20 \
		-F "reqtype=fileupload" -F "fileToUpload=@$img" \
		'https://catbox.moe/user/api.php' 2>/dev/null) || return 1
	[[ $resp == http* ]] && printf '%s\n' "$resp"
}

notify "$(t "Uploading image to Google Lens…")"

hosts=(uguu pomf catbox)
for h in "${hosts[@]}"; do
	"upload_$h" >"$dir/$h.url" 2>/dev/null &
done

# Wait for the first host that returns a valid URL
url=""
while [[ -z $url ]]; do
	wait -n
	st=$?
	for h in "${hosts[@]}"; do
		if [[ -s $dir/$h.url ]]; then
			url="$(<"$dir/$h.url")"
			[[ $url == http* ]] && break
			url=""
		fi
	done
	(( st == 127 )) && break   # no more jobs running
done

if [[ $url == http* ]]; then
	# setsid: the browser survives after the script ends
	setsid -f $opener "https://lens.google.com/uploadbyurl?url=$url" >/dev/null 2>&1
else
	notify "$(t "Image upload failed")"
	exit 1
fi