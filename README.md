# Taskline

An Omarchy task manager. Click the pulse icon to check system usage. Right-click it to find or stop a process.

![Taskline's process list and quick view, shown with sample data](preview.webp)

## Install

Taskline runs on Omarchy 4.6.1 with Python 3. It needs no additional Python packages.

```sh
omarchy plugin install https://github.com/Foxems/omarchy-taskline.git --enable
```

With [Switchboard](https://github.com/Foxems/omarchy-switchboard) 0.5.0 or later, **Tasks** appears beside **Plugins** while Taskline is on the bar. Type `> tasks` if you hide quick links. Taskline works without Switchboard, too.

To open the full view from a keybinding, use `omarchy-shell shell summon foxems.taskline '{}'`. Taskline doesn't change existing shortcuts. To take it off the bar, run `omarchy plugin disable foxems.taskline`.

## Find a task

Type a name, PID or user. **Apps** narrows the list to processes with Hyprland windows and lets you search window titles. **Mine only** hides other users' processes. Click a column heading to sort, or **Pause** to keep the rows still. Use the arrow keys to select a row, `Ctrl+F` to search and `Esc` to go back.

Select a process to see its parent PID, thread count and age. **End task** sends `SIGTERM`. If the process won't exit, **Force quit** sends `SIGKILL` and can lose unsaved work. Both ask first and target one process, not its children. Taskline rechecks the process identity and signals it through a Linux PID file descriptor. Other users' processes and core session processes such as Hyprland are read-only.

## Reading the numbers

- CPU is the share of the whole machine over the last interval. One busy core on an eight-thread CPU is about 12.5%. A dash means there isn't a measurement yet or the counter is unavailable.
- Memory in the overview is total RAM minus `MemAvailable`. The table shows resident memory (RSS), including shared pages. Adding the rows won't give you total RAM use.
- Network shows receive and transmit rates. Disk shows reads and writes. Taskline counts devices with hardware links in sysfs, skipping loopback, virtual interfaces, partitions and stacked volumes.
- The list excludes kernel threads and unreadable processes. Linux can shorten process names. The Apps view shows individual processes, not the combined usage of a browser and its workers.

Taskline starts one local helper while open. It reads Linux counters every two seconds after the initial sample. The quick view skips the process scan. Closing the panel stops the helper. No history, command lines or window titles are written to disk.

## Checks

```sh
omarchy plugin validate .
python3 -B -m unittest discover -s tests
python3 tests/smoke.py
TEST_LANGUAGE=cs python3 tests/smoke.py
```
