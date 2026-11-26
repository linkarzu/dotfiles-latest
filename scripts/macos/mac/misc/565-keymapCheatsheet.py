#!/usr/bin/env python3
"""Forager keymap cheatsheet: joins the ZMK keymap with skhdrc.

Most Forager keys send a modifier + F-key chord that only means something
because skhd catches it. This reads both files on every run and prints one
line per bound key: layer, keys to press, chord sent, and what it does.

  565-keymapCheatsheet.py --list          fzf input (id<TAB>visible line)
  565-keymapCheatsheet.py --preview ID    layer grid + details for one line
  565-keymapCheatsheet.py --print         plain table, for a quick look

Opened by 565-skhdQatKeymaps.sh (W+/ on the Forager, ctrl+alt+cmd F2).
Chords skhd doesn't handle are described from NOTES below; add yours there.
"""

import os
import re
import shutil
import sys
from collections import deque

HOME = os.path.expanduser("~")
KEYMAP_FILE = os.environ.get(
    "KEYMAP_FILE", f"{HOME}/github/zmk-keyboard-forager/config/forager.keymap"
)
SKHDRC = os.environ.get("SKHDRC", f"{HOME}/github/dotfiles-latest/skhd/skhdrc")

# Physical key names, by key position, as labeled on the base (mac) layer.
POS = (
    "Q W E R T Y U I O P "
    "A S D F G H J K L ; "
    "Z X C V B N M , . / "
    "Bspc LShift Space Enter"
).split()

# Chords skhd doesn't handle: macOS shortcuts and apps that read the chord
# themselves. Key: modifiers in ctrl alt shift cmd order, then the key.
NOTES = {
    "cmd w": "close window or tab",
    "cmd c": "copy",
    "cmd v": "paste",
    "cmd z": "undo",
    "cmd tab": "app switcher",
    "cmd `": "next window of this app",
    "cmd =": "zoom in",
    "cmd -": "zoom out",
    "cmd [": "back",
    "cmd ]": "forward",
    "shift cmd [": "previous tab",
    "shift cmd ]": "next tab",
    "ctrl cmd q": "lock screen",
    "ctrl z": "suspend (terminal) / undo (Windows)",
    "ctrl c": "copy (Windows)",
    "ctrl v": "paste (Windows)",
    "alt e": "accent dead key (é)",
    "alt n": "tilde dead key (ñ)",
}

MOD_ORDER = ("ctrl", "alt", "shift", "cmd")
MOD_SYMBOL = {"ctrl": "⌃", "alt": "⌥", "shift": "⇧", "cmd": "⌘"}
MOD_FUNCS = {
    "LS": "shift", "RS": "shift", "LC": "ctrl", "RC": "ctrl",
    "LA": "alt", "RA": "alt", "LG": "cmd", "RG": "cmd",
}
MOD_KEYCODES = {
    "LSHFT": "shift", "LSHIFT": "shift", "RSHFT": "shift", "RSHIFT": "shift",
    "LCTRL": "ctrl", "RCTRL": "ctrl", "LCTL": "ctrl", "RCTL": "ctrl",
    "LALT": "alt", "RALT": "alt", "LGUI": "cmd", "RGUI": "cmd",
    "LCMD": "cmd", "RCMD": "cmd", "LWIN": "cmd", "RWIN": "cmd",
}
KEY_NAMES = {
    "SEMI": ";", "SEMICOLON": ";", "FSLH": "/", "SLASH": "/", "COMMA": ",",
    "DOT": ".", "PERIOD": ".", "LBKT": "[", "RBKT": "]", "GRAVE": "`",
    "EQUAL": "=", "MINUS": "-", "BSLH": "\\", "SQT": "'", "APOS": "'",
    "TAB": "tab", "RET": "enter", "ENTER": "enter", "SPACE": "space",
    "BSPC": "bspc", "ESC": "esc", "DEL": "del", "HOME": "home", "END": "end",
    "PG_UP": "pgup", "PG_DN": "pgdn", "LEFT": "←", "RIGHT": "→", "UP": "↑",
    "DOWN": "↓", "CAPSLOCK": "capslock", "CAPS": "capslock",
    "K_VOL_UP": "volume up", "C_VOL_UP": "volume up",
    "K_VOL_DN": "volume down", "C_VOL_DN": "volume down",
    "C_PREV": "previous track", "C_NEXT": "next track", "C_PP": "play/pause",
    "C_BRI_UP": "brightness up", "C_BRI_DN": "brightness down",
}
SHIFTED = dict(zip("1234567890-=`[]\\;',./", "!@#$%^&*()_+~{}|:\"<>?"))
# skhd spells a few keys differently.
SKHD_KEY = {"enter": "return", "bspc": "backspace", "esc": "escape",
            "pgup": "pageup", "pgdn": "pagedown", "←": "left", "→": "right",
            "↑": "up", "↓": "down"}

