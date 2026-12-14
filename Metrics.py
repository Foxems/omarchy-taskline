"""Optional counters. Never substitute system totals for unavailable task data."""
import os
import re
import subprocess
from pathlib import Path


def tcp_counters(lines):
    for line in lines:
        owners = set(re.findall(rb"\bpid=(\d+)", line))
        cookie = re.search(rb"\bsk:([0-9a-f]+)", line)
        if len(owners) != 1 or not cookie:
            continue
        counts = dict(re.findall(rb"\b(bytes_received|bytes_acked):(\d+)", line))
        if counts:
            yield int(owners.pop()), cookie[1], int(counts.get(b"bytes_received", 0)), int(counts.get(b"bytes_acked", 0))


def network(rows, previous, elapsed):
    try:
        data = subprocess.check_output(["/usr/bin/ss", "-tHinepO"], stderr=subprocess.DEVNULL, timeout=1)
    except (OSError, subprocess.SubprocessError):
        return None
    current = {}
    for pid, cookie, rx, tx in tcp_counters(data.splitlines()):
        row = rows.get(pid)
        if not row or not row["mine"]:
            continue
        key = (pid, row["start"], cookie)
        current[key] = rx, tx
        if elapsed > 0 and key in previous:
            for index, field in enumerate(("rx", "tx")):
                delta = current[key][index] - previous[key][index]
                row[field] = row.get(field, 0) + round(max(0, delta) / elapsed)
    return current


def drm_client(info):
    fields = dict(re.findall(r"^(drm-[\w-]+):\s*([^\n]+)", info, re.M))
    if "drm-client-id" not in fields:
        return None
    key = (fields.get("drm-pdev", fields.get("drm-driver")), fields["drm-client-id"])
    engines = {k: int(v.split()[0]) for k, v in fields.items()
               if k.startswith("drm-engine-") and re.fullmatch(r"\d+\s+ns", v)}
    amount = fields.get("drm-resident-vram", fields.get("drm-memory-vram", ""))
    match = re.fullmatch(r"(\d+)(?:\s+(B|KiB|MiB|GiB))?", amount)
    memory = None
    if match:
        scale = {"B": 1, "KiB": 1024, "MiB": 1024**2, "GiB": 1024**3}
        memory = int(match[1]) * scale[match[2] or "B"]
    return key, engines, memory


def graphics(rows, previous, elapsed):
    current = {}
    for row in rows.values():
        if not row["mine"]:
            continue
        base = f"/proc/{row['pid']}"
        try:
            descriptors = os.listdir(base + "/fd")
        except OSError:
            continue
        for fd in descriptors:
            try:
                if not os.readlink(f"{base}/fd/{fd}").startswith("/dev/dri/"):
                    continue
                client = drm_client(Path(f"{base}/fdinfo/{fd}").read_text(errors="replace"))
            except OSError:
                continue
            if not client or client[0] in current:
                continue
            # A DRM client can be shared by several descriptors and processes.
            key, engines, memory = client
            current[key] = engines
            if memory is not None:
                row["vram"] = row.get("vram", 0) + memory
            if elapsed > 0 and key in previous:
                old = previous[key]
                deltas = [engines[k] - old[k] for k in engines.keys() & old.keys() if engines[k] >= old[k]]
                if deltas:
                    busy = max(deltas) / (elapsed * 10**7)
                    row["gpu"] = round(min(100, row.get("gpu", 0) + busy), 2)
    return current


def batteries(base=Path("/sys/class/power_supply")):
    result = []
    for path in sorted(base.glob("*/uevent")):
        try:
            lines = path.read_text(errors="replace").splitlines()
        except OSError:
            continue
        data = {k.removeprefix("POWER_SUPPLY_"): v for k, sep, v in (s.partition("=") for s in lines) if sep}
        if data.get("TYPE") != "Battery" or data.get("SCOPE") == "Device" or data.get("PRESENT") == "0":
            continue

        def value(name):
            raw = data.get(name, "")
            return int(raw) if re.fullmatch(r"-?\d{1,16}", raw) else None

        watts = value("POWER_NOW")
        if watts is None and value("VOLTAGE_NOW") and value("CURRENT_NOW") is not None:
            watts = value("VOLTAGE_NOW") * value("CURRENT_NOW") / 1e6
        watts = abs(watts) / 1e6 if watts is not None else None
        unit = "ENERGY" if value("ENERGY_FULL") else "CHARGE"
        full, design = value(unit + "_FULL"), value(unit + "_FULL_DESIGN")
        seconds = value("TIME_TO_EMPTY_NOW")
        if not seconds and watts and value("ENERGY_NOW"):
            seconds = round(3600 * value("ENERGY_NOW") / 1e6 / watts)
        result.append(dict(id=path.parent.name, status=data.get("STATUS"), charge=value("CAPACITY"),
                           health=100 * full / design if full and design else None, cycles=value("CYCLE_COUNT"),
                           full=full, design=design, energy=unit == "ENERGY", watts=watts,
                           remaining=seconds if data.get("STATUS") == "Discharging" else None))
    return result
