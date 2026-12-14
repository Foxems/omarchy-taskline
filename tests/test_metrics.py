import tempfile
import unittest
from pathlib import Path
from unittest.mock import patch

import Metrics


class MetricsTest(unittest.TestCase):
    def test_tcp_only_counts_surviving_owned_connections(self):
        row = {"mine": True, "start": 12}
        data = b"ESTAB users:((app,pid=7,fd=8)) sk:ca bytes_received:80 bytes_acked:70\n"
        with patch.object(Metrics.subprocess, "check_output", return_value=data):
            Metrics.network({7: row}, {(7, 11, b"ca"): (10, 30)}, 2)
            self.assertNotIn("rx", row)
            Metrics.network({7: row}, {(7, 12, b"ca"): (10, 30)}, 2)
            self.assertEqual((row["rx"], row["tx"]), (35, 20))

    def test_duplicate_drm_descriptors(self):
        info = "drm-client-id: 4\ndrm-resident-vram: 2 MiB\ndrm-engine-gfx: 1000000000 ns\n"
        row = {"mine": True, "pid": 7}
        with patch.object(Metrics.os, "listdir", return_value=["1", "2"]), \
                patch.object(Metrics.os, "readlink", return_value="/dev/dri/card0"), \
                patch.object(Path, "read_text", return_value=info):
            Metrics.graphics({7: row}, {(None, "4"): {"drm-engine-gfx": 500000000}}, 2)
            self.assertEqual((row["gpu"], row["vram"]), (25, 2097152))

    def test_battery_units_and_peripherals(self):
        with tempfile.TemporaryDirectory() as directory:
            path = Path(directory) / "BAT0"
            path.mkdir()
            data = ("TYPE=Battery\nSTATUS=Discharging\nENERGY_NOW=30000000\nPOWER_NOW=10000000\n"
                    "ENERGY_FULL=40000000\nENERGY_FULL_DESIGN=50000000\n")
            (path / "uevent").write_text(data)
            battery, = Metrics.batteries(path.parent)
            self.assertEqual((battery["health"], battery["remaining"], battery["watts"]), (80, 10800, 10))
            (path / "uevent").write_text(data + "SCOPE=Device\n")
            self.assertEqual(Metrics.batteries(path.parent), [])
