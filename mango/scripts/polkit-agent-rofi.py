#!/usr/bin/env python3
"""Agent d'authentification polkit qui demande le mot de passe via rofi.

Implémente directement l'interface D-Bus org.freedesktop.PolicyKit1.AuthenticationAgent
(pas de sous-classe PolkitAgent.Listener, qui plante avec PyGObject) et utilise
PolkitAgent.Session pour la vérification du mot de passe.

Thème rofi optionnel : ~/.config/rofi/modules/applets/polkit.rasi
(ou variable d'environnement ROFI_POLKIT_THEME).
"""
import json
import os
import re
import subprocess
import sys
import tempfile

import gi

gi.require_version("Gio", "2.0")
gi.require_version("GLib", "2.0")
gi.require_version("Polkit", "1.0")
gi.require_version("PolkitAgent", "1.0")
from gi.repository import Gio, GLib, Polkit, PolkitAgent  # noqa: E402

THEME = os.environ.get(
    "ROFI_POLKIT_THEME",
    os.path.expanduser("~/.config/rofi/modules/applets/polkit.rasi"),
)
MAX_TRIES = 3
OBJECT_PATH = "/org/rofi/PolkitAgent"
OVERLAY = os.path.join(os.path.dirname(os.path.abspath(__file__)), "polkit-eye-overlay.py")
COLORS_RASI = os.path.expanduser("~/.config/rofi/colors.rasi")
# combinaison interne jamais utilisée par l'utilisateur : sert à faire sortir
# rofi en code 10 (avec le texte saisi) quand on clique sur l'icône œil
TOGGLE_KEY = "Ctrl+Alt+Shift+F12"

POLKIT_NAME = "org.freedesktop.PolicyKit1"
AUTHORITY_PATH = "/org/freedesktop/PolicyKit1/Authority"
AUTHORITY_IFACE = "org.freedesktop.PolicyKit1.Authority"
AGENT_IFACE = "org.freedesktop.PolicyKit1.AuthenticationAgent"

AGENT_XML = f"""
<node>
  <interface name='{AGENT_IFACE}'>
    <method name='BeginAuthentication'>
      <arg type='s' name='action_id' direction='in'/>
      <arg type='s' name='message' direction='in'/>
      <arg type='s' name='icon_name' direction='in'/>
      <arg type='a{{ss}}' name='details' direction='in'/>
      <arg type='s' name='cookie' direction='in'/>
      <arg type='a(sa{{sv}})' name='identities' direction='in'/>
    </method>
    <method name='CancelAuthentication'>
      <arg type='s' name='cookie' direction='in'/>
    </method>
  </interface>
</node>
"""


def notify(text):
    try:
        Gio.Subprocess.new(
            ["notify-send", "-u", "normal", "Authentification", text],
            Gio.SubprocessFlags.NONE,
        )
    except GLib.Error:
        pass


def build_identities(raw):
    """Convertit les identités D-Bus [(kind, {..})] en objets Polkit.Identity."""
    result = []
    for kind, props in raw:
        if kind == "unix-user":
            result.append(Polkit.UnixUser.new(int(props["uid"])))
        elif kind == "unix-group":
            result.append(Polkit.UnixGroup.new(int(props["gid"])))
    return result


def pick_identity(identities):
    """Soi-même si possible, sinon le premier utilisateur (ex. root)."""
    me = os.getuid()
    users = [i for i in identities if isinstance(i, Polkit.UnixUser)]
    for ident in users:
        if ident.get_uid() == me:
            return ident
    if any(isinstance(i, Polkit.UnixGroup) for i in identities):
        return Polkit.UnixUser.new(me)
    return users[0] if users else None


