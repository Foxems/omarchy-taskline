import json
import os
from pathlib import Path
import shutil
import subprocess
import tempfile


repo = Path(__file__).resolve().parents[1]
version = json.loads((repo / "manifest.json").read_text())["version"]
if f'Taskline {version}"' not in (repo / "Options.qml").read_text():
    raise SystemExit("Settings version must match manifest.json")
shell = Path(os.environ.get("OMARCHY_PATH", "/usr/share/omarchy")) / "shell"
with tempfile.TemporaryDirectory() as directory:
    work = Path(directory)
    for name in ("Commons", "Ui"):
        shutil.copytree(shell / name, work / name)
    shutil.copytree(repo / "i18n", work / "plugin/i18n")
    for pattern in ("*.qml", "*.js", "*.py"):
        for source in repo.glob(pattern):
            shutil.copy(source, work / "plugin")
    shutil.copy(repo / "tests/Smoke.qml", work / "shell.qml")
    (work / "autostart").mkdir()
    (work / "autostart/taskline-test.desktop").write_text("[Desktop Entry]\nType=Application\nName=Sample\nExec=true\n")
    env = dict(os.environ, QT_QPA_PLATFORM="offscreen", QT_QUICK_BACKEND="software",
               XDG_CONFIG_HOME=directory, XDG_CACHE_HOME=directory)
    env.pop("WAYLAND_DISPLAY", None)
    if os.getenv("TEST_LANGUAGE"):
        (work / "omarchy").mkdir()
        (work / "omarchy/language").write_text(os.environ["TEST_LANGUAGE"])
    result = subprocess.run(["qs", "--no-color", "-p", directory], env=env, timeout=10,
                            text=True, stdout=subprocess.PIPE, stderr=subprocess.STDOUT)
    if (result.returncode or "Taskline smoke passed" not in result.stdout
            or "WARN qml" in result.stdout or "WARN scene" in result.stdout):
        raise SystemExit(result.stdout)
    settings = (work / "foxems.taskline.ini").read_text()
    if "icons=false" not in settings or 'order="threads,cpu' not in settings or "labels=" in settings:
        raise SystemExit("Expected only user preferences to persist")
    print("Taskline smoke passed")
