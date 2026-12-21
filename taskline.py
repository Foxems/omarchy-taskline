import json
import os
import re
import signal
import sys
import time

if sys.flags.isolated:
    sys.path.append(os.path.dirname(os.path.realpath(__file__)))
import Metrics

HZ = os.sysconf("SC_CLK_TCK")
PAGE = os.sysconf("SC_PAGE_SIZE")
UID = os.getuid()
MAX_ROWS = 8192
PROTECTED = {1, os.getpid(), os.getppid()}
# Ending one of these ends the desktop session. Linux truncates names to 15 bytes.
SESSION = {"Hyprland", "start-hyprland", "uwsm", "systemd", "(sd-pam)",
           "dbus-broker", "dbus-broker-lau", "dbus-daemon"}


def read(path):
    with open(path, "rb", buffering=0) as source:
        return source.read()


def text(path):
    try:
        return clean(read(path).strip())
    except OSError:
        return ""


def number(path, divisor=1):
    try:
        value = int(read(path))
        return value if divisor == 1 else round(value / divisor, 2)
    except (OSError, ValueError):
        return None


def children(path):
    try:
        return sorted(os.listdir(path))
    except OSError:
        return []


def hwmon(device):
    base = device + "/hwmon"
    if not os.path.isdir(base):
        base = device
    return next((base + "/" + h for h in children(base) if h.startswith("hwmon")), None)


def cpu_times(line):
    # The guest fields are already included in user and nice.
    values = list(map(int, line.split()[1:9]))
    return sum(values), values[3] + values[4]


def utilization(now, before):
    if not before:
        return None
    total = now[0] - before[0]
    busy = total - (now[1] - before[1])
    return round(100 * min(total, max(0, busy)) / total, 2) if total > 0 else None


def counters(full):
    cores = {}
    with open("/proc/stat", "rb") as source:
        total, idle = cpu_times(source.readline())
        if full:
            for line in source:
                if not line.startswith(b"cpu"):
                    break
                cores[int(line.split()[0][3:])] = cpu_times(line)
    net = {}
    for line in read("/proc/net/dev").splitlines()[2:]:
        name, data = line.rsplit(b":", 1)
        name = name.strip()
        if os.path.exists(b"/sys/class/net/" + name + b"/device"):
            values = data.split()
            net[clean(name)] = int(values[0]), int(values[8])
    disks = {}
    for line in read("/proc/diskstats").splitlines():
        fields = line.split()
        name = fields[2]
        if len(fields) >= 14 and os.path.exists(b"/sys/block/" + name + b"/device"):
            disks[clean(name)] = (int(fields[5]) * 512, int(fields[9]) * 512, int(fields[12]),
                                  int(fields[3]) + int(fields[7]), int(fields[6]) + int(fields[10]))
    return time.monotonic(), total, idle, net, disks, cores


def rates(now, before, seconds):
    common = now.keys() & before.keys()
    if not common or seconds <= 0:
        return [None, None]
    return [round(sum(max(0, now[k][i] - before[k][i]) for k in common) / seconds)
            for i in (0, 1)]


def memory():
    values = {}
    for line in read("/proc/meminfo").splitlines():
        key, value = line.split(b":", 1)
        if key in (b"MemTotal", b"MemAvailable", b"SwapTotal", b"SwapFree", b"Cached",
                   b"SReclaimable", b"Buffers", b"Shmem", b"Dirty", b"MemFree"):
            values[key] = int(value.split()[0]) * 1024
    ram, swap = values[b"MemTotal"], values[b"SwapTotal"]
    return {"ram": ram, "used": ram - values[b"MemAvailable"],
            "swap": swap, "swapped": swap - values[b"SwapFree"],
            "free": values[b"MemFree"], "buffers": values[b"Buffers"],
            "cache": values[b"Cached"] + values.get(b"SReclaimable", 0),
            "shared": values[b"Shmem"], "dirty": values[b"Dirty"]}


def clean(raw):
    return "".join(c if c.isprintable() else "?" for c in raw.decode(errors="replace")[:64])