class Auth:
    """Une demande d'autorisation en cours."""

    def __init__(self, agent, invocation, message, cookie, identity):
        self.agent = agent
        self.invocation = invocation
        self.message = message
        self.cookie = cookie
        self.identity = identity
        self.session = None
        self.rofi = None
        self.overlay = None
        self.arm_tries = 0
        self.tries = 0
        self.done = False
        self.user_cancelled = False

    # -- session polkit ------------------------------------------------
    def start(self):
        self.session = PolkitAgent.Session.new(self.identity, self.cookie)
        self.session.connect("request", self.on_request)
        self.session.connect("show-error", self.on_show_error)
        self.session.connect("show-info", lambda s, t: None)
        self.session.connect("completed", self.on_completed)
        self.session.initiate()

    def on_request(self, session, prompt, echo_on):
        self.ask(prompt, echo_on)

    def on_show_error(self, session, text):
        notify(text)

    def on_completed(self, session, gained):
        if session is not self.session or self.done:
            return
        if gained or self.user_cancelled:
            self.finish()
            return
        self.tries += 1
        if self.tries < MAX_TRIES:
            notify("Mot de passe incorrect, réessaie.")
            self.start()
        else:
            notify("Authentification échouée.")
            self.finish()

    # -- rofi ----------------------------------------------------------
    def ask(self, prompt, echo_on):
        self.label = prompt.strip().rstrip(":").strip() or "Mot de passe"
        self.hidden = not echo_on
        self.run_rofi("")

    def run_rofi(self, text):
        self.kill_overlay()
        self.arm_tries = 0
        mesg = GLib.markup_escape_text(self.message)
        mesg += " · Clic sur l'œil : afficher/masquer · Échap : annuler"
        argv = [
            "rofi", "-dmenu",
            "-p", self.label,
            "-mesg", mesg,
            "-filter", text,
            "-kb-custom-1", TOGGLE_KEY,
        ]
        if self.hidden:
            argv.append("-password")
        if os.path.isfile(THEME):
            argv += ["-theme", THEME]
        # icône œil fermé/ouvert selon l'état (mot de passe masqué/affiché)
        eye = "󰈈" if self.hidden else "󰈉"
        argv += ["-theme-str", f'textbox-prompt-colon {{ str: "{eye}"; }}']
        try:
            self.rofi = Gio.Subprocess.new(
                argv,
                Gio.SubprocessFlags.STDIN_PIPE | Gio.SubprocessFlags.STDOUT_PIPE,
            )
        except GLib.Error as err:
            print(f"polkit-agent-rofi: impossible de lancer rofi: {err.message}", file=sys.stderr)
            self.user_cancelled = True
            self.session.cancel()
            return
        self.rofi.communicate_utf8_async("", None, self.on_rofi_done)
        GLib.timeout_add(350, self.arm_overlay)

    # -- clic sur l'icône œil -----------------------------------------
    def urgent_rgb(self):
        try:
            with open(COLORS_RASI, encoding="utf-8") as f:
                m = re.search(r"urgent:\s*#([0-9a-fA-F]{6})", f.read())
            if m:
                h = m.group(1)
                return tuple(int(h[i:i + 2], 16) for i in (0, 2, 4))
        except OSError:
            pass
        return (0xFF, 0xB4, 0xAB)

    def monitors(self):
        try:
            out = subprocess.run(
                ["mmsg", "get", "all-monitors"],
                capture_output=True, text=True, timeout=2,
            ).stdout
            return json.loads(out).get("monitors", [])
        except Exception:
            return []

    def arm_overlay(self):
        if self.done or self.rofi is None or self.overlay is not None:
            return False
        self.arm_tries += 1
        try:
            from PIL import Image
        except ImportError:
            return False
        try:
            with tempfile.NamedTemporaryFile(suffix=".png", delete=False, dir="/tmp") as tf:
                shot = tf.name
            try:
                subprocess.run(
                    ["grim", shot], timeout=3,
                    stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL,
                )
                img = Image.open(shot).convert("RGB")
            finally:
                try:
                    os.unlink(shot)
                except OSError:
                    pass
            px = img.load()
            W, H = img.size
            ur, ug, ub = self.urgent_rgb()
            tol = 22
            for mon in self.monitors():
                if not mon.get("active"):
                    continue
                cx = int(mon["x"] + mon["width"] / 2)
                cy = int(mon["y"] + mon["height"] / 2)
                # l'icône est à droite du champ de saisie, à hauteur du prompt
                x0, x1 = max(0, cx + 170), min(W, cx + 300)
                y0, y1 = max(0, cy - 280), min(H, cy + 280)
                minx = miny = 10 ** 9
                maxx = maxy = -1
                count = 0
                for y in range(y0, y1):
                    for x in range(x0, x1):
                        r, g, b = px[x, y]
                        if abs(r - ur) <= tol and abs(g - ug) <= tol and abs(b - ub) <= tol:
                            count += 1
                            if x < minx:
                                minx = x
                            if x > maxx:
                                maxx = x
                            if y < miny:
                                miny = y
                            if y > maxy:
                                maxy = y
                gw, gh = maxx - minx + 1, maxy - miny + 1
                if count >= 250 and 20 <= gw <= 80 and 15 <= gh <= 80:
                    argv = [
                        "python3", OVERLAY,
                        "--output", str(mon.get("name", "")),
                        "--x", str(minx - int(mon["x"])),
                        "--y", str(miny - int(mon["y"])),
                        "--w", str(gw),
                        "--h", str(gh),
                    ]
                    self.overlay = Gio.Subprocess.new(argv, Gio.SubprocessFlags.NONE)
                    self.overlay.wait_async(None, self.on_overlay_done)
                    return False
        except Exception as err:
            print(f"polkit-agent-rofi: overlay œil: {err}", file=sys.stderr)
        # rofi n'est peut-être pas encore dessiné : on retente un peu
        return self.arm_tries < 8

    def on_overlay_done(self, proc, result):
        try:
            proc.wait_finish(result)
        except GLib.Error:
            return
        if self.overlay is not proc:
            return
        self.overlay = None
        if self.done or self.rofi is None:
            return
        # rofi garde le focus clavier (l'overlay ne le prend jamais) : on lui
        # envoie la combinaison interne pour qu'il rende le texte saisi (code 10)
        try:
            Gio.Subprocess.new(
                ["wtype",
                 "-M", "ctrl", "-M", "alt", "-M", "shift", "-k", "F12",
                 "-m", "shift", "-m", "alt", "-m", "ctrl"],
                Gio.SubprocessFlags.NONE,
            )
        except GLib.Error as err:
            print(f"polkit-agent-rofi: wtype: {err.message}", file=sys.stderr)

    def kill_overlay(self):
        if self.overlay is not None:
            try:
                self.overlay.force_exit()
            except Exception:
                pass
            self.overlay = None

    def on_rofi_done(self, proc, result):
        if self.done:
            return
        try:
            _ok, out, _err = proc.communicate_utf8_finish(result)
        except GLib.Error:
            out = None
        status = proc.get_exit_status()
        if status == 0 and out is not None:
            self.kill_overlay()
            self.session.response(out.rstrip("\n"))
        elif status == 10 and out is not None:
            # clic sur l'icône œil : bascule afficher/masquer, texte conservé
            self.hidden = not self.hidden
            self.run_rofi(out.rstrip("\n"))
        else:
            self.user_cancelled = True
            self.kill_overlay()
            self.session.cancel()

    # -- fin -----------------------------------------------------------
    def cancel(self):
        """Annulation demandée par polkit."""
        self.user_cancelled = True
        self.kill_overlay()
        if self.rofi is not None:
            try:
                self.rofi.force_exit()
            except Exception:
                pass
        if self.session is not None:
            self.session.cancel()
        self.finish()

    def finish(self):
        if self.done:
            return
        self.done = True
        self.kill_overlay()
        if self.rofi is not None:
            try:
                self.rofi.force_exit()
            except Exception:
                pass
        self.agent.active.pop(self.cookie, None)
        if self.user_cancelled:
            self.invocation.return_dbus_error(
                "org.freedesktop.PolicyKit1.Error.Cancelled",
                "Authentication cancelled",
            )
        else:
            self.invocation.return_value(None)


