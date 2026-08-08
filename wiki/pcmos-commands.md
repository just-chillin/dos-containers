# PC-MOS commands

PC-MOS's own commands are conventionally typed with a leading `.` (e.g.
`.SWITCH`, `.ADDTASK`) though the dot is often optional at the interactive
prompt — the shipped `.COM`/`.EXE` files (`ADDTASK.COM`, `SWITCH` as an
intrinsic, etc.) work either way in practice.

## Extracting the full command reference from the guest itself

`C:\PCMOS\HELP.TXT` (plain text, ~1900 lines) is the authoritative, complete
command reference — more reliable than the scanned/OCR'd PDF manuals in
`DOCS/`. It's on the disk image, not in the git repo, so pull it out with a
small FAT16 reader script (see `disk-images.md` for the partition offset) or
just `TYPE`/page through it in the guest. Grep it for a command name before
guessing at syntax.

## Commands relevant to multitasking

| Command | What it does |
|---|---|
| `ADDTASK memsize,{id},{class},{startup},{term},{port},{baud}` | Create a background task (memory partition). See `multitasking.md` for full syntax and constraints. |
| `REMTASK {id}` or `REMTASK ALL` | Remove a task. Can't remove task 0 or your own current task; `ALL` only from task 0. |
| `SWITCH {id}` | Switch the console to a specific task by command, no keyboard hotkey needed — this is what makes task switching automatable. Omit the id to advance to the next task in sequence. |
| `MOS MAP` | List all tasks: id, start, size, video, user, program, port/baud, priority, slice, open files, status (`ACT`/`WAIT`/etc). The single best "what's actually running" check. |
| `MONITOR` | TSR task manager. `Ctrl-Space` to activate. `F3` creates a task interactively; other F-keys remove/restart/reprioritize. Useful for a live human demo; `ADDTASK`/`MOS MAP`/`REMTASK` are more scriptable. |
| `MOSADM SLICE n {task}` | Set a task's scheduler time slice (ticks, default 1, practical max ~4). `0` disables the task. |
| `MOSADM PRI n {task}` | Set a task's priority, 0–7, default 2. |
| `MOSADM SWITCH on\|off {taskid}` | Enable/disable the ability to switch into a task. |

## Manual task switching (not needed if scripting via `SWITCH`)

Hold **Alt** and type the task ID on the **numeric keypad**, then release Alt.
`Alt 1` → task 1, `Alt 0` → back to the host task. Must be actual numeric
keypad, NumLock state as normal — top-row digits don't trigger it. Toggle the
whole mechanism with `Alt 9 9 9`. Irrelevant for automation — use `.SWITCH`
instead, which is exactly why it exists as a command.

## Other commands encountered

- `ALIAS d: path` — map a drive letter to a directory.
- `MORE` exists as a shipped command but isn't on `PATH` unless you set it —
  see `multitasking.md`'s note about task batch files needing their own
  `PATH=` line.