DIM, BOLD, REV, RESET = "\033[2m", "\033[1m", "\033[7m", "\033[0m"
CYAN, YELLOW, MAGENTA = "\033[36m", "\033[33m", "\033[35m"


# ---------------------------------------------------------------- keymap

def strip_comments(text):
    text = re.sub(r"/\*.*?\*/", "", text, flags=re.S)
    return re.sub(r"//[^\n]*", "", text)


def parse_keymap(path):
    text = strip_comments(open(path).read())
    defines = {m[1]: int(m[2]) for m in re.finditer(r"#define\s+(\w+)\s+(\d+)", text)}

    # Custom behaviors: hold-taps say which behaviors hold and tap use.
    hold_taps = {}
    for m in re.finditer(r"(\w+):\s*\w+\s*\{([^{}]*)\}", text):
        body = m[2]
        if "behavior-hold-tap" in body:
            b = re.search(r"bindings\s*=\s*<&(\w+)>\s*,\s*<&(\w+)>", body)
            if b:
                hold_taps[m[1]] = (b[1], b[2])
    hold_taps.setdefault("lt", ("mo", "kp"))
    hold_taps.setdefault("mt", ("kp", "kp"))

    keymap = text[text.index("zmk,keymap"):]
    layers = []
    for m in re.finditer(r"(\w+)\s*\{([^{}]*?bindings\s*=\s*<(.*?)>\s*;[^{}]*)\}", keymap, re.S):
        node, body, bindings = m[1], m[2], m[3]
        name = re.search(r'display-name\s*=\s*"([^"]*)"', body)
        name = name[1] if name else node.replace("layer_", "")
        cells = [c.split() for c in bindings.split("&") if c.strip()]
        layers.append({"node": node, "name": name, "bindings": cells})

    combos = []
    combo_block = re.search(r"zmk,combos\"?;(.*?)\n\s{4}\};", text, re.S)
    for m in re.finditer(r"(\w+)\s*\{([^{}]*)\}", combo_block[1] if combo_block else ""):
        body = m[2]
        pos = re.search(r"key-positions\s*=\s*<([^>]*)>", body)
        bnd = re.search(r"bindings\s*=\s*<&([^>]*)>", body)
        lay = re.search(r"layers\s*=\s*<([^>]*)>", body)
        if not (pos and bnd):
            continue
        layer_ids = [layer_index(t, defines) for t in lay[1].split()] if lay else list(range(len(layers)))
        combos.append({
            "name": m[1],
            "positions": [int(p) for p in pos[1].split()],
            "binding": bnd[1].split(),
            "layers": layer_ids,
        })
    return {"defines": defines, "hold_taps": hold_taps, "layers": layers, "combos": combos}


def layer_index(token, defines):
    return int(token) if token.isdigit() else defines.get(token, -1)


# ---------------------------------------------------------------- chords

def parse_keycode(code):
    """'LS(LC(F12))' -> ({'shift', 'ctrl'}, 'f12')."""
    mods = set()
    while True:
        m = re.fullmatch(r"([LR][SCAG])\((.*)\)", code)
        if not m:
            break
        mods.add(MOD_FUNCS[m[1]])
        code = m[2]
    if code in MOD_KEYCODES:
        return mods | {MOD_KEYCODES[code]}, ""
    if re.fullmatch(r"N\d", code):
        key = code[1]
    elif re.fullmatch(r"NUMBER_\d", code):
        key = code[-1]
    elif re.fullmatch(r"F\d+|[A-Z]", code):
        key = code.lower()
    else:
        key = KEY_NAMES.get(code, code.lower())
    return mods, key


def chord_text(mods, key):
    parts = [m for m in MOD_ORDER if m in mods]
    return " ".join(parts + ([key] if key else []))


def chord_symbol(mods, key):
    syms = "".join(MOD_SYMBOL[m] for m in MOD_ORDER if m in mods)
    return syms + (key.upper() if len(key) <= 3 else key)


