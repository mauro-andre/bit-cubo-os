#!/usr/bin/env python3
"""Bit Cubo OS — system-level tray click toggle.

Left-clicking a StatusNotifierItem should behave uniformly for every app:
- window focused -> close the window (tray apps stay running in background);
- window exists but not focused -> focus it;
- no window -> call the item's Activate method and remember which window it opened.

This helper does not contain any per-app rules. It discovers the tray item on
the session bus, matches it to a niri window through a persisted app_id mapping
and conservative title/app_id heuristics, and learns the mapping on first open.
"""
import json
import os
import re
import subprocess
import sys
import time
from pathlib import Path

HOME = Path(os.environ.get("HOME", "/tmp"))
STATE_DIR = Path(os.environ.get("XDG_STATE_HOME", str(HOME / ".local" / "state"))) / "bit-cubo"
MAP_FILE = STATE_DIR / "tray-windows.json"


def run(cmd, timeout=4):
    try:
        return subprocess.run(cmd, capture_output=True, text=True, timeout=timeout)
    except Exception as exc:  # noqa: BLE001 - helper must never break the click
        return subprocess.CompletedProcess(cmd, 1, "", str(exc))


def gdbus_text(dest, obj, method, *args):
    res = run(["gdbus", "call", "--session", "--dest", dest,
               "--object-path", obj, "--method", method, *map(str, args)])
    return res.stdout.strip() if res.returncode == 0 else ""


def quoted_values(text):
    # gdbus prints GVariant tuples with single-quoted strings.
    return re.findall(r"'((?:[^'\\]|\\.)*)'", text)


def get_item_info(bus, obj):
    props = gdbus_text(bus, obj, "org.freedesktop.DBus.Properties.GetAll",
                       "org.kde.StatusNotifierItem")
    if not props:
        return None
    item_id = ""
    tooltip = ""
    id_match = re.search(r"'Id'\s*:\s*<([^>]*)>", props)
    if id_match:
        vals = quoted_values(id_match.group(1))
        if vals:
            item_id = vals[0]
    tip_match = re.search(r"'ToolTip'\s*:\s*<\((.*?)\)\s*>", props, re.S)
    if tip_match:
        vals = quoted_values(tip_match.group(1))
        if len(vals) >= 3 and vals[2]:
            tooltip = vals[2]
        elif len(vals) >= 4 and vals[3]:
            tooltip = vals[3]
    title_match = re.search(r"'Title'\s*:\s*<([^>]*)>", props)
    title = ""
    if title_match:
        vals = quoted_values(title_match.group(1))
        if vals:
            title = vals[0]
    return {"id": item_id, "tooltip": tooltip or title, "title": title}


def find_tray_item(want_id, want_title):
    items_raw = gdbus_text("org.kde.StatusNotifierWatcher", "/StatusNotifierWatcher",
                           "org.freedesktop.DBus.Properties.Get",
                           "org.kde.StatusNotifierWatcher",
                           "RegisteredStatusNotifierItems")
    entries = quoted_values(items_raw)
    best = None
    for entry in entries:
        if "/" not in entry:
            continue
        bus, path = entry.split("/", 1)
        obj = "/" + path
        info = get_item_info(bus, obj)
        if not info:
            continue
        if info["id"] != want_id:
            continue
        if want_title:
            wt = want_title.lower()
            names = [info["tooltip"].lower(), info["title"].lower()]
            if wt not in names and not any(wt in n or n in wt for n in names if n):
                if best is None:
                    best = (bus, obj, info)
                continue
        return bus, obj, info
    return best


def get_owner_pid(bus):
    out = gdbus_text("org.freedesktop.DBus", "/org/freedesktop/DBus",
                     "org.freedesktop.DBus.GetConnectionUnixProcessID", bus)
    m = re.search(r"uint32\s+(\d+)", out)
    return int(m.group(1)) if m else 0


def niri_windows():
    res = run(["niri", "msg", "--json", "windows"])
    if res.returncode != 0:
        return []
    try:
        data = json.loads(res.stdout)
        return data if isinstance(data, list) else []
    except Exception:
        return []


def norm(text):
    return re.sub(r"[^a-z0-9]+", " ", str(text or "").lower()).strip()


def tokens(text):
    return [t for t in norm(text).split() if len(t) >= 3]


