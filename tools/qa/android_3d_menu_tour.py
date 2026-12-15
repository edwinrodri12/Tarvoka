"""Reuse the exact native safe-menu primitives for an independent 3D QA tour.

No old 2D acceptance receipt is manufactured. This module only verifies
sampled menu routes, scrolls, save isolation and touch geometry; it does
not certify dialogs, all menu interactions, the 3D map or physical phones.
"""
from pathlib import Path
import re

from PIL import Image, ImageChops
import admit_3d_api36_runtime as admission

need = admission.need
ROUTES = (("home", "story", "story"), ("story", "back", "home"),
          ("home", "skirmish", "skirmish"), ("skirmish", "factions", "factions"),
          ("factions", "back", "skirmish"), ("skirmish", "back", "home"),
          ("home", "arsenal", "arsenal"), ("arsenal", "back", "home"),
          ("home", "saves", "saves"), ("saves", "back", "home"),
          ("home", "settings", "settings"), ("settings", "back", "home"),
          ("home", "credits", "credits"), ("credits", "back", "home"))
ROOT_FILES = {"routes.json", "ready-focus.json", "ready.log", "slots-before.json", "slots-after.json"}
ACTION_FILES = {"before-focus.json", "dispatch-focus.json", "after-focus.json", "before.log",
                "dispatch.log", "after.log", "before.png", "after.png", "action.json"}
MAX_ACTIONS = len(ROUTES)*5+6
FAIL = re.compile(r"SCRIPT ERROR:|Parse Error:|Assertion failed|FATAL EXCEPTION")


def read_json(path):
    return admission.unique_json(path.read_bytes())


def inventory(folder):
    """Exact bounded relative file roster, including screenshots, no symlinks."""
    need(folder.is_dir() and not folder.is_symlink(), "Missing menu evidence")
    m = read_json(folder / "routes.json")
    need(set(m) == {"actions", "route_taps", "pid"} and type(m["actions"]) is int
         and len(ROUTES) <= m["actions"] <= MAX_ACTIONS and m["route_taps"] == len(ROUTES)
         and isinstance(m["pid"], str) and re.fullmatch(r"[1-9][0-9]*", m["pid"]), "Wrong menu route manifest")
    dirs = {f"{i:02d}" for i in range(m["actions"])}
    need({p.name for p in folder.iterdir()} == ROOT_FILES | dirs, "Unexpected menu inventory")
    paths = [folder / n for n in ROOT_FILES]
    for name in dirs:
        d = folder / name
        need(d.is_dir() and not d.is_symlink() and {p.name for p in d.iterdir()} == ACTION_FILES,
             "Unexpected menu action inventory: " + name)
        paths.extend(d / n for n in ACTION_FILES)
    need(all(p.is_file() and not p.is_symlink() and 0 < p.stat().st_size <= 32*1024*1024 for p in paths),
         "Unsafe or empty menu evidence file")
    need(sum(p.stat().st_size for p in paths) <= 512*1024*1024, "Menu evidence too large")
    return m, {p.relative_to(folder).as_posix(): admission.file_sha(p) for p in paths}


def collect(root, pid, component, legacy):
    """Call unchanged, pinned menu runner, bind raw evidence to new receipt."""
    _, menu, _, _, _, _, _ = legacy
    need(tuple(menu.ROUTES) == ROUTES, "Pinned menu route changed")
    menu.run_routes(Path(root), pid, component)
    manifest, hashes = inventory(Path(root) / "safe-menu")
    need(manifest["pid"] == pid, "Menu process identity changed")
    return hashes


