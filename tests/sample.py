"""Stands in for taskline.py and Manager.py while the gallery renders."""
import json
import sys
import time

G, M, K = 1024**3, 1024**2, 1024


def service(name, unit, status="active"):
    return dict(id=unit, name=name, source=unit, status=status,
                actions=["restart", "stop"] if status == "active" else ["start"])


def login(name, source, on=True):
    return dict(id="xdg:" + source, name=name, source=source, version="1", status="enabled" if on else "disabled",
                actions=["disable" if on else "enable"])


if sys.argv[1] in ("startup", "services"):
    rows = [login("Blueman Applet", "blueman.desktop"), login("Calendar Reminders", "calendar-reminders.desktop"),
            login("Cloud Sync", "cloud-sync.desktop"), login("Night Light", "night-light.desktop", False),
            login("Notes", "notes.desktop"), login("Password Manager", "password-manager.desktop", False)]
    if sys.argv[1] == "services":
        rows = [service("Audio Session Manager", "wireplumber.service"), service("Backup Service", "backup.service", "failed"),
                service("Bluetooth Pairing Agent", "bt-agent.service"), service("Media Library Indexer", "indexer.service", "inactive"),
                service("PipeWire Multimedia Service", "pipewire.service"), service("PipeWire PulseAudio", "pipewire-pulse.service"),
                service("Portable Music Player", "mpd.service", "inactive"), service("Sync Service", "sync.service")]
    print(json.dumps(dict(rows=rows, partial=False)))
    raise SystemExit

APPS = [("blender", 2, 32.8, 5734, 21 * M, 61.2, []),
        ("brave", 1, 3.2, 456, 5 * M, .7, [("Renderer", 1.9, 284, 0, 0), ("GPU Process", .8, 142, 0, 4.6), ("Audio Service", .3, 22, 0, 0)]),
        ("discord", 3, 1.6, 344, 0, 1, [("discord", .2, 66, 0, None)]), ("foot", 1, .9, 62, 0, None, [("nvim", .6, 45, 0, None)]),
        ("steam", 4, .15, 212, 0, None, [("steamwebhelper", 0, 38, 0, None)]),
        ("nautilus", 2, 0, 24, 0, None, []), ("gnome-calculator", 3, 0, 17, 0, None, [])]
TITLES = dict(blender="Blender", brave="Brave", discord="Discord", foot="Foot", steam="Steam", nautilus="Files")
TITLES["gnome-calculator"] = "Calculator"


def tasks():
    pid, rows, windows = 2100, [], []
    for name, space, cpu, rss, io, gpu, workers in APPS:
        owner = pid
        windows.append(dict(title=TITLES[name], lastIpcObject={"pid": pid, "class": TITLES[name]},
                            workspace={"name": str(space), "monitor": {"name": "DP-1"}}))
        for child, c, r, i, g in [(name, cpu, rss, io, gpu), *workers]:
            rows.append(dict(pid=pid, name=child, state="S", parent=1 if pid == owner else owner, uid=1000, mine=True,
                             user="you", allowed=True, start=pid, nice=0, threads=12, age=3600, cpu=c, rss=r * M, io=i, gpu=g))
            pid += 7
    return rows, windows


def frame(page):
    logical = [dict(id=n, cpu=[88.4, 71.2, 64.9, 43.1, 38.6, 24.2, 17.5, 9.8][n % 8] * (1 if n < 8 else .7),
                    siblings=f"{n % 8},{n % 8 + 8}", mhz=5050 - 90 * (n % 8)) for n in range(16)]
    down, up, read, write = 4.4 * M, 165 * K, 20.7 * M, 5.5 * M
    result = dict(page=page, time=time.monotonic(), cpu=46.8, temperature=64, ram=32 * G, used=13.42 * G, swap=8 * G,
                  swapped=0, free=4.1 * G, buffers=212 * M, cache=14.6 * G, shared=1.2 * G, dirty=6.5 * M, uptime=27700,
                  net=[down, up], disk=[read, write], logical=logical, model="AMD Ryzen 7 7800X3D 8-Core Processor", status="",
                  gpus=[dict(id="card1", name="AMD Radeon RX 9070 XT", driver="amdgpu", busy=71, vram=16 * G, used=6.8 * G,
                             temperature=68, hotspot=79, clock=2840, power=214, fan=1320)])
    if page == "battery":
        result["batteries"] = [dict(id="BAT0", status="Discharging", charge=78, health=94, cycles=86, full=65.8e6,
                                    design=70e6, energy=True, watts=11.4, remaining=16210)]
    result["drives"] = [dict(id="nvme0n1", name="Samsung SSD 990 PRO 2TB", size=1.82 * 1024 * G, temperature=43, read=read,
                             write=write, busy=18.2, iops=842, latency=.31),
                        dict(id="sda", name="Samsung SSD 870 EVO 1TB", size=932 * G, temperature=34, read=0, write=0,
                             busy=0, iops=0, latency=None)]
    result["volumes"] = []
    result["interfaces"] = [dict(id="enp5s0", state="up", received=48.2 * G, sent=6.1 * G, rates=[down, up]),
                            dict(id="wlan0", state="down", received=0, sent=0, rates=[0, 0])]
    if page == "processes":
        result["rows"], result["sampleWindows"] = tasks()
    return result


for line in sys.stdin:
    print(json.dumps(frame(json.loads(line).get("page", "processes"))), flush=True)
