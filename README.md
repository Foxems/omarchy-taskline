<p align="center">
  <img src="assets/hero.webp" width="100%" alt="Taskline 0.3 — Apps, startup, services and performance · Omarchy Plugins No. 03 by Foxems">
</p>

<p align="center">
  <b>A task manager for the Omarchy bar and Switchboard.</b><br>
  Click the pulse icon for a <a href="assets/quick.webp">quick reading</a>, then a reading to open its page. Right-click to find a stuck process or inspect your hardware.
</p>

<p align="center">
  <a href="#install">Install</a> · <a href="#find-a-task">Processes</a> · <a href="#performance">Performance</a> · <a href="#reading-the-numbers">How it measures</a>
</p>

<p align="center">
  <a href="preview.webp"><img src="preview.webp" width="100%" alt="Grouped apps with Brave expanded, showing CPU, memory, workspace, disk I/O and GPU usage"></a><br>
  <sub>Apps by workspace and resource use · All previews use sample data</sub>
</p>

## Install

Taskline **0.3.4** targets Omarchy **4.6.1**. It uses Python 3 and the standard library. Services require systemd; optional per-process TCP readings use `ss` from iproute2. No administrator access is requested.

```sh
omarchy plugin install https://github.com/Foxems/omarchy-taskline.git --enable
```

