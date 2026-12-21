import os
import subprocess
import tempfile
import unittest
from pathlib import Path
from unittest.mock import patch

import Manager as m


class ManagerTest(unittest.TestCase):
    def setUp(self):
        directory = tempfile.TemporaryDirectory()
        self.addCleanup(directory.cleanup)
        self.user = Path(directory.name) / "user"
        self.system = Path(directory.name) / "system"
        self.enterContext(patch.object(m, "CONFIG", self.user))
        self.enterContext(patch.object(m, "SYSTEM", [self.system]))
        self.ctl = self.enterContext(patch.object(m, "systemctl", return_value=b"[]"))

    def test_xdg_override_does_not_modify_vendor_or_secondary_sections(self):
        path = self.system / "autostart/demo.desktop"
        path.parent.mkdir(parents=True)
        data = "[Desktop Entry]\nType=Application\nExec=demo\nName=Demo\n[Desktop Action A]\nHidden=true\n"
        path.write_text(data)
        row, = m.load("startup")["rows"]
        off, = m.handle("startup", dict(row, action="disable"))["rows"]
        self.assertEqual(off["status"], "disabled")
        on, = m.handle("startup", dict(off, action="enable"))["rows"]
        self.assertEqual(on["status"], "enabled")
        self.assertEqual(path.read_text(), data)
        self.assertIn("[Desktop Action A]\nHidden=true", (self.user / "autostart/demo.desktop").read_text())

    def test_hypr_roundtrip_and_stale_confirmation(self):
        path = self.user / "hypr/autostart.lua"
        path.parent.mkdir(parents=True)
        data = '-- something\n  o.launch_on_start("demo --quiet")\nlocal custom = true\n'
        path.write_text(data)
        row, = m.load("startup")["rows"]
        off, = m.handle("startup", dict(row, action="disable"))["rows"]
        self.assertEqual(off["status"], "disabled")
        m.handle("startup", dict(off, action="enable"))
        self.assertEqual(path.read_text(), data)
        path.write_text(data + "-- new\n")
        self.assertEqual(m.handle("startup", dict(row, action="disable"))["message"], "changed")
        self.assertEqual(path.read_text(), data + "-- new\n")

    def test_service_scope_and_eligible_actions_are_rechecked(self):
        self.ctl.return_value = b'[{"unit":"demo.service","active":"active","load":"loaded"}]'
        request = dict(id="demo.service", action="stop")
        self.assertEqual(m.handle("system", request)["message"], "changed")
        self.assertEqual(m.handle("services", dict(request, action="enable"))["message"], "changed")
        self.assertFalse(any(c.args[0] in ("stop", "enable") for c in self.ctl.call_args_list))
        m.handle("services", request)
        self.ctl.assert_any_call("stop", "--", "demo.service")

    def test_failed_action_still_reports_the_current_list(self):
        listing = b'[{"unit":"demo.service","active":"failed","load":"loaded"}]'
        for error, message in ((subprocess.CalledProcessError(1, "systemctl"), "serviceFailed"),
                               (subprocess.TimeoutExpired("systemctl", 6), "serviceSlow")):
            with self.subTest(message=message):
                def run(verb, *args, **kwargs):
                    if verb == "start":
                        raise error
                    return listing
                self.ctl.side_effect = run
                result = m.respond("services", dict(id="demo.service", action="start"))
                self.assertEqual(result["message"], message)
                self.assertEqual([row["id"] for row in result["rows"]], ["demo.service"])

    def test_empty_xdg_current_desktop_segments_are_ignored(self):
        autostart = self.system / "autostart"
        autostart.mkdir(parents=True)
        entries = {
            "plain.desktop": "[Desktop Entry]\nType=Application\nExec=plain\nName=Plain\n",
            "hypr.desktop": "[Desktop Entry]\nType=Application\nExec=hypr\nName=Hypr\nOnlyShowIn=Hyprland;\n",
            "noxfce.desktop": "[Desktop Entry]\nType=Application\nExec=noxfce\nName=NoXfce\nNotShowIn=XFCE;\n",
            "nohypr.desktop": "[Desktop Entry]\nType=Application\nExec=nohypr\nName=NoHypr\nNotShowIn=Hyprland;\n",
            "kde.desktop": "[Desktop Entry]\nType=Application\nExec=kde\nName=Kde\nOnlyShowIn=KDE;\nNotShowIn=XFCE\n",
        }
        for name, text in entries.items():
            (autostart / name).write_text(text)

        for value in (":Hyprland:", "Hyprland::GNOME", ":"):
            with self.subTest(XDG_CURRENT_DESKTOP=value):
                with patch.dict(os.environ, {"XDG_CURRENT_DESKTOP": value}):
                    ids = {row["id"] for row in m.load("startup")["rows"]}
                self.assertEqual(ids, {"xdg:plain.desktop", "xdg:hypr.desktop", "xdg:noxfce.desktop"})

    def test_temp_file_is_cleaned_when_write_or_close_fails(self):
        path = self.user / "hypr/autostart.lua"
        path.parent.mkdir(parents=True)
        data = 'o.launch_on_start("demo")\n'
        path.write_text(data)
        row, = m.load("startup")["rows"]
        real_ntf = tempfile.NamedTemporaryFile

        for stage in ("write", "close"):
            with self.subTest(stage=stage):
                def failing_ntf(*args, **kwargs):
                    real = real_ntf(*args, **kwargs)

                    class Wrapper:
                        name = real.name

                        def __enter__(self):
                            real.__enter__()
                            return self

                        def write(self, payload):
                            if stage == "write":
                                raise OSError("write failed")
                            return real.write(payload)

                        def __exit__(self, exc_type, exc, tb):
                            real.__exit__(exc_type, exc, tb)
                            if stage == "close":
                                raise OSError("close failed")

                    return Wrapper()

                with patch.object(m.tempfile, "NamedTemporaryFile", side_effect=failing_ntf):
                    with self.assertRaises(OSError):
                        m.handle("startup", dict(row, action="disable"))
                self.assertEqual(list(path.parent.iterdir()), [path])
                self.assertEqual(path.read_text(), data)