def gpu_name(device):
    vendor, chip, rev = (text(device + "/" + field)[2:] for field in ("vendor", "device", "revision"))
    if vendor == "1002":
        try:
            with open("/usr/share/libdrm/amdgpu.ids", "rb") as entries:
                for line in entries:
                    parts = line.split(b",", 2)
                    if len(parts) == 3 and parts[0].strip().lower() == chip.encode() and parts[1].strip().lower() == rev.encode():
                        return clean(parts[2].strip())
        except OSError:
            pass
    if vendor and chip:
        try:
            ids = read("/usr/share/hwdata/pci.ids")
            group = ids.partition(b"\n" + vendor.encode() + b"  ")[2]
            section = re.split(rb"\n[^\t#]", group, maxsplit=1)[0]
            match = re.search(rb"(?m)^\t" + re.escape(chip.encode()) + rb"  (.+)$", section)
            if match:
                return clean(match[1])
        except OSError:
            pass
    return text(device + "/product_name") or f"{vendor}:{chip}"


class GPU:
    def __init__(self, card):
        self.device = f"/sys/class/drm/{card}/device"
        self.monitor = hwmon(self.device)
        self.primary = text(self.device + "/boot_vga") == "1"
        self.info = dict(id=card, name=gpu_name(self.device),
                         driver=os.path.basename(os.path.realpath(self.device + "/driver")))

    def sample(self, detailed):
        path = self.device
        if text(path + "/power/runtime_status") in ("suspended", "suspending"):
            return dict(self.info, asleep=True)
        result = dict(self.info, busy=number(path + "/gpu_busy_percent"),
                      vram=number(path + "/mem_info_vram_total"), used=number(path + "/mem_info_vram_used"))
        h = self.monitor
        if h:
            result["temperature"] = number(h + "/temp1_input", 1000)
            if detailed:
                result.update(clock=number(h + "/freq1_input", 1000000), fan=number(h + "/fan1_input"),
                              power=number(h + "/power1_average", 1000000))
                if result["power"] is None and text(h + "/power1_label").upper() != "PPT":
                    result["power"] = number(h + "/power1_input", 1000000)
                if text(h + "/temp2_label") == "junction":
                    result["hotspot"] = number(h + "/temp2_input", 1000)
        return result


def cpu_sensor():
    for name in children("/sys/class/hwmon"):
        path = "/sys/class/hwmon/" + name
        if text(path + "/name") in ("k10temp", "coretemp", "zenpower", "cpu_thermal"):
            return path + "/temp1_input"
    return None


def cpu_model():
    with open("/proc/cpuinfo", "rb") as source:
        for line in source:
            if line.startswith((b"model name", b"Hardware")):
                return clean(line.partition(b":")[2].strip())
    return os.uname().machine


def processor_info(ids):
    threads = []
    for cpu in ids:
        path = f"/sys/devices/system/cpu/cpu{cpu}"
        siblings = text(path + "/topology/thread_siblings_list")
        threads.append(dict(id=cpu, siblings=siblings or str(cpu), path=path))
    return threads


def volumes():
    result = []
    seen = set()
    try:
        lines = read("/proc/self/mountinfo").splitlines()
    except OSError:
        return []
    for line in lines:
        left, _, right = line.partition(b" - ")
        fields = right.split()
        if len(fields) < 2 or not fields[1].startswith(b"/dev/"):
            continue
        mount = re.sub(rb"\\([0-7]{3})", lambda m: bytes([int(m[1], 8)]), left.split()[4])
        key = fields[1]
        if key in seen or mount.startswith(b"/run/omarchy-boot/"):
            continue
        try:
            info = os.statvfs(mount)
        except OSError:
            continue
        if not info.f_blocks:
            continue
        seen.add(key)
        result.append(dict(path=clean(mount), fs=clean(fields[0]), device=clean(os.path.basename(key)),
                           total=info.f_blocks * info.f_frsize, available=info.f_bavail * info.f_frsize,
                           used=(info.f_blocks - info.f_bfree) * info.f_frsize))
    return result


