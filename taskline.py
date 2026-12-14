import json
import os
import signal
import sys
import time


HZ = os.sysconf("SC_CLK_TCK")
PAGE = os.sysconf("SC_PAGE_SIZE")
UID = os.getuid()
MAX_ROWS = 8192
PROTECTED = {1, os.getpid(), os.getppid()}


def read(path):
    with open(path, "rb", buffering=0) as source:
        return source.read()


def counters():
    # The guest fields are already included in user and nice.
    with open("/proc/stat", "rb") as source:
        cpu = list(map(int, source.readline().split()[1:9]))
    net = {}
    for line in read("/proc/net/dev").splitlines()[2:]:
        name, data = line.rsplit(b":", 1)
        name = name.strip()
        if os.path.exists(b"/sys/class/net/" + name + b"/device"):
            values = data.split()
            net[name] = int(values[0]), int(values[8])
    disks = {}
    for line in read("/proc/diskstats").splitlines():
        fields = line.split()
        name = fields[2]
        if os.path.exists(b"/sys/block/" + name + b"/device"):
            disks[name] = int(fields[5]) * 512, int(fields[9]) * 512
    return time.monotonic(), sum(cpu), cpu[3] + cpu[4], net, disks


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
        if key in (b"MemTotal", b"MemAvailable", b"SwapTotal", b"SwapFree"):
            values[key] = int(value.split()[0]) * 1024
    ram, swap = values[b"MemTotal"], values[b"SwapTotal"]
    return {"ram": ram, "used": ram - values[b"MemAvailable"],
            "swap": swap, "swapped": swap - values[b"SwapFree"]}


def clean(raw):
    return "".join(c if c.isprintable() else "?" for c in raw.decode(errors="replace")[:64])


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
            "threads": int(fields[17]), "start": int(fields[19]), "rss": int(fields[21]) * PAGE}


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
            and row["state"] not in "ZX" and row["name"] not in ("Hyprland", "systemd"))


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

    def sample(self):
        now = counters()
        before = self.last or now
        self.last = now
        elapsed = now[0] - before[0]
        total = now[1] - before[1]
        busy = total - (now[2] - before[2])
        result = memory()
        result.update(cpu=100 * min(total, max(0, busy)) / total if total > 0 else None,
                      net=rates(now[3], before[3], elapsed), disk=rates(now[4], before[4], elapsed),
                      uptime=int(float(read("/proc/uptime").split()[0])))
        if not self.full:
            return result
        rows = {}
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
            old = self.rows.get(pid)
            cpu = None
            if total > 0 and old and old["start"] == row["start"]:
                cpu = min(100, 100 * max(0, row["ticks"] - old["ticks"]) / total)
            row.update(cpu=cpu, mine=uid == UID, user=self.users.get(uid, str(uid)),
                       allowed=allowed(row), age=max(0, result["uptime"] - row["start"] // HZ))
            rows[pid] = row
        self.rows = rows
        result["rows"] = list(rows.values())
        return result


def main():
    sampler = Sampler(sys.argv[1] == "full")
    for line in sys.stdin:
        request = json.loads(line)
        if request.get("reset"):
            sampler.last = None
        status = send_action(request, sampler.rows) if request.get("action") else ""
        print(json.dumps(dict(sampler.sample(), status=status), separators=(",", ":")), flush=True)


if __name__ == "__main__":
    main()
