#!/usr/bin/env python3
"""GTK monitor arranger for MangoWM."""

import json
import os
import re
import subprocess

import gi

gi.require_version("Gtk", "3.0")
gi.require_version("Gdk", "3.0")
from gi.repository import Gtk, Gdk, GLib
import cairo

CONFIG_FILE = os.path.expanduser("~/.config/mango/modules/monitors.conf")
TRANSFORMS = [
    "normal", "90", "180", "270",
    "flipped", "flipped-90", "flipped-180", "flipped-270",
]
TRANSFORM_IDS = {name: index for index, name in enumerate(TRANSFORMS)}
SCALE_PRESETS = [0.5, 0.75, 1.0, 1.25, 1.5, 1.75, 2.0, 2.5, 3.0]
COLORS = [
    (0.23, 0.51, 0.96),
    (0.06, 0.73, 0.51),
    (0.96, 0.62, 0.04),
    (0.55, 0.36, 0.96),
    (0.93, 0.28, 0.60),
]


def mode_label(mode):
    hz = f"{mode['refresh']:.3f}".rstrip("0").rstrip(".")
    tags = []
    if mode.get("preferred"):
        tags.append("preferred")
    if mode.get("current"):
        tags.append("current")
    suffix = f" ({', '.join(tags)})" if tags else ""
    return f"{mode['width']}×{mode['height']} @ {hz} Hz{suffix}"


def read_rules():
    if not os.path.exists(CONFIG_FILE):
        return [], []
    with open(CONFIG_FILE, encoding="utf-8") as file:
        lines = file.readlines()
    rules = []
    for line in lines:
        text = line.strip()
        if not text.startswith("monitor_rule="):
            continue
        params = {}
        for item in text.removeprefix("monitor_rule=").split(","):
            key, separator, value = item.partition(":")
            if separator:
                params[key] = value
        rules.append((line, params))
    return lines, rules


def rule_matches(params, monitor):
    name = params.get("name")
    if name:
        try:
            return re.fullmatch(name, monitor["name"]) is not None
        except re.error:
            return False
    return (
        params.get("make") == monitor.get("make")
        and params.get("model") == monitor.get("model")
    )


def rule_int(params, key):
    try:
        return int(params[key])
    except (KeyError, ValueError):
        return None


