"""Manage only Taskline's exact override, never the binding it shadows."""
import json
import os
from pathlib import Path
import stat
import subprocess
import sys
import tempfile
import time


MARK = b"-- foxems.taskline: Super+Shift+T"
BLOCK = (b"\n" + MARK + b'\no.rebind("SUPER + SHIFT + T", "Taskline", '
         b'"omarchy-shell foxems.taskline open || omarchy-launch-tui btop")\n')


def hypr(*args):
    return subprocess.check_output(["hyprctl", *args], text=True, timeout=4,
                                   stderr=subprocess.DEVNULL).strip()


def binding():
    matches = [entry for entry in json.loads(hypr("-j", "binds"))
               if entry.get("modmask") == 65 and entry.get("key", "").upper() == "T"
               and not entry.get("submap")]
    return matches[0].get("description") if len(matches) == 1 else None


def replace(path, before, after):
    tmp = tempfile.NamedTemporaryFile(dir=path.parent, delete=False)
    try:
        with tmp:
            tmp.write(after)
        if path.is_symlink() or path.read_bytes() != before:
            raise ValueError("bindings changed")
        os.chmod(tmp.name, stat.S_IMODE(path.stat().st_mode) & 0o777)
        os.replace(tmp.name, path)
    finally:
        Path(tmp.name).unlink(missing_ok=True)


def reload_config():
    hypr("reload")
    # Hyprland schedules the config pass on its next event-loop turn.
    time.sleep(0.2)
    if hypr("configerrors"):
        raise ValueError("Hyprland rejected bindings")


def handle(path, action):
    if path.is_symlink() or not path.is_file() or path.stat().st_size > 512 * 1024:
        return "shortcutUnavailable"
    original = path.read_bytes()
    enabled = BLOCK in original
    if original.count(MARK) != int(enabled):
        return "shortcutConflict"
    if not enabled and binding() != "Activity":
        return "shortcutConflict"
    if action == "status" or enabled == (action == "enable"):
        if enabled and binding() != "Taskline":
            return "shortcutShadowed"
        return "on" if enabled else "off"
    if hypr("configerrors"):
        return "shortcutInvalid"

    updated = original.replace(BLOCK, b"", 1) if enabled else original + BLOCK
    backup = path.with_name(f"{path.name}.bak.taskline.{time.time_ns()}")
    with backup.open("xb") as copy:
        os.fchmod(copy.fileno(), 0o600)
        copy.write(original)
    replace(path, original, updated)
    try:
        reload_config()
        if (binding() == "Taskline") == enabled:
            raise ValueError("override inactive")
    except (OSError, ValueError, subprocess.SubprocessError):
        replace(path, updated, original)
        reload_config()
        return "shortcutRollback"
    return "off" if enabled else "on"


if __name__ == "__main__":
    config = Path(os.environ.get("XDG_CONFIG_HOME") or Path.home() / ".config")
    try:
        action = sys.argv[1]
        if action not in ("status", "enable", "disable"):
            raise ValueError("unknown action")
        print(handle(config / "hypr/bindings.lua", action))
    except (OSError, ValueError, subprocess.SubprocessError):
        print("shortcutError")
