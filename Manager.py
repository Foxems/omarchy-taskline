"""One-shot discovery and explicitly confirmed login/service changes."""
import configparser
import hashlib
import json
import os
import re
import stat
import subprocess
import sys
import tempfile
from pathlib import Path


CONFIG = Path(os.environ.get("XDG_CONFIG_HOME") or Path.home() / ".config")
SYSTEM = [Path(p) for p in (os.environ.get("XDG_CONFIG_DIRS") or "/etc/xdg").split(":") if p.startswith("/")]
MARK = "-- Taskline: "
LAUNCH = re.compile(r"""o\.launch_on_start\(\s*(["'])([^"'\\\r\n]+)\1\s*\)\s*;?""")
PROTECTED = ("dbus", "omarchy-shell", "hyprland", "systemd-", "xdg-desktop-portal", "app-gnome\\x2dkeyring",
             "wayland-", "uwsm", "graphical-session", "gnome-keyring", "app-omarchy\\x2dshell")


def systemctl(*args, system=False):
    scope = "--system" if system else "--user"
    return subprocess.check_output(["/usr/bin/systemctl", scope, "--no-pager", "--no-ask-password", *args],
                                   stderr=subprocess.DEVNULL, timeout=6)


def services(startup=False, system=False):
    items = json.loads(systemctl("list-unit-files" if startup else "list-units", "--type=service",
                                 "--all", "--output=json", system=system))
    for item in items:
        unit = item["unit_file" if startup else "unit"]
        if not unit.endswith(".service") or "/" in unit or unit.startswith("-"):
            continue
        state = item["state" if startup else "active"]
        actions = []
        if startup:
            if state not in ("enabled", "disabled") or unit.endswith("@.service"):
                continue
            actions = ["disable" if state == "enabled" else "enable"]
        elif state == "active":
            actions = ["restart", "stop"]
        elif state in ("inactive", "failed") and item["load"] == "loaded":
            actions = ["start"]
        if system or unit.lower().startswith(PROTECTED) or unit.endswith("@autostart.service"):
            actions = []
        yield dict(id=unit, name=item.get("description") or unit.removesuffix(".service"),
                   source=unit, status=state, actions=actions)


def content(path):
    if not path.is_file() or path.stat().st_size > 262144:
        raise ValueError("not a small regular file")
    return path.read_bytes().decode()


def signature(text):
    return hashlib.sha256(text.encode()).hexdigest()


def desktop_entries():
    seen = set()
    for base in [CONFIG, *SYSTEM]:
        for path in sorted((base / "autostart").glob("*.desktop")):
            if path.name in seen:
                continue
            seen.add(path.name)
            try:
                raw = content(path)
                parser = configparser.ConfigParser(interpolation=None, delimiters=("=",), strict=False)
                parser.read_string(raw)
                entry = parser["Desktop Entry"]
                if entry.get("Type") != "Application" or not entry.get("Exec"):
                    continue
                desktops = {d for d in os.environ.get("XDG_CURRENT_DESKTOP", "").split(":") if d} or {"Hyprland"}
                if entry.get("OnlyShowIn") and not desktops.intersection(entry["OnlyShowIn"].split(";")):
                    continue
                if desktops.intersection(entry.get("NotShowIn", "").split(";")):
                    continue
                hidden = entry.getboolean("Hidden", False)
                yield dict(id="xdg:" + path.name, name=entry.get("Name") or path.stem,
                           source=path.name, version=signature(raw), status="disabled" if hidden else "enabled",
                           actions=[] if path.is_symlink() else ["enable" if hidden else "disable"])
            except (OSError, ValueError, KeyError, configparser.Error):
                continue


def hypr_entries():
    path = CONFIG / "hypr/autostart.lua"
    if not path.exists():
        return
    raw = content(path)
    for i, line in enumerate(raw.splitlines()):
        stripped = line.strip()
        disabled = stripped.startswith(MARK)
        match = LAUNCH.fullmatch(stripped.removeprefix(MARK).lstrip())
        if match and match[2].strip():
            yield dict(id=f"hypr:{i}", name=match[2].split()[0], source="Hyprland · autostart.lua:" + str(i + 1),
                       version=signature(raw), status="disabled" if disabled else "enabled",
                       actions=[] if path.is_symlink() else ["enable" if disabled else "disable"])


def change_file(row, enable):
    kind, key = row["id"].split(":", 1)
    if kind == "xdg":
        path = CONFIG / "autostart" / key
        original = next((base / "autostart" / key for base in [CONFIG, *SYSTEM]
                         if (base / "autostart" / key).is_file()), None)
        if not original:
            raise ValueError("entry gone")
        raw = content(original)
        lines = raw.splitlines(keepends=True)
        inside = False
        updated = []
        for line in lines:
            if line.lstrip().startswith("["):
                inside = line.strip() == "[Desktop Entry]"
                if inside:
                    updated.extend([line.rstrip("\r\n") + "\n", "Hidden=" + ("false\n" if enable else "true\n")])
                    continue
            if not (inside and re.match(r"^\s*Hidden\s*=", line, re.I)):
                updated.append(line)
    else:
        path = original = CONFIG / "hypr/autostart.lua"
        raw = content(path)
        updated = raw.splitlines(keepends=True)
        i = int(key)
        line = updated[i]
        updated[i] = line.replace(MARK, "", 1) if enable else MARK + line

    if signature(raw) != row["version"] or path.is_symlink() or original.is_symlink():
        raise ValueError("entry changed")
    path.parent.mkdir(parents=True, exist_ok=True)
    tmp = tempfile.NamedTemporaryFile(dir=path.parent, delete=False)
    try:
        with tmp:
            tmp.write("".join(updated).encode())
        if path == original:
            if path.is_symlink() or content(path) != raw:
                raise ValueError("entry changed")
            os.chmod(tmp.name, stat.S_IMODE(path.stat().st_mode) & 0o777)
            os.replace(tmp.name, path)
        else:
            # Never replace a user override created since discovery.
            os.link(tmp.name, path)
    finally:
        Path(tmp.name).unlink(missing_ok=True)


def load(mode):
    rows = []
    partial = False
    try:
        rows.extend(services(mode == "startup", mode == "system"))
    except (OSError, subprocess.SubprocessError, ValueError, KeyError):
        partial = True
    if mode == "startup":
        rows.extend(desktop_entries())
        try:
            rows.extend(hypr_entries())
        except (OSError, ValueError):
            partial = True
    return dict(rows=sorted(rows, key=lambda r: (not r["id"].startswith(("xdg:", "hypr:")), r["name"].casefold())), partial=partial)


def handle(mode, request):
    data = load(mode)
    if not request:
        return data
    row = next((r for r in data["rows"] if r["id"] == request.get("id")), None)
    action = request.get("action")
    if not row or action not in row["actions"] or row.get("version") != request.get("version"):
        return dict(data, message="changed")
    if row.get("version"):
        change_file(row, action == "enable")
    else:
        systemctl(action, "--", row["id"])
    return dict(load(mode), message="saved" if mode == "startup" else "serviceDone")


def respond(mode, request):
    try:
        return handle(mode, request)
    except subprocess.TimeoutExpired:
        message = "serviceSlow"
    except subprocess.CalledProcessError:
        message = "serviceFailed"
    except (OSError, ValueError, IndexError):
        message = "manageError"
    # The change may have partly applied, so report the state it left behind.
    return dict(load(mode), message=message)


if __name__ == "__main__":
    print(json.dumps(respond(sys.argv[1], json.loads(sys.argv[2]))))