class MangoMonitorGUI(Gtk.ApplicationWindow):
    def __init__(self, application):
        GLib.set_prgname("mangomon-gui")
        super().__init__(application=application, title="Mango — Positionnement des écrans")
        self.set_default_size(860, 530)
        self.monitors = []
        self.dragged = None
        self.offset_x = None
        self.offset_y = None
        self.zoom = 0.1
        self.grab_dx = 0
        self.grab_dy = 0
        self._build_ui()
        self.load_monitors()

    def _build_ui(self):
        box = Gtk.Box(orientation=Gtk.Orientation.VERTICAL, spacing=0)
        self.add(box)
        header = Gtk.HeaderBar()
        header.set_show_close_button(True)
        header.props.title = "Mango — Positionnement des écrans"
        self.set_titlebar(header)

        reload_button = Gtk.Button.new_from_icon_name(
            "view-refresh-symbolic", Gtk.IconSize.BUTTON
        )
        reload_button.set_tooltip_text("Recharger depuis Mango")
        reload_button.connect("clicked", lambda _: self.load_monitors())
        header.pack_end(reload_button)
        apply_button = Gtk.Button(label="Appliquer")
        apply_button.get_style_context().add_class("suggested-action")
        apply_button.connect("clicked", self.apply)
        header.pack_end(apply_button)

        self.area = Gtk.DrawingArea()
        self.area.set_hexpand(True)
        self.area.set_vexpand(True)
        self.area.add_events(
            Gdk.EventMask.BUTTON_PRESS_MASK
            | Gdk.EventMask.BUTTON_RELEASE_MASK
            | Gdk.EventMask.POINTER_MOTION_MASK
        )
        self.area.connect("draw", self.draw)
        self.area.connect("button-press-event", self.button_press)
        self.area.connect("motion-notify-event", self.motion)
        self.area.connect("button-release-event", self.button_release)
        box.pack_start(self.area, True, True, 0)
        box.pack_start(Gtk.Separator(orientation=Gtk.Orientation.HORIZONTAL), False, False, 0)

        self.controls = Gtk.Stack()
        self.controls.set_transition_type(Gtk.StackTransitionType.CROSSFADE)
        box.pack_start(self.controls, False, False, 0)
        placeholder = Gtk.Label(label="Cliquez sur un écran pour afficher ses options")
        placeholder.set_margin_top(12)
        placeholder.set_margin_bottom(12)
        self.controls.add_named(placeholder, "placeholder")
        self.status = Gtk.Label()
        self.status.set_halign(Gtk.Align.START)
        self.status.set_margin_start(12)
        self.status.set_margin_top(4)
        self.status.set_margin_bottom(4)
        box.pack_start(self.status, False, False, 0)

    def _make_controls(self, mon):
        panel = Gtk.Box(orientation=Gtk.Orientation.VERTICAL, spacing=8)
        panel.set_margin_start(12)
        panel.set_margin_end(12)
        panel.set_margin_top(8)
        panel.set_margin_bottom(8)

        header = Gtk.Box(orientation=Gtk.Orientation.HORIZONTAL, spacing=8)
        name = Gtk.Label()
        name.set_markup(f"<b>{GLib.markup_escape_text(mon['name'])}</b>")
        name.set_xalign(0)
        header.pack_start(name, True, True, 0)
        header.pack_start(Gtk.Label(label="Activé :"), False, False, 0)
        enabled = Gtk.Switch()
        enabled.set_valign(Gtk.Align.CENTER)
        enabled.set_active(mon["enabled"])
        enabled.connect(
            "notify::active",
            lambda switch, _: (mon.update(enabled=switch.get_active()), self.area.queue_draw()),
        )
        header.pack_start(enabled, False, False, 0)
        panel.pack_start(header, False, False, 0)

        mode_row = Gtk.Box(orientation=Gtk.Orientation.HORIZONTAL, spacing=8)
        mode_row.pack_start(Gtk.Label(label="Mode :"), False, False, 0)
        modes = Gtk.ListStore(str, int)
        mode_combo = Gtk.ComboBox.new_with_model(modes)
        renderer = Gtk.CellRendererText()
        mode_combo.pack_start(renderer, True)
        mode_combo.add_attribute(renderer, "text", 0)
        selected = 0
        for index, mode in enumerate(mon["modes"]):
            modes.append([mode_label(mode), index])
            if mode.get("current"):
                selected = index
        mode_combo.set_active(selected)

        def mode_changed(combo):
            iterator = combo.get_active_iter()
            if iterator is None:
                return
            mode = mon["modes"][modes[iterator][1]]
            mon["mode"] = mode
            mon["width"] = mode["width"]
            mon["height"] = mode["height"]
            self.offset_x = self.offset_y = None
            self.area.queue_draw()

        mode_combo.connect("changed", mode_changed)
        mode_row.pack_start(mode_combo, True, True, 0)
        panel.pack_start(mode_row, False, False, 0)

        options = Gtk.Box(orientation=Gtk.Orientation.HORIZONTAL, spacing=8)
        options.pack_start(Gtk.Label(label="Échelle :"), False, False, 0)
        scales = Gtk.ListStore(str, float)
        scale_combo = Gtk.ComboBox.new_with_model(scales)
        scale_renderer = Gtk.CellRendererText()
        scale_combo.pack_start(scale_renderer, True)
        scale_combo.add_attribute(scale_renderer, "text", 0)
        scale_index = 0
        presets = list(SCALE_PRESETS)
        if not any(abs(mon["scale"] - value) < 0.01 for value in presets):
            presets.append(mon["scale"])
            presets.sort()
        for index, value in enumerate(presets):
            scales.append([f"×{value:g}", value])
            if abs(mon["scale"] - value) < 0.01:
                scale_index = index
        scale_combo.set_active(scale_index)
        scale_combo.connect(
            "changed",
            lambda combo: mon.update(scale=scales[combo.get_active()][1])
            if combo.get_active_iter() else None,
        )
        options.pack_start(scale_combo, False, False, 0)

        options.pack_start(Gtk.Label(label="Rotation :"), False, False, 0)
        transforms = Gtk.ListStore(str)
        transform_combo = Gtk.ComboBox.new_with_model(transforms)
        transform_renderer = Gtk.CellRendererText()
        transform_combo.pack_start(transform_renderer, True)
        transform_combo.add_attribute(transform_renderer, "text", 0)
        for transform in TRANSFORMS:
            transforms.append([transform])
        transform_combo.set_active(TRANSFORMS.index(mon["transform"]))

        def transform_changed(combo):
            if combo.get_active() >= 0:
                mon["transform"] = TRANSFORMS[combo.get_active()]
                self.area.queue_draw()

        transform_combo.connect("changed", transform_changed)
        options.pack_start(transform_combo, False, False, 0)
        panel.pack_start(options, False, False, 0)
        return panel

    def load_monitors(self):
        try:
            mango_data = json.loads(subprocess.check_output(
                ["mmsg", "get", "all-monitors"], text=True, timeout=5
            ))
            mango_monitors = {
                monitor["name"]: monitor for monitor in mango_data["monitors"]
            }
            outputs = json.loads(subprocess.check_output(
                ["wlr-randr", "--json"], text=True, timeout=5
            ))
            _, rules = read_rules()
        except (OSError, subprocess.SubprocessError, ValueError, KeyError) as error:
            self.show_error(f"Impossible de lire les écrans Mango :\n{error}")
            return

        self.monitors = []
        for index, output in enumerate(outputs):
            current = mango_monitors.get(output["name"], {})
            modes = output.get("modes", [])
            mode = next((item for item in modes if item.get("current")), None)
            if mode is None:
                mode = next((item for item in modes if item.get("preferred")), None)
            if mode is None and modes:
                mode = modes[0]
            if mode is None:
                continue
            rule = next(
                (params for _, params in rules if rule_matches(params, output)), {}
            )
            rule_x, rule_y = rule_int(rule, "x"), rule_int(rule, "y")
            mon = {
                "name": output["name"],
                "make": output.get("make"),
                "model": output.get("model"),
                "x": rule_x if rule_x is not None else output.get("position", {}).get("x", current.get("x", 0)),
                "y": rule_y if rule_y is not None else output.get("position", {}).get("y", current.get("y", 0)),
                "width": mode["width"],
                "height": mode["height"],
                "mode": mode,
                "modes": modes,
                "scale": output.get("scale", current.get("scale", 1.0)),
                "transform": output.get("transform", "normal"),
                "enabled": output.get("enabled", True),
                "was_enabled": output.get("enabled", True),
                "rule": rule,
                "color": COLORS[index % len(COLORS)],
            }
            self.monitors.append(mon)

        for child in list(self.controls.get_children()):
            if self.controls.child_get_property(child, "name") != "placeholder":
                self.controls.remove(child)
        for mon in self.monitors:
            self.controls.add_named(self._make_controls(mon), f"mon-{mon['name']}")
        self.controls.set_visible_child_name("placeholder")
        self.offset_x = self.offset_y = None
        self.area.queue_draw()
        self.status.set_text(f"{len(self.monitors)} écran(s) détecté(s).")

    def _geometry(self):
        alloc = self.area.get_allocation()
        visible = [m for m in self.monitors if m["enabled"]]
        if not visible:
            return alloc.width / 2, alloc.height / 2, 0.1
        min_x = min(m["x"] for m in visible)
        min_y = min(m["y"] for m in visible)
        max_x = max(m["x"] + self._display_size(m)[0] for m in visible)
        max_y = max(m["y"] + self._display_size(m)[1] for m in visible)
        span_x, span_y = max_x - min_x, max_y - min_y
        zoom = min((alloc.width - 80) / span_x, (alloc.height - 80) / span_y, 0.12)
        zoom = max(zoom, 0.02)
        return (
            (alloc.width - span_x * zoom) / 2 - min_x * zoom,
            (alloc.height - span_y * zoom) / 2 - min_y * zoom,
            zoom,
        )

    @staticmethod
    def _display_size(mon):
        if mon["transform"] in ("90", "270", "flipped-90", "flipped-270"):
            return mon["height"], mon["width"]
        return mon["width"], mon["height"]

    def _offset(self):
        if self.dragged is None or self.offset_x is None:
            self.offset_x, self.offset_y, self.zoom = self._geometry()
        return self.offset_x, self.offset_y, self.zoom

    def draw(self, _, cr):
        cr.set_source_rgb(0.10, 0.10, 0.12)
        cr.paint()
        ox, oy, zoom = self._offset()
        for mon in self.monitors:
            x, y = ox + mon["x"] * zoom, oy + mon["y"] * zoom
            display_width, display_height = self._display_size(mon)
            width, height = display_width * zoom, display_height * zoom
            r, g, b = mon["color"]
            cr.set_source_rgba(r, g, b, 0.85 if mon["enabled"] else 0.3)
            cr.rectangle(x, y, width, height)
            cr.fill_preserve()
            if mon is self.dragged:
                cr.set_source_rgb(1, 1, 0.4)
                cr.set_line_width(3)
            else:
                cr.set_source_rgba(1, 1, 1, 0.6 if mon["enabled"] else 0.2)
                cr.set_line_width(1.5)
            cr.stroke()
            cr.set_source_rgba(1, 1, 1, 1 if mon["enabled"] else 0.4)
            cr.select_font_face("Sans", cairo.FONT_SLANT_NORMAL, cairo.FONT_WEIGHT_BOLD)
            cr.set_font_size(13)
            lines = [
                mon["name"],
                f"{mon['width']}×{mon['height']}",
                f"({mon['x']}, {mon['y']})",
            ]
            if not mon["enabled"]:
                lines.append("[désactivé]")
            text_y = y + (height - len(lines) * 17) / 2 + 13
            for line in lines:
                extents = cr.text_extents(line)
                cr.move_to(x + (width - extents.width) / 2, text_y)
                cr.show_text(line)
                text_y += 17

    def button_press(self, _, event):
        if event.button != 1:
            return False
        ox, oy, zoom = self._offset()
        for mon in reversed(self.monitors):
            if not mon["enabled"]:
                continue
            x, y = ox + mon["x"] * zoom, oy + mon["y"] * zoom
            display_width, display_height = self._display_size(mon)
            width, height = display_width * zoom, display_height * zoom
            if x <= event.x <= x + width and y <= event.y <= y + height:
                self.dragged = mon
                self.grab_dx, self.grab_dy = event.x - x, event.y - y
                self.controls.set_visible_child_name(f"mon-{mon['name']}")
                self.area.queue_draw()
                break
        return False

    def motion(self, _, event):
        if self.dragged is not None:
            ox, oy, zoom = self._offset()
            self.dragged["x"] = round((event.x - ox - self.grab_dx) / zoom)
            self.dragged["y"] = round((event.y - oy - self.grab_dy) / zoom)
            self._snap(self.dragged)
            self.dragged["x"] = max(0, self.dragged["x"])
            self.dragged["y"] = max(0, self.dragged["y"])
            self.area.queue_draw()
        return False

    def button_release(self, _, event):
        if event.button == 1 and self.dragged is not None:
            self._snap(self.dragged, 100)
            self._force_contact(self.dragged)
            self.dragged["x"] = max(0, self.dragged["x"])
            self.dragged["y"] = max(0, self.dragged["y"])
            self.dragged = None
            self.offset_x = self.offset_y = None
            self.area.queue_draw()
        return False

    def _snap(self, mon, distance=60):
        width, height = self._display_size(mon)
        for other in self.monitors:
            if other is mon or not other["enabled"]:
                continue
            other_width, other_height = self._display_size(other)
            if abs(mon["x"] - (other["x"] + other_width)) < distance:
                mon["x"] = other["x"] + other_width
            elif abs(mon["x"] + width - other["x"]) < distance:
                mon["x"] = other["x"] - width
            elif abs(mon["x"] - other["x"]) < distance:
                mon["x"] = other["x"]
            if abs(mon["y"] - (other["y"] + other_height)) < distance:
                mon["y"] = other["y"] + other_height
            elif abs(mon["y"] + height - other["y"]) < distance:
                mon["y"] = other["y"] - height
            elif abs(mon["y"] - other["y"]) < distance:
                mon["y"] = other["y"]

    def _force_contact(self, mon):
        others = [item for item in self.monitors if item is not mon and item["enabled"]]
        if not others:
            return
        w, h = self._display_size(mon)

        def touching(other):
            ow, oh = self._display_size(other)
            x_overlap = mon["x"] < other["x"] + ow and mon["x"] + w > other["x"]
            y_overlap = mon["y"] < other["y"] + oh and mon["y"] + h > other["y"]
            x_touch = abs(mon["x"] - (other["x"] + ow)) <= 2 or abs(mon["x"] + w - other["x"]) <= 2
            y_touch = abs(mon["y"] - (other["y"] + oh)) <= 2 or abs(mon["y"] + h - other["y"]) <= 2
            return (x_overlap and y_touch) or (y_overlap and x_touch)

        if any(touching(other) for other in others):
            return
        best = None
        for other in others:
            ow, oh = self._display_size(other)
            for x in (other["x"] + ow, other["x"] - w):
                if x < 0:
                    continue
                y = mon["y"]
                cost = abs(x - mon["x"])
                if not (y < other["y"] + oh and y + h > other["y"]):
                    options = (other["y"], other["y"] + oh - h)
                    y = min(options, key=lambda value: abs(value - y))
                    cost += abs(y - mon["y"])
                if best is None or cost < best[0]:
                    best = (cost, x, y)
            for y in (other["y"] + oh, other["y"] - h):
                if y < 0:
                    continue
                x = mon["x"]
                cost = abs(y - mon["y"])
                if not (x < other["x"] + ow and x + w > other["x"]):
                    options = (other["x"], other["x"] + ow - w)
                    x = min(options, key=lambda value: abs(value - x))
                    cost += abs(x - mon["x"])
                if best is None or cost < best[0]:
                    best = (cost, x, y)
        if best:
            mon["x"], mon["y"] = max(0, round(best[1])), max(0, round(best[2]))

    def apply(self, _):
        enabled = [mon for mon in self.monitors if mon["enabled"]]
        if not enabled:
            self.show_error("Au moins un écran doit rester activé.")
            return
        errors = []
        for mon in self.monitors:
            name = mon["name"]
            if not mon["enabled"]:
                if mon["was_enabled"]:
                    result = subprocess.run(
                        ["mmsg", "dispatch", f"disable_monitor,{name}"],
                        capture_output=True, text=True, timeout=5,
                    )
                    if result.returncode:
                        errors.append(f"{name} : désactivation impossible")
                continue
            if not mon["was_enabled"]:
                result = subprocess.run(
                    ["mmsg", "dispatch", f"enable_monitor,{name}"],
                    capture_output=True, text=True, timeout=5,
                )
                if result.returncode:
                    errors.append(f"{name} : activation impossible")
                    continue
            hz = f"{mon['mode']['refresh']:.3f}".rstrip("0").rstrip(".")
            command = [
                "wlr-randr", "--output", name,
                "--mode", f"{mon['width']}x{mon['height']}@{hz}Hz",
                "--pos", f"{mon['x']},{mon['y']}",
                "--scale", f"{mon['scale']:g}",
                "--transform", mon["transform"],
            ]
            result = subprocess.run(command, capture_output=True, text=True, timeout=5)
            if result.returncode:
                detail = result.stderr.strip().splitlines()
                errors.append(f"{name} : {detail[0] if detail else 'échec wlr-randr'}")

        try:
            self.save_rules()
        except OSError as error:
            self.show_error(f"Impossible d’enregistrer {CONFIG_FILE} :\n{error}")
            return
        for mon in self.monitors:
            mon["was_enabled"] = mon["enabled"]
        self.status.set_text(
            "⚠ " + "; ".join(errors) if errors
            else "✓ Écrans appliqués ; règles Mango enregistrées."
        )

    def save_rules(self):
        lines, rules = read_rules()
        retained = list(lines)
        updated = []
        for mon in self.monitors:
            match = next(
                ((line, params) for line, params in rules
                 if line in retained and rule_matches(params, mon)),
                None,
            )
            params = dict(match[1]) if match else {
                "name": f"^{re.escape(mon['name'])}$"
            }
            if match:
                retained.remove(match[0])
            params.update({
                "width": str(mon["width"]),
                "height": str(mon["height"]),
                "refresh": f"{mon['mode']['refresh']:.3f}".rstrip("0").rstrip("."),
                "x": str(mon["x"]),
                "y": str(mon["y"]),
                "scale": f"{mon['scale']:g}",
                "rr": str(TRANSFORM_IDS[mon["transform"]]),
                "disable": "0" if mon["enabled"] else "1",
            })
            updated.append("monitor_rule=" + ",".join(
                f"{key}:{value}" for key, value in params.items()
            ) + "\n")
        remaining = [
            line for line in retained if line.strip().startswith("monitor_rule=")
        ]
        other_lines = [
            line for line in retained if not line.strip().startswith("monitor_rule=")
        ]
        content = "".join(other_lines + updated + remaining)
        os.makedirs(os.path.dirname(CONFIG_FILE), exist_ok=True)
        temporary = CONFIG_FILE + ".tmp"
        with open(temporary, "w", encoding="utf-8") as file:
            file.write(content)
        os.replace(temporary, CONFIG_FILE)

    def show_error(self, message):
        dialog = Gtk.MessageDialog(
            transient_for=self, flags=0, message_type=Gtk.MessageType.ERROR,
            buttons=Gtk.ButtonsType.OK, text="Erreur",
        )
        dialog.format_secondary_text(message)
        dialog.run()
        dialog.destroy()


class MangoMonitorApp(Gtk.Application):
    def __init__(self):
        super().__init__(application_id="org.mangowm.MonitorSettings")
        self.window = None

    def do_activate(self):
        if self.window is None:
            self.window = MangoMonitorGUI(self)
            self.window.connect("destroy", self._window_destroyed)
            self.window.show_all()
        self.window.present()

    def _window_destroyed(self, _window):
        self.window = None


if __name__ == "__main__":
    MangoMonitorApp().run()