def plain_char(mods, key):
    """What a typed key produces, when it's just a character."""
    if not mods and len(key) == 1:
        return key
    if mods == {"shift"} and key in SHIFTED:
        return SHIFTED[key]
    if mods == {"shift"} and len(key) == 1 and key.isalpha():
        return key.upper()
    return None


# ---------------------------------------------------------------- skhd

BIND_RE = re.compile(r"^\s*([a-z][a-z0-9 +]*?)\s+-\s+(\S+)\s*:\s*(.*)$")


def parse_skhd(path):
    """{(frozenset(mods), key): [binding, ...]} in file order."""
    bindings = {}
    comments = []
    lines = open(path).read().split("\n")
    i = 0
    while i < len(lines):
        line = lines[i]
        lineno = i + 1
        while line.endswith("\\") and i + 1 < len(lines):
            i += 1
            line = line[:-1] + " " + lines[i].strip()
        i += 1
        stripped = line.strip()
        if not stripped:
            comments = []
            continue
        if stripped.startswith("#"):
            comments.append(stripped.lstrip("# ").rstrip())
            continue
        m = BIND_RE.match(line)
        if m:
            mods = set()
            for mod in m[1].split("+"):
                mod = mod.strip()
                mod = {"lshift": "shift", "rshift": "shift", "lcmd": "cmd", "rcmd": "cmd",
                       "lalt": "alt", "ralt": "alt", "lctrl": "ctrl", "rctrl": "ctrl"}.get(mod, mod)
                if mod == "hyper":
                    mods |= {"ctrl", "alt", "shift", "cmd"}
                elif mod == "meh":
                    mods |= {"ctrl", "alt", "shift"}
                else:
                    mods.add(mod)
            note = first_comment(comments)
            bindings.setdefault((frozenset(mods), m[2].lower()), []).append(
                {"lineno": lineno, "line": stripped, "command": m[3].strip(), "comment": note}
            )
        comments = []
    return bindings


def first_comment(comments):
    for c in comments:
        if not c or BIND_RE.match(c) or c.startswith("lineid_") or set(c) <= set("=-"):
            continue
        return c
    return ""


def summarize(command):
    """Short description of an skhd command: (category, value)."""
    c = command
    if m := re.search(r"kitten ([\w-]+)", c):
        return "kitty", m[1].replace("-", " ")
    if m := re.search(r"action (\w+)", c):
        return "kitty", m[1].replace("_", " ")
    if m := re.search(r"500-switchApp\.sh\"?\s+('[^']*'|\"[^\"]*\"|[^\s;]+)", c):
        return "app", m[1].strip("'\"")
    if m := re.search(r"550-skhdSession\.sh\"?\s+\"?[^\"]*/([^/\"]+)\.kitty-session", c):
        return "session", m[1]
    if m := re.search(r"switch_scene\.py\s+(\S*)\s*--no-auth", c):
        return "obs scene", m[1] if m[1] and not m[1].startswith("--") else "(no scene set)"
    if "youtube_members_scene.py" in c:
        return "obs scene", "youtube members"
    if "starting-soon-key" in c:
        return "obs", "leave Starting Soon / be right back"
    if "--toggle-host-hand" in c:
        return "obs", "raise / lower hand"
    if m := re.search(r"555-skhdQatTask\.sh\"?\s*(\S+)?", c):
        return "tasks", m[1].replace(".sh", "") if m[1] else "task menu"
    if m := re.search(r"raycast://extensions/[^/]+/([^/?\"]+)/([^/?\"]+)", c):
        return "raycast", f"{m[1]} {m[2]}" if m[2] != "index" else m[1]
    if "btt://" in c:
        return "btt", "BetterTouchTool trigger"
    if m := re.search(r"SwitchAudioSource -s '([^']+)'", c):
        return "audio", m[1]
    if m := re.search(r'keystroke "([^"]+)" using \{([^}]*)\}', c):
        mods = [x.split()[0].replace("command", "cmd").replace("option", "alt").replace("control", "ctrl")
                for x in m[2].split(",")]
        mods = [x for x in MOD_ORDER if x in mods]
        return "keystroke", " ".join(mods + [m[1]])
    if m := re.search(r"([\w.-]+)\.(?:sh|py)\b", c):
        return "script", re.sub(r"^\d+-(skhd)?", "", m[1])
    return "cmd", c.replace(HOME, "~")[:60]


