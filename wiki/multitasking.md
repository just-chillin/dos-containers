# Multitasking

## The model

PC-MOS/386 tasks are memory partitions created **at runtime**, not configured
in `CONFIG.SYS` (see `config-sys.md` — CONFIG.SYS only sizes the SMP and
scheduler that tasks run under, it has no task-list concept at all). Task 0
is always the host/console partition, created automatically at boot. You add
everything else with `ADDTASK`.

## ADDTASK syntax

```
ADDTASK memsize|MAX,{task ID},{class},{startup},{term ID},{port},{baud}
```

Comma is the delimiter; leave an operand blank (just the comma) to skip it.

- **memsize**: kilobytes, **minimum 32, maximum 800**, or the literal `MAX`
  for the largest size available given current config.
- **task ID**: 1–99. Omit to auto-assign the lowest free ID. 0 is reserved.
- **class**: single security-class letter, defaults to blank.
- **startup**: a batch file **name only** — no drive letter, no path, no
  `.BAT` extension — and it **must live in the root directory of the drive
  ADDTASK was invoked from**. If omitted, the task just drops to a
  `COMMAND.COM` prompt.
- **term ID / port / baud**: attach the task to a serial terminal via
  `$SERIAL.SYS` + a `*TERM.SYS` driver, for genuine multi-user setups where
  each task has its own physical/virtual terminal rather than sharing the
  console. Irrelevant for background tasks.

Minimal real example used for the timestamp-logging demo:
```
ADDTASK 128,1,,TASK1
```
(128K memory, task ID 1, default class, runs `\TASK1.BAT`.)

### Constraints that will bite you

- **SMP must be large enough first.** ACU's installer default
  (`SMPSIZE=37`, sized for exactly 1 task) is too small for a second task —
  bump it before your first `ADDTASK`. See `config-sys.md`.
- **`MEMDEV=` must be configured** (i.e. `$386.SYS` loaded) for tasks to get
  memory above the base 640K.
- **Background tasks (no terminal driver) don't consume user/licence
  limits** — only tasks with an attached terminal device driver count
  against the multi-user seat limit. Two plain background tasks are always
  fine regardless of licence tier.
- The startup batch file's **own environment starts fresh** — it does not
  inherit `PATH` from the host task's `AUTOEXEC.BAT`. If your startup batch
  runs commands beyond the immediate program (e.g. wants to call `MOS` or
  `MORE`), it needs its own `PATH=C:\;C:\PCMOS` line, or use full paths.

## Switching between tasks

- **`SWITCH {id}`** — the scriptable way. Works as an ordinary command, no
  keyboard hotkey needed. Omit the id to advance to the next task in
  sequence. This is what you want for automation.
- **Alt + numeric-keypad digit(s)** — the manual/interactive way ("PAM",
  Partition Access Method). Must be actual numeric keypad, not top-row
  digits. `Alt 0` returns to the host task. `Alt 9 9 9` toggles the whole
  mechanism on/off.
- **`MONITOR`** (TSR, `Ctrl-Space` to activate) — a live interactive task
  manager: arrow keys to select a task, Space to switch, function keys to
  create/remove/reprioritize. Good for a human watching a demo; `SWITCH` +
  `MOS MAP` are more scriptable.

Each task keeps its own **persistent virtual screen** — switching away and
back shows exactly what was there when you left, not a live/current view.
See `driving-the-guest.md` for the practical implication of this when
scripting.

## Watching what's happening: `MOS MAP`

```
Task Start Size Video  User    Program     Port   Baud   Pri Slice Files  Status
 0*  36000 424K  CGA         MOS     .COM   N/A    N/A   2    1     3   ACT  ND
 1   36000 128K  CGA         TIMELOG .COM   N/A    N/A   2    1     4   WAIT ND
 2   36000 128K  CGA         TIMELOG .COM   N/A    N/A   2    1     4   WAIT ND
```

`*` marks the task whose console you're currently viewing. `Status` of `ACT`
means actively running/scheduled; `WAIT` means blocked on something (a
keystroke, a timer, an I/O event — see `pcmos-api.md`'s wait call) — this is
exactly what a well-behaved task doing timed work should show between bursts
of activity, since it means the scheduler isn't wasting cycles on it while
it's sleeping.

## Scheduler tuning

- `SLICE=` (CONFIG.SYS, global default) / `MOSADM SLICE n {task}` (runtime,
  per-task) — ticks per turn, default 1 (~1/18s), practical max ~4.
- `MOSADM PRI n {task}` — priority 0–7, default 2. Higher wins contention.
- The scheduler is **preemptive**: even a task that busy-polls in a tight
  loop without ever yielding will still get timesliced out on the next timer
  tick, so it can't fully starve other tasks — but it will waste its own
  timeslice and make the system feel less responsive than a task that
  properly sleeps/yields (see `pcmos-api.md`).

## Verified working: two-task concurrency demo

Built `TIMELOG.COM` (see `pcmos-api.md` and `building-dos-programs.md`) which
appends a timestamp to a file once per second, sleeping via the real PC-MOS
wait API between writes. Ran two instances as separate background tasks, each
writing to its own file:

```
ADDTASK 128,1,,TASK1     ; runs C:\TIMELOG.COM C:\TIME1.TXT
ADDTASK 128,2,,TASK2     ; runs C:\TIMELOG.COM C:\TIME2.TXT
```

Result, confirmed by reading both files back afterward: task 1 logged
continuously from a start time through a stop time, task 2 logged
continuously over a substantially overlapping window (~116 seconds of direct
overlap), each writing roughly once per second to its own file the whole
time, and `MOS MAP` showed both concurrently resident (one `ACT`, both
background tasks `WAIT`) throughout. Interleaving both files by timestamp
shows clean alternation — solid proof of genuine concurrent execution, not
sequential.

Gotcha hit along the way: `TIMELOG.COM` polls for a keystroke to know when to
stop. Sending an unrelated command (`SWITCH 0`) while that task's console was
in the foreground got consumed as "a key was pressed" and stopped it early —
see `driving-the-guest.md`. Also hit real PC-MOS file locking: attempting to
`TYPE` a file from another task while its writer still held it open failed
with `File lock conflict` — had to stop the writer first. Both are covered in
`disk-images.md`.
