"""Render the README gallery offscreen from made-up readings. Never reads this machine's data."""
import os
import shutil
import subprocess
import tempfile
from pathlib import Path

repo = Path(__file__).resolve().parents[1]
shell = Path(os.environ.get("OMARCHY_PATH", "/usr/share/omarchy")) / "shell"
PAGES = ["apps", "cpu", "memory", "gpu", "disk", "network", "battery", "startup", "services", "settings", "quick"]
with tempfile.TemporaryDirectory() as directory:
    work = Path(directory)
    for name in ("Commons", "Ui"):
        shutil.copytree(shell / name, work / name)
    plugin = work / "plugin"
    shutil.copytree(repo / "i18n", plugin / "i18n")
    for pattern in ("*.qml", "*.js"):
        for source in repo.glob(pattern):
            shutil.copy(source, plugin)
    shutil.copy(repo / "tests/Gallery.qml", work / "shell.qml")
    for name in ("taskline.py", "Manager.py"):
        shutil.copy(repo / "tests/sample.py", plugin / name)
    (plugin / "Shortcut.py").write_text('print("off")\n')
    table = plugin / "Processes.qml"
    text = table.read_text()
    live, focused = "Hyprland.toplevels.values", 'Hyprland.focusedMonitor?.activeWorkspace?.name || ""'
    if live not in text or focused not in text:
        raise SystemExit("Update the sample window hook")
    table.write_text(text.replace(live, "sourceFeed.frame?.sampleWindows || []").replace(focused, '"1"'))
    config = Path.home() / ".config/omarchy"
    (work / "omarchy").mkdir()
    if (config / "current").exists():
        (work / "omarchy/current").symlink_to(config / "current")
    (work / "omarchy/language").write_text("en")
    env = dict(os.environ, QT_QPA_PLATFORM="offscreen", QT_QUICK_BACKEND="software", QT_SCALE_FACTOR="2",
               XDG_CONFIG_HOME=directory, XDG_CACHE_HOME=directory, SHOTS=directory)
    for name in ("WAYLAND_DISPLAY", "HYPRLAND_INSTANCE_SIGNATURE"):
        env.pop(name, None)
    result = subprocess.run(["qs", "--no-color", "-p", directory], env=env, timeout=40, text=True,
                            stdout=subprocess.PIPE, stderr=subprocess.STDOUT)
    if "Gallery ready" not in result.stdout or "WARN qml" in result.stdout or "WARN scene" in result.stdout:
        raise SystemExit(result.stdout)
    for page in PAGES:
        target = repo / ("preview.webp" if page == "apps" else f"assets/{page}.webp")
        subprocess.run(["magick", work / f"{page}.png", "-define", "webp:lossless=true", target], check=True)