**Using [Switchboard](https://github.com/Foxems/omarchy-switchboard)?** With Switchboard 0.6.0 or newer, click **Tasks** beside **Plugins** or type `> tasks`. Taskline opens in the center of the launcher. **← Switchboard** takes you back to your search. The bar still opens its own panel. Switchboard is optional.

Already installed? Run `omarchy plugin update foxems.taskline` and, if you use it, `omarchy plugin update foxems.switchboard`. If Tasks still opens at the bar, run `omarchy restart shell` once to reload both plugins.

With **Switchboard 0.6.1** or newer, type `> tasks firefox` to filter the table. Replace `firefox` with `cpu`, `memory`, `gpu`, `disk`, `network`, `battery`, `startup`, `services` or `settings` to open that page instead.

**Super + Shift + T** normally launches btop (Activity). To open Taskline instead, enable **Settings → Keyboard shortcut**. This is off by default and independent of display preferences. It backs up `~/.config/hypr/bindings.lua`, adds a marked `o.rebind` override, reloads Hyprland and checks the result. A conflicting custom shortcut or symlinked bindings file is left alone. Turn the switch off before uninstalling to remove just that override. If the widget is unavailable the command falls back to btop.

For a different shortcut, bind `omarchy-shell shell summon foxems.taskline '{}'` yourself.

## Removal

Run `omarchy plugin disable foxems.taskline` to take Taskline off the bar without uninstalling it. To uninstall it, run `omarchy plugin remove foxems.taskline` and confirm. Switchboard works without Taskline.

## Find a task

Type a name, PID, window title or user. **Apps** groups windows and their workers; click a group to expand it. **This workspace** filters to windows on your current Hyprland workspace. **Mine only** hides other users' processes. Right-click a row to switch to a window, copy a process ID or see available actions. Click a column heading to sort, or **Pause** to keep rows still.

| Key | Action |
| --- | --- |
| `↑` `↓`, `Page Up` `Page Down` | Select a row |
| `Home` `End` | First or last row, when the search is empty |
| `Enter` | Go to the window, or expand an app |
| `←` `→` | Collapse or expand an app, when the search is empty |
| `Delete` | End the selected task, after a confirmation |
| `Menu` or `Shift+F10` | Open the actions for the row, then use `↑` `↓` |
| `Ctrl+F`, `Esc` | Search, go back |

Right-click any column heading to show or hide columns, or **Reset columns** to restore the default layout and sort. Drag headings to reorder and their right edges to resize. Use **Shift + scroll** or the horizontal scrollbar to see more columns. The name stays pinned. In **Apps**, expand a group to see individual PIDs, states, nice values and commands.

[**Settings**](assets/settings.webp) also offers arrows to move columns and `+` / `−` to resize them. **Reset settings** restores all defaults after a second click. Preferences live in `$XDG_CONFIG_HOME/foxems.taskline.ini` (normally `~/.config/foxems.taskline.ini`) and remain after uninstall.

**Owner** shows the process user. **Command Line** is off by default. When enabled, it reads up to 4 KiB of arguments per process from Linux procfs. Arguments can contain sensitive information and may differ from the original launch command. Unavailable values show a dash.

Select a process to see its parent PID, thread count and age. **End task** sends `SIGTERM`. If the process won't exit, **Force quit** sends `SIGKILL` and can lose unsaved work. Both ask first and target one process, not its children. Taskline rechecks the process identity and signals it through a Linux PID file descriptor. Other users' processes and core session processes such as Hyprland, uwsm and D-Bus are read-only.

<p align="center"><img src="assets/divider.svg" width="100%" alt=""></p>

## Startup and services

<p align="center">
  <a href="assets/startup.webp"><img src="assets/startup.webp" width="49%" alt="Startup apps with Enable and Disable controls"></a>
  <a href="assets/services.webp"><img src="assets/services.webp" width="49%" alt="User services with status, restart and stop controls"></a>
</p>

**Startup** changes the next sign-in, not the current session. Choose **Apps only** to hide user services. Review the name and source before confirming.

- For XDG autostart, Taskline sets `Hidden` in your own desktop file or creates a user override under `autostart/`. It never edits a system file. Re-enabling a copied entry keeps the user copy.
- For Hyprland, only simple standalone `o.launch_on_start("…")` lines in your `hypr/autostart.lua` are supported. Taskline comments out the line and can restore it. Custom scripts, other Lua expressions and arbitrary commented lines are not interpreted.
- For eligible user services, **Enable** and **Disable** use `systemctl --user`. Enabled does not guarantee a service runs at login; disabled services can still start on demand.

**Services** lists loaded units. Search by name, filter failed units or select **System** for a read-only view. Starting, stopping or restarting an eligible user service takes effect immediately after confirmation and can interrupt apps. Use **Refresh** to check the latest state. Some session services are read-only. If a request fails, the list still shows the current state.

## Performance

Select a page or use `Ctrl+1` through `Ctrl+6`. `Ctrl+1` returns to Processes. Choose a 30-second, 1-, 5- or 15-minute range, hover for a sample, or pause to freeze. Switching pages or opening Settings keeps history frozen. Resume to collect fresh details for another page and start a new history. The sidebar shows meters until two measurements are available for each graph. Disk and Network show separate directions; the summary statistics use their combined rates.

<p align="center">
  <a href="assets/cpu.webp"><img src="assets/cpu.webp" width="49%" alt="CPU cores and SMT threads inside Switchboard"></a>
  <a href="assets/gpu.webp"><img src="assets/gpu.webp" width="49%" alt="GPU activity, temperature, clock, power, fan speed and VRAM"></a><br>
  <a href="assets/disk.webp"><img src="assets/disk.webp" width="49%" alt="Drive throughput, activity, IOPS and average latency"></a>
  <a href="assets/memory.webp"><img src="assets/memory.webp" width="49%" alt="Memory and swap usage"></a><br>
  <a href="assets/network.webp"><img src="assets/network.webp" width="49%" alt="Separate download and upload traces with adapter totals"></a>
  <a href="assets/battery.webp"><img src="assets/battery.webp" width="49%" alt="Battery health, charge cycles, power draw and estimated time remaining"></a>
</p>

| Page | What to look for |
| --- | --- |
| **CPU** | Low total usage can hide a busy thread. Check the load and reported frequency of each logical processor, grouped by physical core. |
| **Memory** | Check available RAM before assuming that low free memory is a problem. Cached pages can be reclaimed. |
| **GPU** | Switch between devices to compare utilization and VRAM. Clock, hotspot, temperature, power and fan speed depend on the driver. |
| **Disk** | **Physical drives** shows throughput, active time, IOPS and latency. **Mounted filesystems** shows available space by mount point, including encrypted volumes. |
| [**Network**](assets/network.webp) | Compare download and upload rates by adapter. Totals are the interface's byte counters, not a monthly data allowance. |
| **Battery** | Appears on systems with a laptop battery. Check health, cycles, charge, power and estimated time remaining. Missing driver readings appear as dashes. |

## Reading the numbers

- CPU is the share of the whole machine over the last interval. One busy core on an eight-thread CPU is about 12.5%. A dash means there isn't a measurement yet or the counter is unavailable.
- Memory in the overview is total RAM minus `MemAvailable`. The table shows resident memory (RSS), including shared pages. Adding the rows won't give you total RAM use.
- Disk I/O in Processes combines storage reads and writes for your own readable processes. Buffered writes, shared work and caching mean the column won't sum to physical throughput. Average drive latency covers completed reads and writes.
- Network and Disk sidebar totals combine both directions. Taskline counts devices with hardware links in sysfs, skipping loopback, virtual interfaces, partitions and stacked volumes.
- GPU readings come from Linux DRM and hwmon. Tested with AMDGPU. Drivers that don't expose `gpu_busy_percent` or VRAM counters may show only device information. Suspended GPUs are left asleep.
- The list excludes kernel threads and unreadable processes. Linux can shorten process names. **Apps** attributes descendants to the nearest window-owning ancestor of the same user and groups matching app IDs. Detached workers may be missing and shared memory may count more than once. Expand a group to act on one process, never the entire group.
- Optional **GPU** and **VRAM** columns read accessible DRM clients from `/proc` for your user. GPU estimates activity from the busiest reported engine per client, not the whole card. Shared client IDs count once. Driver support varies.
- Optional **Download** and **Upload** columns estimate live TCP rates from changes in received and acknowledged bytes. Only connections with a single visible owner that survive two samples count. Short transfers, UDP and QUIC are not included. These rates can include local traffic. A dash means no measurement.

Taskline samples locally every two seconds by default. Only Processes scans PIDs, up to 8,192. Extra GPU and TCP work runs only for enabled columns. Startup and Services use a separate one-shot helper on entry, refresh or action. Closing the panel or returning to Switchboard stops sampling. Taskline does not log readings, command lines or window titles.

## Checks

```sh
omarchy plugin validate .
python3 -B -m unittest discover -s tests
python3 tests/smoke.py
TEST_LANGUAGE=cs python3 tests/smoke.py
python3 tests/shortcut_unload.py
```

`python3 tests/gallery.py` renders the previews on this page from sample data. It needs ImageMagick.

Part of [Omarchy Plugins](https://github.com/Foxems/omarchy-plugins) by Foxems. The device label/value layout in `Performance.qml` adapts `InfoPair` from [Omarchy's power panel](https://github.com/omacom/omarchy/tree/quattro/shell/plugins/panels/power). [MIT license](LICENSE).
