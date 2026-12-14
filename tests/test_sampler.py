import os
import signal
import unittest
from unittest.mock import patch

import taskline as t


class SamplerTest(unittest.TestCase):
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

    def test_quick_does_not_scan_processes(self):
        with patch.object(t.os, "listdir", side_effect=AssertionError):
            self.assertNotIn("rows", t.Sampler(False).sample())

    def test_cpu_share_and_reused_pid(self):
        sampler = t.Sampler(True)
        row = t.process(os.getpid())
        snapshots = [(i, i * 800, i * 600, {}, {}) for i in range(3)]
        with patch.object(t, "counters", side_effect=snapshots), \
                patch.object(t.os, "listdir", return_value=[str(row["pid"])]), \
                patch.object(t, "process", side_effect=[row.copy(), dict(row, ticks=row["ticks"] + 100),
                                                        dict(row, start=row["start"] + 1)]):
            self.assertIsNone(sampler.sample()["cpu"])
            frame = sampler.sample()
            self.assertEqual((frame["cpu"], frame["rows"][0]["cpu"]), (25, 12.5))
            self.assertIsNone(sampler.sample()["rows"][0]["cpu"])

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
