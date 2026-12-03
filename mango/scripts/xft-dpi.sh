#!/bin/sh
# XWayland reports the root screen size in physical pixels, so X11 toolkits
# (winit/keyshow, GTK, Qt) compute an inflated DPI (~184 => scale ~1.92) when
# Xft.dpi is unset. Windows then open far larger than their logical size and
# their size hints get scaled too. Pin the X DPI to 96 until XWayland is up.
#
# When fractional scaling is used together with xwayland_ignore_scale=1, this
# should become 96 * monitor_scale (per-output values cannot be expressed
# through Xft.dpi globally).
dpi=${XFT_DPI:-96}
i=0
while [ "$i" -lt 100 ]; do
    if printf 'Xft.dpi: %s\n' "$dpi" | xrdb -merge 2>/dev/null; then
        exit 0
    fi
    i=$((i + 1))
    sleep 0.1
done
exit 1
