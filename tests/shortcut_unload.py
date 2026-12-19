"""Standalone offscreen regression verifying shortcut rollback survives QML unload."""
import json
import os
import shutil
import subprocess
import tempfile
import time
from pathlib import Path

REPO = Path(__file__).resolve().parents[1]
SHELL = Path(os.environ.get("OMARCHY_PATH", "/usr/share/omarchy")) / "shell"


def main():
    original = b"-- user binding\n"
    with tempfile.TemporaryDirectory() as directory:
        work = Path(directory)
        for name in ("Commons", "Ui"):
            shutil.copytree(SHELL / name, work / name)
        plugin = work / "plugin"
        shutil.copytree(REPO / "i18n", plugin / "i18n")
        for name in ("Control.qml", "Label.qml", "Options.qml", "Preferences.qml", "Shortcut.py"):
            shutil.copy(REPO / name, plugin / name)
        bindings = work / "hypr/bindings.lua"
        state = work / "state"
        fake = work / "hyprctl"
        bindings.parent.mkdir()
        bindings.write_bytes(original)
        state.mkdir()
        fake.write_text(f"""#!/usr/bin/env python3
import json
import pathlib
import sys
import time

state = pathlib.Path({str(state)!r})
bindings = pathlib.Path({str(bindings)!r})
args = sys.argv[1:]
if args == ["-j", "binds"]:
    desc = "Taskline" if b"foxems.taskline" in bindings.read_bytes() else "Activity"
    print(json.dumps([{{"modmask": 65, "key": "T", "description": desc}}]))
elif args == ["reload"]:
    if not (state / "reload1-started").exists():
        (state / "reload1-started").write_text("1")
        deadline = time.monotonic() + 3
        while not (state / "release-reload1").exists() and time.monotonic() < deadline:
            time.sleep(0.02)
        (state / "reload1-finished").write_text("1")
    else:
        (state / "reload2-finished").write_text("1")
elif args == ["configerrors"]:
    if (state / "reload2-finished").exists():
        (state / "done").touch()
    elif (state / "reload1-finished").exists():
        print("simulated config error")
else:
    sys.exit(1)
""")
        fake.chmod(0o700)
        (work / "shell.qml").write_text(f"""
import QtQuick
import Quickshell
import Quickshell.Io
import qs.Commons
import "plugin" as Plugin
ShellRoot {{
  Translations {{ id: catalog; directory: Qt.resolvedUrl("plugin/i18n") }}
  Plugin.Preferences {{ id: prefs }}
  Loader {{ id: loader; active: true; sourceComponent: Plugin.Options {{ prefs: prefs; strings: catalog }} }}
  FileView {{ id: reloadStarted; path: {json.dumps(str(state / "reload1-started"))} }}
  function find(item, pred) {{
    if (pred(item)) return item
    for (const c of item.children) {{ const h = find(c, pred); if (h) return h }}
    return null
  }}
  Timer {{
    interval: 30; running: true; repeat: true
    property bool triggered: false
    onTriggered: {{
      const opts = loader.item
      if (!opts) return
      if (!triggered && opts.shortcutState === "off") {{
        triggered = true
        find(opts, i => i.objectName === "tasklineShortcut").toggled()
      }} else if (triggered) {{
        reloadStarted.reload()
        if (reloadStarted.text().trim() === "1") {{
          loader.active = false; console.log("unloaded mid-reload"); Qt.quit()
        }}
      }}
    }}
  }}
}}
""")
        env = dict(os.environ, QT_QPA_PLATFORM="offscreen", QT_QUICK_BACKEND="software",
                   PATH=str(work) + os.pathsep + os.environ["PATH"],
                   XDG_CONFIG_HOME=str(work), XDG_CACHE_HOME=str(work))
        env.pop("WAYLAND_DISPLAY", None)
        res = subprocess.run(["qs", "--no-color", "-p", str(work)], env=env, timeout=10,
                             text=True, stdout=subprocess.PIPE, stderr=subprocess.STDOUT)
        assert res.returncode == 0, res.stdout
        assert "unloaded mid-reload" in res.stdout, res.stdout
        assert not (state / "reload1-finished").exists(), "unload happened after first reload finished"
        (state / "release-reload1").touch()
        deadline = time.monotonic() + 5
        while not (state / "done").exists() and time.monotonic() < deadline:
            time.sleep(0.05)
        assert (state / "done").exists(), "detached worker did not finish rollback"
        assert bindings.read_bytes() == original
        leftovers = [p.name for p in bindings.parent.iterdir()
                     if p.name != "bindings.lua" and not p.name.startswith("bindings.lua.bak.taskline.")]
        assert leftovers == [], leftovers


if __name__ == "__main__":
    main()