class Agent:
    def __init__(self, bus):
        self.bus = bus
        self.active = {}

    def polkit_owner(self):
        res = self.bus.call_sync(
            "org.freedesktop.DBus", "/org/freedesktop/DBus", "org.freedesktop.DBus",
            "GetNameOwner", GLib.Variant("(s)", (POLKIT_NAME,)),
            GLib.VariantType("(s)"), Gio.DBusCallFlags.NONE, 2000, None,
        )
        return res.unpack()[0]

    def on_method_call(self, conn, sender, path, iface, method, params, invocation):
        # seul polkitd a le droit de nous appeler
        try:
            owner = self.polkit_owner()
        except GLib.Error:
            owner = None
        if sender != owner:
            invocation.return_dbus_error(
                "org.freedesktop.DBus.Error.AccessDenied", "Only polkitd may call this agent")
            return

        if method == "BeginAuthentication":
            _action_id, message, _icon, _details, cookie, raw_ids = params.unpack()
            identity = pick_identity(build_identities(raw_ids))
            if identity is None:
                invocation.return_dbus_error(
                    "org.freedesktop.PolicyKit1.Error.Failed", "No usable identity")
                return
            auth = Auth(self, invocation, message, cookie, identity)
            self.active[cookie] = auth
            auth.start()
        elif method == "CancelAuthentication":
            (cookie,) = params.unpack()
            auth = self.active.get(cookie)
            invocation.return_value(None)
            if auth is not None:
                auth.cancel()

    def export(self):
        info = Gio.DBusNodeInfo.new_for_xml(AGENT_XML).interfaces[0]
        self.bus.register_object(OBJECT_PATH, info, self.on_method_call, None, None)

    def register_with_polkit(self):
        session = Polkit.UnixSession.new_for_process_sync(os.getpid(), None)
        if session is None:
            raise RuntimeError("session logind introuvable")
        subject = ("unix-session", {"session-id": GLib.Variant("s", session.get_session_id())})
        locale = os.environ.get("LANG", "en_US.UTF-8")
        self.bus.call_sync(
            POLKIT_NAME, AUTHORITY_PATH, AUTHORITY_IFACE, "RegisterAuthenticationAgent",
            GLib.Variant("((sa{sv})ss)", (subject, locale, OBJECT_PATH)),
            None, Gio.DBusCallFlags.NONE, 5000, None,
        )


def main():
    try:
        bus = Gio.bus_get_sync(Gio.BusType.SYSTEM, None)
    except GLib.Error as err:
        print(f"polkit-agent-rofi: bus système inaccessible: {err.message}", file=sys.stderr)
        return 1

    agent = Agent(bus)
    agent.export()
    try:
        agent.register_with_polkit()
    except (GLib.Error, RuntimeError) as err:
        msg = getattr(err, "message", str(err))
        print(f"polkit-agent-rofi: enregistrement impossible: {msg}", file=sys.stderr)
        print("Un autre agent (polkit-gnome...) tourne peut-être déjà.", file=sys.stderr)
        return 1

    GLib.MainLoop().run()
    return 0


if __name__ == "__main__":
    sys.exit(main())