def load_map():
    try:
        data = json.loads(MAP_FILE.read_text())
        return data if isinstance(data, dict) else {}
    except Exception:
        return {}


def save_map(data):
    try:
        STATE_DIR.mkdir(parents=True, exist_ok=True)
        tmp = MAP_FILE.with_suffix(".tmp")
        tmp.write_text(json.dumps(data, indent=2))
        tmp.replace(MAP_FILE)
    except Exception:
        pass


def map_key(item_id, title):
    return f"{item_id}|{(title or '').strip().lower()}"


def pick_window(windows):
    if not windows:
        return None
    focused = [w for w in windows if w.get("is_focused")]
    if focused:
        return focused[0]

    def ts(w):
        f = w.get("focus_timestamp") or {}
        return (f.get("secs", 0) or 0) * 1_000_000_000 + (f.get("nanos", 0) or 0)

    return max(windows, key=ts)


def find_mapped_window(windows, mapped):
    if not mapped:
        return None
    app_id = mapped.get("app_id", "")
    title = mapped.get("title", "")
    matches = [w for w in windows if app_id and w.get("app_id") == app_id]
    if not matches and title:
        matches = [w for w in windows if norm(title) and norm(title) in norm(w.get("title"))]
    return matches


def heuristic_matches(windows, info, owner_pid):
    item_tokens = set(tokens(info.get("id", "")) + tokens(info.get("tooltip", "")) +
                      tokens(info.get("title", "")))
    if not item_tokens:
        return []
    scored = []
    for w in windows:
        wtokens = set(tokens(w.get("app_id", "")) + tokens(w.get("title", "")))
        overlap = item_tokens & wtokens
        if not overlap:
            continue
        score = len(overlap) * 10
        if w.get("is_focused"):
            score += 3
        if owner_pid and int(w.get("pid") or 0) == owner_pid:
            score += 20
        scored.append((score, w))
    if not scored:
        return []
    scored.sort(key=lambda pair: pair[0], reverse=True)
    top = scored[0][0]
    return [w for score, w in scored if score >= max(10, top - 5)]


def niri_action(action, window_id):
    return run(["niri", "msg", "action", action, "--id", str(window_id)]).returncode == 0


def activate_item(bus, obj):
    run(["gdbus", "call", "--session", "--dest", bus, "--object-path", obj,
         "--method", "org.kde.StatusNotifierItem.Activate", "0", "0"])


def main():
    if len(sys.argv) < 2:
        return 2
    want_id = sys.argv[1]
    want_title = sys.argv[2] if len(sys.argv) > 2 else ""
    found = find_tray_item(want_id, want_title)
    if not found:
        return 1
    bus, obj, info = found
    title = info.get("tooltip") or info.get("title") or want_title
    key = map_key(info.get("id", want_id), title)
    windows = niri_windows()

    mapping = load_map()
    mapped = mapping.get(key)
    candidates = find_mapped_window(windows, mapped)

    if not candidates:
        owner_pid = get_owner_pid(bus)
        candidates = heuristic_matches(windows, info, owner_pid)
        if candidates:
            pick = pick_window(candidates)
            mapping[key] = {"app_id": pick.get("app_id", ""), "title": pick.get("title", "")}
            save_map(mapping)

    if candidates:
        window = pick_window(candidates)
        if window:
            wid = window.get("id")
            if window.get("is_focused"):
                niri_action("close-window", wid)
            else:
                niri_action("focus-window", wid)
            return 0

    before = {w.get("id") for w in windows}
    before_focus = next((w.get("id") for w in windows if w.get("is_focused")), None)
    activate_item(bus, obj)
    time.sleep(0.35)
    after = niri_windows()
    new_windows = [w for w in after if w.get("id") not in before]
    changed_focus = [w for w in after if w.get("is_focused") and w.get("id") != before_focus]
    opened = pick_window(new_windows) or pick_window(changed_focus)
    if not opened:
        # Some apps map an existing hidden window without changing focus; retry the lightweight heuristic once.
        opened = pick_window(heuristic_matches(after, info, get_owner_pid(bus)))
    if opened:
        mapping[key] = {"app_id": opened.get("app_id", ""), "title": opened.get("title", "")}
        save_map(mapping)
    return 0


if __name__ == "__main__":
    try:
        sys.exit(main())
    except SystemExit:
        raise
    except Exception:
        sys.exit(0)