# ---------------------------------------------------------------- entries

def layer_paths(km):
    """How to reach each layer from the base layer: list of key names."""
    layers, defines, hold_taps = km["layers"], km["defines"], km["hold_taps"]
    paths = {0: []}
    queue = deque([0])
    while queue:
        cur = queue.popleft()
        for pos, cell in enumerate(layers[cur]["bindings"]):
            beh, args = cell[0], cell[1:]
            target, switch = None, False
            if beh in ("mo", "sl") and args:
                target = layer_index(args[0], defines)
            elif beh in ("to", "tog") and args:
                target, switch = layer_index(args[0], defines), True
            elif beh in hold_taps and hold_taps[beh][0] == "mo" and args:
                target = layer_index(args[0], defines)
            if target is None or target in paths or not 0 <= target < len(layers):
                continue
            paths[target] = [] if switch else paths[cur] + [POS[pos]]
            queue.append(target)
    return paths


def describe_kp(code, skhd):
    mods, key = parse_keycode(code)
    entry = {"chord": chord_text(mods, key), "symbol": chord_symbol(mods, key)}
    found = skhd.get((frozenset(mods), SKHD_KEY.get(key, key)))
    if found and key:
        b = found[-1]
        cat, val = summarize(b["command"])
        entry.update(category=cat, value=val, skhd=found)
    elif char := plain_char(mods, key):
        entry.update(category="types", value=char)
    elif note := NOTES.get(entry["chord"]):
        entry.update(category="macos" if "OBS" not in note else "app", value=note)
    elif not key:
        entry.update(category="modifier", value=entry["chord"])
    elif not mods:
        entry.update(category="key", value=key)
    else:
        entry.update(category="not in skhd", value=entry["chord"])
    return entry


def describe(beh, args, km, skhd):
    """One behavior (no hold-tap) -> entry dict."""
    layers = km["layers"]
    if beh == "kp" and args:
        return describe_kp(args[0], skhd)
    if beh in ("mo", "sl", "to", "tog") and args:
        idx = layer_index(args[0], km["defines"])
        name = layers[idx]["name"] if 0 <= idx < len(layers) else args[0]
        verb = {"mo": "hold layer", "sl": "one-shot layer", "to": "switch to layer",
                "tog": "toggle layer"}[beh]
        return {"category": "layer", "value": f"{verb} {name}", "chord": "", "symbol": name,
                "short": f"[{name}]"}
    if beh == "bt":
        return {"category": "bluetooth", "value": " ".join(args).replace("BT_SEL", "profile")
                .replace("BT_CLR", "clear profile"), "chord": "", "symbol": "bt"}
    if beh == "mkp":
        click = {"LCLK": "left click", "RCLK": "right click", "MCLK": "middle click"}
        return {"category": "mouse", "value": click.get(args[0], args[0]) if args else "click",
                "chord": "", "symbol": "mouse"}
    if beh == "bootloader":
        return {"category": "firmware", "value": "bootloader (flash mode)", "chord": "", "symbol": "boot"}
    args = [] if args == ["0"] else args  # hold-taps pass a dummy 0 to macros
    return {"category": "behavior", "value": " ".join([beh] + args), "chord": "", "symbol": beh}


