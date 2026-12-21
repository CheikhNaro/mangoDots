#!/usr/bin/env python3
"""Zone cliquable transparente posée sur l'icône œil du prompt polkit rofi.

Rofi ne gère pas les clics sur les widgets de l'inputbar (cursor: pointer
n'est que visuel). Cette petite surface layer-shell overlay recouvre
uniquement la pastille icône ; un clic la ferme avec le code 0, ce que
l'agent (polkit-agent-rofi.py) interprète comme « basculer l'affichage ».
"""
import argparse
import sys

import gi

gi.require_version("Gdk", "3.0")
gi.require_version("Gtk", "3.0")
gi.require_version("GtkLayerShell", "0.1")
from gi.repository import Gdk, Gtk, GtkLayerShell  # noqa: E402


def main() -> int:
    ap = argparse.ArgumentParser()
    ap.add_argument("--output", default="")
    ap.add_argument("--x", type=int, required=True)
    ap.add_argument("--y", type=int, required=True)
    ap.add_argument("--w", type=int, required=True)
    ap.add_argument("--h", type=int, required=True)
    args = ap.parse_args()

    win = Gtk.Window(type=Gtk.WindowType.TOPLEVEL)
    win.set_decorated(False)
    win.set_app_paintable(True)
    screen = win.get_screen()
    visual = screen.get_rgba_visual()
    if visual is not None:
        win.set_visual(visual)

    css = Gtk.CssProvider()
    css.load_from_data(b"window { background-color: rgba(0,0,0,0); }")
    Gtk.StyleContext.add_provider_for_screen(
        screen, css, Gtk.STYLE_PROVIDER_PRIORITY_APPLICATION
    )

    GtkLayerShell.init_for_window(win)
    GtkLayerShell.set_layer(win, GtkLayerShell.Layer.OVERLAY)
    GtkLayerShell.set_namespace(win, "polkit-eye-overlay")
    # ne jamais voler le focus clavier à rofi
    GtkLayerShell.set_keyboard_mode(win, GtkLayerShell.KeyboardMode.NONE)
    GtkLayerShell.set_exclusive_zone(win, -1)
    GtkLayerShell.set_anchor(win, GtkLayerShell.Edge.TOP, True)
    GtkLayerShell.set_anchor(win, GtkLayerShell.Edge.LEFT, True)

    display = Gdk.Display.get_default()
    if display is not None and args.output:
        for i in range(display.get_n_monitors()):
            mon = display.get_monitor(i)
            if mon.get_model() == args.output:
                GtkLayerShell.set_monitor(win, mon)
                break

    GtkLayerShell.set_margin(win, GtkLayerShell.Edge.TOP, args.y)
    GtkLayerShell.set_margin(win, GtkLayerShell.Edge.LEFT, args.x)
    win.set_default_size(args.w, args.h)
    win.set_size_request(args.w, args.h)

    box = Gtk.EventBox()
    box.set_size_request(args.w, args.h)
    box.set_visible_window(False)
    win.add(box)

    def on_click(_widget, _event):
        Gtk.main_quit()
        return True

    box.add_events(Gdk.EventMask.BUTTON_PRESS_MASK)
    box.connect("button-press-event", on_click)
    win.show_all()

    Gtk.main()
    return 0


if __name__ == "__main__":
    sys.exit(main())
