import os
import signal
import unittest
from unittest.mock import patch

import taskline as t


class SamplerTest(unittest.TestCase):
    def test_optional_command_line(self):
        sampler = t.Sampler(True)
        with patch.object(t.os, "listdir", return_value=[str(os.getpid())]), \
                patch.object(t, "command_line", return_value="demo --test") as command:
            row = sampler.sample()["rows"][0]
            command.assert_not_called()
            self.assertEqual(row["nice"], os.getpriority(os.PRIO_PROCESS, 0))
            self.assertEqual(row["parent"], os.getppid())
            self.assertEqual(sampler.sample(columns=["command"])["rows"][0]["command"], "demo --test")
        with patch("builtins.open", side_effect=PermissionError):
            self.assertIsNone(t.command_line(1))
        with patch("builtins.open", unittest.mock.mock_open(read_data=b"demo\0--flag\0a\nb\0")):
            self.assertEqual(t.command_line(1), "demo --flag a?b")

    def test_comm_is_not_a_column(self):
        raw = b"234 (<b>) \nx) S 12 0 0 0 0 0 0 0 0 0 20 4 0 0 0 0 7 0 321 0 44"
        row = t.parse_stat(raw)
        self.assertEqual(row["name"], "<b>) ?x")
        self.assertEqual((row["ticks"], row["threads"], row["start"], row["rss"]),
                         (24, 7, 321, 44 * t.PAGE))

    def test_rates_ignore_hotplug_and_reset(self):
        before = {"a": (300, 100), "b": (900, 100)}
        after = {"a": (200, 104), "c": (900, 100)}
        self.assertEqual(t.rates(after, before, 2), [0, 2])
        self.assertEqual(t.rates(after, {}, 1), [None, None])

    def test_only_process_page_scans_pids(self):
        with patch.object(t, "process", side_effect=AssertionError):
            self.assertNotIn("rows", t.Sampler(False).sample())
            sampler = t.Sampler(True)
            for page in ("cpu", "disk", "network", "gpu", "memory"):
                self.assertNotIn("rows", sampler.sample(page))

    def test_thread_utilization_excludes_guest_and_io_wait(self):
        now = t.cpu_times(b"cpu7 20 5 5 60 10 0 0 0 10 1")
        self.assertEqual(t.utilization(now, (0, 0)), 30)
        self.assertIsNone(t.utilization(now, None))
        self.assertIsNone(t.utilization(now, now))

    def test_storage_reports_interval_rates_not_lifetime_counters(self):
        stats = t.drive("test", (400, 200, 600, 24, 110), (200, 100, 100, 20, 100), 2)
        self.assertEqual((stats["read"], stats["write"], stats["busy"]), (100, 50, 25))
        self.assertEqual((stats["iops"], stats["latency"]), (2, 2.5))

    def test_do_not_poll_a_sleeping_gpu(self):
        gpu = t.GPU.__new__(t.GPU)
        gpu.device, gpu.info = "/test", {"id": "card5"}
        with patch.object(t, "text", return_value="suspended"), patch.object(t, "number", side_effect=AssertionError):
            self.assertEqual(gpu.sample(True), {"id": "card5", "asleep": True})

    def test_cpu_share_and_reused_pid(self):
        sampler = t.Sampler(True)
        row = t.process(os.getpid())
        snapshots = [(i, i * 800, i * 600, {}, {}, {}) for i in range(3)]
        with patch.object(t, "counters", side_effect=snapshots), \
                patch.object(t.os, "listdir", return_value=[str(row["pid"])]), \
                patch.object(t, "process", side_effect=[row.copy(), dict(row, ticks=row["ticks"] + 100),
                                                        dict(row, start=row["start"] + 1)]):
            self.assertIsNone(sampler.sample()["cpu"])
            frame = sampler.sample()
            self.assertEqual((frame["cpu"], frame["rows"][0]["cpu"]), (25, 12.5))
            self.assertIsNone(sampler.sample()["rows"][0]["cpu"])

    def test_session_processes_are_read_only(self):
        row = dict(pid=987654, state="S", start=42, uid=t.UID)
        self.assertTrue(t.allowed(dict(row, name="firefox")))
        for name in ("Hyprland", "start-hyprland", "(sd-pam)", "uwsm", "dbus-broker", "dbus-broker-launch"):
            with self.subTest(name=name):
                self.assertFalse(t.allowed(dict(row, name=name[:15])))

    def test_signals_are_pinned_and_rechecked(self):
        row = dict(pid=987654, name="test", state="S", start=42, uid=t.UID)
        request = dict(row, action="end")
        previous = {row["pid"]: row}
        with patch.object(t.os, "pidfd_open", return_value=77) as pin, \
                patch.object(t.os, "close") as close, \
                patch.object(t.signal, "pidfd_send_signal") as send, \
                patch.object(t, "process") as current:
            self.assertEqual(t.send_action(dict(request, name="other"), previous), "gone")
            pin.assert_not_called()
            current.return_value = dict(row, start=43)
            self.assertEqual(t.send_action(request, previous), "gone")
            close.assert_called_once_with(77)
            current.return_value = dict(row, uid=t.UID + 1)
            self.assertEqual(t.send_action(request, previous), "denied")
            send.assert_not_called()
            current.return_value = row
            self.assertEqual(t.send_action(request, previous), "sent")
            send.assert_called_once_with(77, signal.SIGTERM)
            self.assertEqual(t.send_action(dict(request, action="force"), previous), "sent")
            send.assert_called_with(77, signal.SIGKILL)
