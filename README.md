<p align="center">
  <img src="assets/hero.webp" width="100%" alt="Taskline — Omarchy Plugins No. 03 by Foxems">
</p>

<p align="center">
  <b>A task manager for the Omarchy bar and Switchboard.</b><br>
  Click the pulse icon for a <a href="assets/quick.webp">quick reading</a>. Right-click to find a stuck process or inspect your hardware.
</p>

<p align="center">
  <a href="#install">Install</a> · <a href="#find-a-task">Processes</a> · <a href="#performance">Performance</a> · <a href="#reading-the-numbers">How it measures</a>
</p>

<p align="center">
  <a href="preview.webp"><img src="preview.webp" width="100%" alt="Processes sorted by CPU, with memory and disk I/O columns"></a><br>
  <sub>Processes · All previews use sample data</sub>
</p>

## Install

Taskline **0.2.0** targets Omarchy **4.6.1**. It uses Python 3 and the standard library.

```sh
omarchy plugin install https://github.com/Foxems/omarchy-taskline.git --enable
```

**Using [Switchboard](https://github.com/Foxems/omarchy-switchboard)?** With Switchboard 0.6.0 or newer, click **Tasks** beside **Plugins** or type `> tasks`. Taskline opens in the center of the launcher. **← Switchboard** takes you back to your search. The bar still opens its own panel. Switchboard is optional.

Already installed? Run `omarchy plugin update foxems.taskline` and, if you use it, `omarchy plugin update foxems.switchboard`. If Tasks still opens at the bar, run `omarchy restart shell` once to reload both plugins.

To open the full view from a keybinding, use `omarchy-shell shell summon foxems.taskline '{}'`. Taskline doesn't change existing shortcuts.

## Removal

Run `omarchy plugin disable foxems.taskline` to take Taskline off the bar without uninstalling it. To uninstall it, run `omarchy plugin remove foxems.taskline` and confirm. Switchboard works without Taskline.

## Find a task

Type a name, PID or user. **Apps** narrows the list to processes with Hyprland windows and lets you search window titles. **Mine only** hides other users' processes. Click a column heading to sort, or **Pause** to keep the rows still. Use the arrow keys to select a row, `Ctrl+F` to search and `Esc` to go back.

Select a process to see its parent PID, thread count and age. **End task** sends `SIGTERM`. If the process won't exit, **Force quit** sends `SIGKILL` and can lose unsaved work. Both ask first and target one process, not its children. Taskline rechecks the process identity and signals it through a Linux PID file descriptor. Other users' processes and core session processes such as Hyprland are read-only.

<p align="center"><img src="assets/divider.svg" width="100%" alt=""></p>

## Performance

Select a page on the left or use `Ctrl+1` through `Ctrl+6`. The graphs show up to a minute of readings from the current session. `Ctrl+1` returns to Processes.

<p align="center">
  <a href="assets/cpu.webp"><img src="assets/cpu.webp" width="49%" alt="CPU cores and SMT threads inside Switchboard"></a>
  <a href="assets/gpu.webp"><img src="assets/gpu.webp" width="49%" alt="GPU activity, temperature, clock, power, fan speed and VRAM"></a><br>
  <a href="assets/disk.webp"><img src="assets/disk.webp" width="49%" alt="Drive throughput, activity, IOPS and average latency"></a>
  <a href="assets/memory.webp"><img src="assets/memory.webp" width="49%" alt="Memory and swap usage"></a>
</p>

| Page | What to look for |
| --- | --- |
| **CPU** | Low total usage can hide a busy thread. Check the load and reported frequency of each logical processor, grouped by physical core. |
| **Memory** | Check available RAM before assuming that low free memory is a problem. Cached pages can be reclaimed. |
| **GPU** | Switch between devices to compare utilization and VRAM. Clock, hotspot, temperature, power and fan speed depend on the driver. |
| **Disk** | **Physical drives** shows throughput, active time, IOPS and latency. **Mounted filesystems** shows available space by mount point, including encrypted volumes. |
| [**Network**](assets/network.webp) | Compare download and upload rates by adapter. Totals are the interface's byte counters, not a monthly data allowance. |

## Reading the numbers

- CPU is the share of the whole machine over the last interval. One busy core on an eight-thread CPU is about 12.5%. A dash means there isn't a measurement yet or the counter is unavailable.
- Memory in the overview is total RAM minus `MemAvailable`. The table shows resident memory (RSS), including shared pages. Adding the rows won't give you total RAM use.
- Disk I/O in Processes combines storage reads and writes for your own readable processes. Buffered writes, shared work and caching mean the column won't sum to physical throughput. Average drive latency covers completed reads and writes.
- Network and Disk graphs combine both directions. Taskline counts devices with hardware links in sysfs, skipping loopback, virtual interfaces, partitions and stacked volumes.
- GPU readings come from Linux DRM and hwmon. Tested with AMDGPU. Drivers that don't expose `gpu_busy_percent` or VRAM counters may show only device information. Suspended GPUs are left asleep.
- The list excludes kernel threads and unreadable processes. Linux can shorten process names. The Apps view shows individual processes, not the combined usage of a browser and its workers.

Taskline starts one local helper while open. It reads Linux counters every two seconds after the initial sample. Only Processes scans PIDs, up to 8,192. Closing the panel or returning to Switchboard stops the helper. No history, command lines or window titles are written to disk.

## Checks

```sh
omarchy plugin validate .
python3 -B -m unittest discover -s tests
python3 tests/smoke.py
TEST_LANGUAGE=cs python3 tests/smoke.py
```

Part of [Omarchy Plugins](https://github.com/Foxems/omarchy-plugins) by Foxems. The device label/value layout in `Performance.qml` adapts `InfoPair` from [Omarchy's power panel](https://github.com/omacom/omarchy/tree/quattro/shell/plugins/panels/power). [MIT license](LICENSE).
