#!/usr/bin/env python3
"""Pilote rofi-blocks : touches, résultat en direct et historique."""
import json, os, signal, subprocess, sys, time
from pathlib import Path

VIEW = os.environ.get("CALC_VIEW", "grid")
STATE = Path(os.environ["CALC_STATE"])
SAVED = Path(os.environ.get("XDG_RUNTIME_DIR", "/tmp")) / "calc-expr"
# Même fichier que rofi-calc : l'historique existant est conservé
HISTORY = Path(os.environ.get("XDG_DATA_HOME", Path.home() / ".local/share")) / "rofi/rofi_calc_history"

KEYS = ["C", "÷", "×", "⌫",
        "7", "8", "9", "−",
        "4", "5", "6", "+",
        "1", "2", "3", "( )",
        "%", "0", ".", "="]
OPERATORS = {"C", "÷", "×", "⌫", "−", "+", "( )"}
EQUAL = KEYS.index("=")
LOG = Path(os.environ.get("XDG_RUNTIME_DIR", "/tmp")) / "calc-debug.log"
last_set = 0.0  # dernier moment où le script a modifié la barre
PLAIN = str.maketrans({"÷": "/", "×": "*", "−": "-"})


def evaluate(expr):
    expr = expr.translate(PLAIN).strip().rstrip("=").strip()
    if not expr or expr[-1] in "+-*/(^.":
        return ""
    expr += ")" * max(0, expr.count("(") - expr.count(")"))
    try:
        out = subprocess.run(["qalc", "-t", expr], capture_output=True, text=True,
                             timeout=2, stdin=subprocess.DEVNULL).stdout
    except (OSError, subprocess.TimeoutExpired):
        return ""
    lines = [l for l in out.splitlines() if l and not l.startswith(("warning", "error"))]
    return lines[-1].strip() if lines else ""


def history():
    try:
        return [l for l in HISTORY.read_text().splitlines() if l.strip()]
    except OSError:
        return []


def save_history(lines):
    HISTORY.parent.mkdir(parents=True, exist_ok=True)
    HISTORY.write_text("".join(l + "\n" for l in lines))


def remember(expr, result):
    line = f"{expr} = {result}"
    if result and result != expr and history()[-1:] != [line]:
        save_history(history() + [line])


def send(expr, set_input=False):
    msg = {"input action": "send", "message": evaluate(expr)}
    if set_input:
        global last_set
        last_set = time.monotonic()
        msg["input"] = expr
    if VIEW == "grid":
        msg["lines"] = [{"text": k, "highlight": k in OPERATORS, "urgent": k == "="} for k in KEYS]
        msg["active entry"] = EQUAL
    else:
        msg["lines"] = [{"text": l, "data": str(i)} for i, l in reversed(list(enumerate(history())))]
    print(json.dumps(msg), flush=True)


def copy_and_quit(text):
    subprocess.run(["wl-copy", "--", text])
    close()


def close():
    os.kill(os.getppid(), signal.SIGTERM)  # le parent est rofi
    sys.exit(0)


def press(key, expr, fresh):
    """Renvoie (expression, fresh). fresh = on vient d'appuyer sur ="""
    if key == "C":
        return "", False
    if key == "⌫":
        return expr[:-1], False
    if key == "=":
        result = evaluate(expr)
        if not result:
            return expr, fresh
        remember(expr.rstrip("="), result)
        return result, True
    if key == "( )":
        opened = expr.count("(") > expr.count(")")
        key = ")" if opened and expr[-1:] not in "+-*/×÷−(" else "("
    if fresh and (key.isdigit() or key in (".", "(")):
        expr = ""  # nouveau calcul après =
    return expr + key, False


def main():
    try:
        expr = SAVED.read_text()  # reprise après Ctrl+H
        SAVED.unlink()
    except OSError:
        expr = ""
    fresh = False
    send(expr, set_input=True)

    LOG.write_text("")
    for raw in sys.stdin:
        with LOG.open("a") as log:
            log.write(f"{time.monotonic():.3f} expr={expr!r} {raw}")
        event = json.loads(raw)
        name, value = event["name"], event["value"]

        if name == "input change":
            # Échos (parfois vides ou partiels) de notre propre mise à jour
            if value == expr or time.monotonic() - last_set < 0.15:
                continue
            expr, fresh = value, False
            if expr.endswith("="):  # touche = du clavier
                expr, fresh = press("=", expr[:-1], False)
                send(expr, set_input=True)
            else:
                send(expr)
        elif name == "select entry":
            if VIEW == "history":
                copy_and_quit(value.rsplit(" = ", 1)[-1])
            expr, fresh = press(value, expr, fresh)
            send(expr, set_input=True)
        elif name == "execute custom input":  # Ctrl+Entrée
            result = evaluate(value)
            if result:
                remember(value, result)
                copy_and_quit(result)
        elif name == "delete entry" and VIEW == "history":
            lines = history()
            index = int(event["data"])
            if index < len(lines):
                del lines[index]
                save_history(lines)
            send(expr)
        elif name == "custom key" and value == "1":  # Ctrl+H
            SAVED.write_text(expr)
            STATE.write_text("history" if VIEW == "grid" else "grid")
            close()


if __name__ == "__main__":
    main()