def drive(name, values, old, elapsed):
    path = "/sys/block/" + name
    size = number(path + "/size")
    sensor = hwmon(path + "/device")
    result = dict(id=name, name=text(path + "/device/model") or name,
                  size=size * 512 if size is not None else None,
                  temperature=number(sensor + "/temp1_input", 1000) if sensor else None)
    if old and elapsed > 0:
        ops = max(0, values[3] - old[3])
        result.update(read=round(max(0, values[0] - old[0]) / elapsed),
                      write=round(max(0, values[1] - old[1]) / elapsed),
                      busy=min(100, max(0, values[2] - old[2]) / (elapsed * 10)),
                      iops=round(ops / elapsed),
                      latency=round(max(0, values[4] - old[4]) / ops, 2) if ops else None)
    return result


def command_line(pid):
    try:
        with open(f"/proc/{pid}/cmdline", "rb") as source:
            raw = source.read(4097)
    except OSError:
        return None
    args = raw[:4096].rstrip(b"\0").replace(b"\0", b" ").decode(errors="replace")
    return "".join(c if c.isprintable() else "?" for c in args) + ("…" if len(raw) > 4096 else "")


def process_io(pid):
    try:
        lines = read(f"/proc/{pid}/io").splitlines()
        return sum(int(line.split()[1]) for line in lines if line.startswith((b"read_bytes:", b"write_bytes:")))
    except (OSError, ValueError):
        return None


def users():
    try:
        entries = (line.split(b":") for line in read("/etc/passwd").splitlines())
        return {int(e[2]): clean(e[0]) for e in entries if len(e) > 2 and e[2].isdigit()}
    except OSError:
        return {}


def parse_stat(raw):
    # comm may contain spaces, newlines and closing parentheses.
    prefix, _, rest = raw.rpartition(b") ")
    pid, name = prefix.split(b" (", 1)
    fields = rest.split()
    if int(fields[6]) & 0x200000:  # PF_KTHREAD
        return None
    return {"pid": int(pid), "name": clean(name), "state": chr(fields[0][0]),
            "parent": int(fields[1]), "ticks": int(fields[11]) + int(fields[12]),
            "nice": int(fields[16]), "threads": int(fields[17]), "start": int(fields[19]), "rss": int(fields[21]) * PAGE}


def process(pid):
    directory = f"/proc/{pid}"
    try:
        fd = os.open(directory + "/stat", os.O_RDONLY)
        try:
            row = parse_stat(os.read(fd, 4096))
        finally:
            os.close(fd)
        if row:
            # A non-dumpable task's stat file may belong to root, unlike its directory.
            row["uid"] = os.stat(directory).st_uid
        return row
    except (OSError, ValueError, IndexError):
        return None


def allowed(row):
    return (row["uid"] == UID and row["pid"] not in PROTECTED
            and row["state"] not in "ZX" and row["name"] not in SESSION)


def send_action(request, previous):
    pid = request.get("pid")
    row = previous.get(pid)
    if not row or row["start"] != request.get("start") or row["name"] != request.get("name"):
        return "gone"
    if not allowed(row):
        return "denied"
    try:
        # Bind the signal to this process before rechecking the displayed identity.
        fd = os.pidfd_open(pid)
        try:
            current = process(pid)
            if not current or current["start"] != row["start"] or current["name"] != row["name"]:
                return "gone"
            if not allowed(current):
                return "denied"
            sig = {"end": signal.SIGTERM, "force": signal.SIGKILL}[request["action"]]
            signal.pidfd_send_signal(fd, sig)
            return "sent"
        finally:
            os.close(fd)
    except ProcessLookupError:
        return "gone"
    except (OSError, AttributeError):
        return "denied"