def build_entries(km, skhd):
    paths = layer_paths(km)
    layers, hold_taps = km["layers"], km["hold_taps"]
    entries = []
    for li, layer in enumerate(layers):
        prefix = paths.get(li)
        for pos, cell in enumerate(layer["bindings"]):
            beh, args = cell[0], cell[1:]
            if beh in ("trans", "none"):
                continue
            keys = (prefix or []) + [POS[pos]]
            base = {"layer": li, "pos": pos, "reachable": prefix is not None, "keys": "+".join(keys)}
            if beh in hold_taps and len(args) >= 2:
                hold_beh, tap_beh = hold_taps[beh]
                tap = describe(tap_beh, [args[1]], km, skhd)
                plain = tap.get("category") == "types" and tap["value"].upper() == POS[pos].upper()
                if not (plain and li in (0, 1)):
                    entries.append({**base, **tap, "kind": "tap"})
                entries.append({**base, **describe(hold_beh, [args[0]] if args[0] else [], km, skhd),
                                "kind": "hold"})
            else:
                entry = describe(beh, args, km, skhd)
                plain = entry.get("category") in ("types", "key", "modifier") and li in (0, 1)
                if not plain:
                    entries.append({**base, **entry, "kind": ""})
    for ci, combo in enumerate(km["combos"]):
        beh, args = combo["binding"][0], combo["binding"][1:]
        names = "+".join(POS[p] for p in combo["positions"] if p < len(POS))
        for li in combo["layers"]:
            if not 0 <= li < len(layers):
                continue
            prefix = paths.get(li)
            keys = "+".join((prefix or []) + [names])
            if beh in hold_taps and len(args) >= 2:
                hold_beh, tap_beh = hold_taps[beh]
                parts = [("tap", describe(tap_beh, [args[1]], km, skhd)),
                         ("hold", describe(hold_beh, [args[0]], km, skhd))]
            else:
                parts = [("", describe(beh, args, km, skhd))]
            for kind, d in parts:
                entries.append({"layer": li, "pos": None, "combo": ci, "reachable": prefix is not None,
                                "positions": combo["positions"],
                                "keys": keys, **d, "kind": ("combo " + kind).strip()})
    for i, e in enumerate(entries):
        e["id"] = i
    return entries


def action_text(e):
    if e["category"] == "modifier":
        return f"{e['value']} (modifier)"
    if e["category"] in ("types", "key", "modifier", "layer", "mouse", "bluetooth", "firmware",
                         "behavior", "not in skhd"):
        return e["value"] if e["category"] != "not in skhd" else "not in skhd"
    return f"{e['category']}: {e['value']}"


def short_label(e):
    if "short" in e:
        return e["short"]
    if e["category"] == "not in skhd":
        return e["symbol"]
    if e["category"] == "modifier":
        return e["symbol"]
    return e["value"]


# ---------------------------------------------------------------- output

def load():
    km = parse_keymap(KEYMAP_FILE)
    skhd = parse_skhd(SKHDRC)
    return km, skhd, build_entries(km, skhd)


def list_lines(km, entries, color=True):
    out = []
    for e in entries:
        layer = km["layers"][e["layer"]]["name"]
        keys = e["keys"] + (f" {e['kind']}" if e["kind"] else "")
        chord = e["chord"] if e["category"] not in ("types", "key", "modifier") else ""
        act = action_text(e)
        if e.get("skhd") and len(e["skhd"]) > 1:
            act += "  (DUPLICATE in skhdrc)"
        if color:
            line = (f"{CYAN}{layer:<5}{RESET} {BOLD}{keys:<22}{RESET} "
                    f"{DIM}{chord:<26}{RESET} {act}")
        else:
            line = f"{layer:<5} {keys:<22} {chord:<26} {act}"
        out.append(f"{e['id']}\t{line}")
    return out


def cell_labels(km, entries, li, held=()):
    """{pos: (top, bottom)} for one layer: tap/press on top, hold below."""
    labels = {}
    for e in entries:
        if e["layer"] != li or e["pos"] is None:
            continue
        top, bottom = labels.get(e["pos"], ("", ""))
        if e["kind"] == "hold":
            bottom = short_label(e)
        else:
            top = short_label(e)
        labels[e["pos"]] = (top, bottom)
    # Plain letters skipped from the list still show on the grid.
    for pos, cell in enumerate(km["layers"][li]["bindings"]):
        if pos not in labels:
            labels[pos] = ("" if cell[0] == "trans" else POS[pos], "") if cell[0] in ("trans", "kp") \
                else (POS[pos], "")
        elif not labels[pos][0] and km["layers"][li]["bindings"][pos][0] != "kp":
            labels[pos] = (POS[pos] if li in (0, 1) else "", labels[pos][1])
    for pos, cell in enumerate(km["layers"][li]["bindings"]):
        if cell[0] == "trans" and POS[pos] in held:
            labels[pos] = ("● held", "")
    return labels


def wrap_label(top, bottom, width):
    """Long names with nothing held below them use both lines of the cell."""
    if bottom or len(top) <= width or " " not in top:
        return top, bottom
    words, first = top.split(), ""
    while words and len((first + " " + words[0]).strip()) <= width:
        first = (first + " " + words.pop(0)).strip()
    if not first:
        return top, bottom
    return first, " ".join(words)


def fit(text, width):
    return text[: width - 1] + "…" if len(text) > width else text.center(width)