def replay(root, receipt, legacy, *, required=False):
    root = Path(root)
    folder = root / "safe-menu"
    if "menu_tour_sha256" not in receipt and not folder.exists():
        need(not required, "Missing required safe menu tour")
        return None
    qa, menu, phase, back, nav, _, focus = legacy
    need(tuple(menu.ROUTES) == ROUTES, "Pinned menu route changed")
    manifest, hashes = inventory(folder)
    need(hashes == receipt.get("menu_tour_sha256"), "Unbound or modified menu tour")
    pid = receipt["original_pid"]
    need(pid != receipt["cold_pid"] and manifest["pid"] == pid, "Wrong menu PID")
    component = (root / "launcher.txt").read_text().strip()
    need(component.startswith(qa.PKG + "/"), "Wrong menu launcher")
    sb, sa = (read_json(folder / name) for name in ("slots-before.json", "slots-after.json"))
    menu.validate_slots(sb); menu.validate_slots(sa)
    need(sb == sa, "Menu navigation changed saved data or preferences")
    # Initial pending-order trial is a clean install. Do not accept an
    # already committed match as the state before menu traversal.
    need(not any(k.startswith((qa.AUTO, qa.MANUAL)) for k in sb), "Unexpected saved match before menu tour")
    def focus_at(path):
        f = read_json(path)
        focus.validate(f, pid, qa.PKG)
        back.require_foreground(f, component)
        return f
    def history(log):
        return [line for line in log.splitlines() if phase.NATIVE.fullmatch(line) or menu.MENU.fullmatch(line)]
    terminal_log = (root / "final-logcat.txt").read_text()
    need(not FAIL.search(terminal_log), "Runtime error in terminal menu evidence")
    terminal = {}
    for line in history(terminal_log):
        match = phase.NATIVE.fullmatch(line) or menu.MENU.fullmatch(line)
        terminal.setdefault(match.group(1), []).append(line)
    need(set(terminal) == {pid, receipt["cold_pid"]}, "Unexpected terminal menu history PID")
    def prefix(log):
        need(not FAIL.search(log), "Runtime error in menu action")
        seq = history(log)
        need(seq and seq == terminal[pid][:len(seq)], "Menu history is not a same-PID terminal prefix")
        return seq
    ready = (folder / "ready.log").read_text()
    row = menu.latest(ready, pid)
    need(row["screen"] == "home", "Initial menu is not home")
    menu.geometry(row, focus_at(folder / "ready-focus.json")["windows"])
    previous = prefix(ready)
    route = scrolls = resets = 0
    visited = {"home"}
    minimum = 1080
    end = row
    for i in range(manifest["actions"]):
        d = folder / f"{i:02d}"
        f1, fd, f2 = [focus_at(d / (n + "-focus.json")) for n in ("before", "dispatch", "after")]
        bars = nav.bars(f1["windows"])
        need(bars == nav.bars(fd["windows"]) == nav.bars(f2["windows"]), "Navigation changed during menu action")
        before, sent, after = [(d / (n + ".log")).read_text() for n in ("before", "dispatch", "after")]
        row, sent_row, end = [menu.latest(log, pid) for log in (before, sent, after)]
        need(row == sent_row and row != end, "Menu geometry stale or changed before dispatch")
        b, s, a = map(prefix, (before, sent, after))
        need(b[:len(previous)] == previous and s[:len(b)] == b and a[:len(s)] == s,
             "Menu history went backwards")
        previous = a
        if route < len(ROUTES):
            screen, target, destination = ROUTES[route]
            need(row["screen"] == screen, "Wrong menu origin")
            action = menu.next_action(row, f1["windows"], target)
            again = menu.next_action(sent_row, fd["windows"], target)
            if action["kind"] == "tap":
                route += 1; scrolls = 0
            else:
                scrolls += 1
                need(scrolls <= 4, "Too many clipped-target scrolls")
        else:
            screen = destination = "home"; target = "reset"
            need(row["screen"] == "home", "Reset outside home")
            action = menu.reset_action(row, f1["windows"])
            again = menu.reset_action(sent_row, fd["windows"])
            resets += 1
            need(resets <= 6, "Too many scroll resets")
        expected = destination if action["kind"] == "tap" else screen
        need(action["kind"] in ("tap", "scroll") and action == again and end["screen"] == expected,
             "Wrong menu action or destination")
        need(read_json(d / "action.json") == {"screen": screen, "target": target, "destination": expected, **action},
             "Menu input differs from actual geometry")
        menu.geometry(end, f2["windows"])
        visited.add(end["screen"])
        p = action["points"]
        for point in ([p] if action["kind"] == "tap" else [p[:2], p[2:4]]):
            for f in (f1, fd, f2):
                bar = nav.check(f["windows"], {"physical": point})["navigationBars"]["rect"]
                minimum = min(minimum, bar[1] - point[1])
        # Compare decoded pixels inside the app, not animated system bars.
        with Image.open(d / "before.png") as first, Image.open(d / "after.png") as second:
            need(first.format == second.format == "PNG" and first.size == second.size == (2280, 1080),
                 "Invalid menu raster")
            box = (0, 0, 2280, bars["navigationBars"]["rect"][1])
            first, second = first.convert("RGB").crop(box), second.convert("RGB").crop(box)
            need(all(any(lo != hi for lo, hi in im.getextrema()) for im in (first, second)), "Uniform menu capture")
            need(ImageChops.difference(first, second).getbbox() is not None, "No menu visual change")
    need(route == len(ROUTES) and end["screen"] == "home" and end["scroll_y"] == 0,
         "Menu tour or reset incomplete")
    # Join the tour to the real 3D pending-order trial, not a fabricated
    # legacy PASS. That trial independently replays the two Continue taps.
    entry = (root / "home-final-dispatch-layout.log").read_text()
    entry_history = prefix(entry)
    need(entry_history[:len(previous)] == previous, "Battle entry predates menu tour")
    entry_row = menu.latest(entry, pid)
    need(entry_row["screen"] == "home" and entry_row["scroll_y"] == 0, "Home not reset at battle entry")
    entry_focus = focus_at(root / "focus-home-dispatch.json")
    target = menu.geometry(entry_row, entry_focus["windows"])["continue"]
    entry_action = read_json(root / "home-tap.json")
    need(entry_action["pid"] == pid and entry_action["name"] == "home" and not target["disabled"], "Wrong battle entry")
    x, y = entry_action["physical"]
    left, top, right, bottom = target["hit"]
    need(left <= x < right and top <= y < bottom, "Battle entry misses Continue")
    return {"status": "SAMPLED_MENU_TOUR_REPLAY_ONLY", "route_taps": route, "screens": sorted(visited),
            "scroll_actions": manifest["actions"] - route, "unchanged_slots": True,
            "verified_focus_phases": 1 + 3*manifest["actions"], "minimum_action_margin_px": minimum,
            "terminal_log_prefixes_verified": True, "bound_to_battle_entry": True,
            "native_dialogs_certified": False, "continuous_ui_certified": False,
            "physical_device_approved": False, "production_approved": False}