class Sampler:
    def __init__(self, full):
        self.full = full
        self.users = users() if full else {}
        self.last = None
        self.rows = {}
        self.io = {}
        self.gpus = sorted((GPU(card) for card in children("/sys/class/drm")
                            if re.fullmatch(r"card\d+", card) and os.path.exists(f"/sys/class/drm/{card}/device/vendor")),
                           key=lambda card: not card.primary)
        self.model = cpu_model() if full else ""
        self.sensor = cpu_sensor()
        self.threads = []
        self.tcp = {}
        self.clients = {}
        self.batteries = []
        self.power_at = -60

    def sample(self, page="processes", columns=()):
        now = counters(self.full)
        before = self.last or now
        self.last = now
        elapsed = now[0] - before[0]
        total = now[1] - before[1]
        result = memory()
        result.update(cpu=utilization(now[1:3], before[1:3]), page=page, time=now[0],
                      temperature=number(self.sensor, 1000) if self.sensor else None,
                      gpus=[gpu.sample(page == "gpu") for gpu in self.gpus],
                      net=rates(now[3], before[3], elapsed), disk=rates(now[4], before[4], elapsed),
                      uptime=int(float(read("/proc/uptime").split()[0])))
        if not self.full:
            return result
        if now[0] - self.power_at >= (2 if page == "battery" else 30):
            self.batteries = Metrics.batteries()
            self.power_at = now[0]
        result["batteries"] = self.batteries
        result["logical"] = [{"id": key, "cpu": utilization(value, before[5].get(key))}
                             for key, value in now[5].items()]
        if page == "cpu":
            if [t["id"] for t in self.threads] != list(now[5]):
                self.threads = processor_info(now[5])
            result["model"] = self.model
            for item, thread in zip(result["logical"], self.threads):
                item.update(siblings=thread["siblings"],
                            mhz=number(thread["path"] + "/cpufreq/scaling_cur_freq", 1000))
        elif page == "disk":
            result["drives"] = [drive(name, values, before[4].get(name), elapsed)
                                for name, values in sorted(now[4].items())]
            result["volumes"] = volumes()
        elif page == "network":
            result["interfaces"] = [
                dict(id=name, state=text(f"/sys/class/net/{name}/operstate"),
                     received=data[0], sent=data[1],
                     rates=rates({name: data}, before[3], elapsed))
                for name, data in now[3].items()]
        if page != "processes":
            self.tcp = {}
            self.clients = {}
            self.rows = {}
            self.io = {}
            return result
        rows = {}
        io = {}
        for name in os.listdir("/proc"):
            if not name.isdecimal():
                continue
            row = process(int(name))
            if not row:
                continue
            if len(rows) >= MAX_ROWS:
                result["limited"] = True
                break
            pid, uid = row["pid"], row["uid"]
            if "command" in columns:
                row["command"] = command_line(pid)
            old = self.rows.get(pid)
            cpu = None
            io[pid] = process_io(pid) if uid == UID else None
            row["io"] = None
            if total > 0 and old and old["start"] == row["start"]:
                cpu = min(100, 100 * max(0, row["ticks"] - old["ticks"]) / total)
                previous = self.io.get(pid)
                if elapsed > 0 and previous is not None and io[pid] is not None:
                    row["io"] = round(max(0, io[pid] - previous) / elapsed)
            row.update(cpu=cpu, mine=uid == UID, user=self.users.get(uid, str(uid)),
                       allowed=allowed(row), age=max(0, result["uptime"] - row["start"] // HZ))
            rows[pid] = row
        self.clients = Metrics.graphics(rows, self.clients, elapsed) if {"gpu", "vram"}.intersection(columns) else {}
        self.tcp = Metrics.network(rows, self.tcp, elapsed) if {"rx", "tx"}.intersection(columns) else {}
        if self.tcp is None:
            self.tcp = {}
            result["networkUnavailable"] = True
        self.rows = rows
        self.io = io
        result["rows"] = list(rows.values())
        return result


def main():
    sampler = Sampler(sys.argv[1] == "full")
    for line in sys.stdin:
        request = json.loads(line)
        if request.get("reset"):
            sampler.last = None
        status = send_action(request, sampler.rows) if request.get("action") else ""
        frame = sampler.sample(request.get("page", "processes"), request.get("columns", []))
        print(json.dumps(dict(frame, status=status), separators=(",", ":")), flush=True)


if __name__ == "__main__":
    main()