def draw_grid(km, entries, li, selected, width, held=()):
    cw = max(6, min(14, (width - 15) // 10))
    labels = {p: wrap_label(*lab, cw) for p, lab in cell_labels(km, entries, li, held).items()}

    def row(cells_left, cells_right):
        lines = []
        for part in (0, 1):
            segs = []
            for half in (cells_left, cells_right):
                s = "│"
                for p in half:
                    if p is None:
                        s += " " * cw + " "
                        continue
                    text = fit(labels.get(p, ("", ""))[part], cw)
                    if p in selected:
                        text = REV + text + RESET
                    elif part == 1:
                        text = DIM + text + RESET
                    s += text + "│"
                segs.append(s)
            lines.append(segs[0] + "   " + segs[1])
        return lines

    border = "─" * cw
    top = "┌" + "┬".join([border] * 5) + "┐"
    mid = "├" + "┼".join([border] * 5) + "┤"
    bot = "└" + "┴".join([border] * 5) + "┘"
    out = [top + "   " + top]
    for r in range(3):
        out += row(range(r * 10, r * 10 + 5), range(r * 10 + 5, r * 10 + 10))
        out.append((mid if r < 2 else bot) + "   " + (mid if r < 2 else bot))
    # Thumbs sit under the inner two columns of each half.
    pad = " " * (3 * (cw + 1))
    t_border = "┌" + border + "┬" + border + "┐"
    t_bot = "└" + border + "┴" + border + "┘"
    out.append(pad + t_border + "   " + t_border)
    for part in (0, 1):
        segs = []
        for half in ((30, 31), (32, 33)):
            s = "│"
            for p in half:
                text = fit(labels.get(p, ("", ""))[part], cw)
                if p in selected:
                    text = REV + text + RESET
                elif part == 1:
                    text = DIM + text + RESET
                s += text + "│"
            segs.append(s)
        out.append(pad + segs[0] + "   " + segs[1])
    out.append(pad + t_bot + "   " + t_bot)
    return out


def preview(km, entries, entry_id):
    e = entries[int(entry_id)]
    li = e["layer"]
    layer = km["layers"][li]
    width = int(os.environ.get("FZF_PREVIEW_COLUMNS") or shutil.get_terminal_size().columns)
    out = [f"{CYAN}{BOLD}{layer['name']}{RESET}  {DIM}layer {li} ({layer['node']}){RESET}"]
    selected = e.get("positions") or [e["pos"]]
    held = e["keys"].split("+")[: -1 - (len(e.get("positions") or [0]) - 1)]
    out += draw_grid(km, entries, li, selected, width, held)
    keys = e["keys"] + (f" ({e['kind']})" if e["kind"] else "")
    out.append(f"{BOLD}{keys}{RESET}  →  {YELLOW}{action_text(e)}{RESET}")
    if e["chord"]:
        out.append(f"sends {e['symbol']}   ({e['chord']})")
    for b in e.get("skhd", []):
        if b["comment"]:
            out.append(f"{MAGENTA}# {b['comment']}{RESET}")
        out.append(f"{DIM}skhdrc:{b['lineno']}{RESET} {b['line'].replace(HOME, '~')}")
    if len(e.get("skhd", [])) > 1:
        out.append(f"{YELLOW}This chord is bound more than once in skhdrc; skhd uses one of them.{RESET}")
    if e["category"] == "not in skhd":
        out.append(f"{DIM}Not in skhdrc. Describe it in NOTES at the top of {os.path.basename(__file__)}.{RESET}")
    if not e["reachable"]:
        out.append(f"{DIM}No key on another layer activates this layer.{RESET}")
    combos = [x for x in entries if x["layer"] == li and x["pos"] is None and x["kind"] != "combo hold"]
    if combos:
        out.append(DIM + "combos: " + ", ".join(
            f"{x['keys'].split('+', len(x['keys'].split('+')) - 2)[-1]} {short_label(x)}" for x in combos) + RESET)
    print("\n".join(out))


def main():
    km, skhd, entries = load()
    arg = sys.argv[1] if len(sys.argv) > 1 else "--print"
    if arg == "--list":
        print("\n".join(list_lines(km, entries)))
    elif arg == "--preview" and len(sys.argv) > 2:
        preview(km, entries, sys.argv[2])
    else:
        for line in list_lines(km, entries, color=sys.stdout.isatty()):
            print(line.split("\t", 1)[1])


if __name__ == "__main__":
    main()
