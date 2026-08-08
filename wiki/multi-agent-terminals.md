# Multiple agents on one PC-MOS instance

PC-MOS is a genuinely multiuser OS — it supports attaching separate tasks to
separate serial terminals. This means multiple independent agents can each
drive their own task on the **same running QEMU instance**, with zero shared
input stream and zero risk of keystroke collision — instead of needing
multiple separate VMs. This was built and empirically verified (see
"Verification" below), not just theorized.

## How it works

1. `make run-hdd-agents` boots QEMU with two extra serial ports (COM1/COM2),
   each backed by a QEMU chardev unix socket (`/tmp/pcmos-com1.sock`,
   `/tmp/pcmos-com2.sock`), in addition to the normal VGA console.
2. From the main console (the existing `pcmos` tmux session — this is task 0,
   untouched by any of this), `ADDTASK` a task bound to each port:
   ```
   ADDTASK 128,3,,,TTTERM,1,9600
   ADDTASK 128,4,,,TTTERM,2,9600
   ```
   This is standard PC-MOS multiuser task creation (see `multitasking.md`),
   just with the `termID,port,baud` operands filled in instead of left
   blank. `TTTERM` (not `PCTERM` — see Gotchas) is the terminal driver,
   `1`/`2` is the logical port index matching the order ports are declared
   in `CONFIG.SYS`'s `$SERIAL.SYS` line, and baud is mostly cosmetic (QEMU's
   chardev socket doesn't actually rate-limit based on it).
3. Each socket is bridged into its own tmux session via `socat`, exposing
   the exact same `capture-pane`/`send-keys` pattern already used for the
   main console (see `driving-the-guest.md`) — but talking to a completely
   separate serial line, so a second (or third) agent can drive it with zero
   coordination needed with whoever's on the main console.

## CONFIG.SYS changes required

```
DEVICE=C:\PCMOS\$SERIAL.SYS /AD=03F8,IN=4/AD=02F8,IN=3
DEVICE=C:\PCMOS\TTTERM.SYS
```

Two real findings worth keeping, since the docs are ambiguous/garbled here:
- **Only one `DEVICE=$SERIAL.SYS` line is allowed** in `CONFIG.SYS` — to
  configure multiple ports, append additional `/AD=...` groups directly
  after each other with **no space** between groups (a space is only
  required between `$SERIAL.SYS` and the *first* `/AD=`). Confirmed working:
  `/AD=03F8,IN=4/AD=02F8,IN=3` gives port 1 = COM1 (0x3F8/IRQ4), port 2 =
  COM2 (0x2F8/IRQ3) — port numbering matches the order ports are listed.
- PC-MOS actually **defaults to COM1+COM2 automatically if no `$SERIAL.SYS`
  line is present at all** (per the User Guide) — being explicit is safer
  and is what's documented here, but this wasn't strictly required to make
  ports 1/2 exist.

Edit `CONFIG.SYS` directly via mtools (see `disk-images.md`), not through
ACU's TUI — same reasoning as elsewhere in this project: faster, no
scancode/hotkey navigation issues.

## Makefile targets

| Target | What it does |
|---|---|
| `run-hdd-agents` | Like `run-hdd`, plus two extra `-chardev socket` + `-serial` QEMU args for the agent terminals. Additive — `run-hdd`/`run-curses`/`run-floppy` are unchanged. |
| `term1-read` / `term2-read` | Read the current screen of the task attached to that port (auto-starts the socat bridge on first use). |
| `term1-send CMD="..."` / `term2-send CMD="..."` | Type a line + Enter into that terminal. |
| `term1-attach` / `term2-attach` | Attach a human to that terminal's tmux session interactively. |
| `term1-kill` / `term2-kill` / `terms-kill` | Tear down the bridge session(s). |

## Gotchas

- **`PCTERM.SYS` doesn't work over a raw socket — use `TTTERM.SYS`
  instead.** `PCTERM` ("PC type terminals... Wyse 60 and other") appears to
  expect some kind of terminal-identification query/response handshake — a
  fresh connection got a single stray `=` byte back and nothing else,
  consistent with it waiting on a reply our plain socat pipe will never
  send. `TTTERM` ("Teletype terminal") is a genuine dumb-terminal driver
  with no such handshake and worked immediately — first test round-tripped
  a clean `[C:\]` prompt on connect. If you need real terminal emulation
  (cursor addressing, etc.) for a more sophisticated use case, `ANTERM.SYS`
  ("ANSI terminal") is the more promising next thing to try — not yet
  tested here.
- **PC-MOS/TTTERM output uses literal ASCII backspace (`0x08`) bytes for
  column padding**, confirmed by capturing the raw byte stream directly off
  the socket (bypassing tmux) for a `DIR` listing — e.g. `FILENAME.EXT`
  padded to a fixed column width via a run of real `0x08` characters, not
  spaces. **tmux's own terminal emulation honors backspace as a real
  destructive cursor-back-and-erase** when this reaches a tmux pane, so
  `term1-read`/`term2-read` (which go through `tmux capture-pane`) will show
  visually mangled/truncated text for any output that leans on this padding
  style (`DIR` is the clearest example: `DISKID NOT FOUND` back-rendered
  down to `D NOT FOUND`). **This is not data loss and not a collision bug**
  — the full byte stream is transmitted correctly and completely; it's
  purely a rendering artifact of tmux processing backspace as a control
  character rather than literal data. Confirmed by capturing the same
  output directly off the raw socket instead of through tmux: complete,
  correct, undamaged.
  - Workaround if you need a byte-perfect read of something backspace-heavy:
    connect directly with `socat` (not through the tmux bridge — only one
    client can hold the chardev socket at a time, so kill the tmux bridge
    session first) and pipe through `tr -d '\010'` before display. Not
    wired up as a Makefile target yet since it wasn't needed for the
    concurrency proof below; short commands and simple output (prompts,
    `ECHO`, etc.) read fine through the normal tmux path.
- **A stray `tmux send-keys "long text"` sent in one shot without going
  through the same connection-readiness path as `make term1-send` can race
  socat's connection setup** — always let the bridge auto-start via the
  Makefile target (or confirm `tmux has-session -t pcmos-termN` first) rather
  than sending to a session you just created without a beat to let socat
  connect.
- **Bare `wait` in a shell script waits for *every* backgrounded job**,
  including a long-running `socat` bridge you started earlier in the same
  script, not just the specific job you meant to wait for — this will hang
  until killed externally. Capture the specific PID (`cmd & PID=$!`) and
  `wait $PID`, not a bare `wait`, when a persistent bridge process is also
  running in the background.

## Verification

Proved genuine concurrent, collision-free operation by connecting directly
to both raw sockets simultaneously (bypassing the tmux layer to get an
unambiguous byte-level result) and sending each terminal a distinct,
uniquely-identifying command at the same time:

```
term1 in:  ECHO ONLY-TERM1-SHOULD-SEE-THIS
term2 in:  ECHO ONLY-TERM2-SHOULD-SEE-THIS
```

Result — term1's raw output stream contained only:
```
ECHO ONLY-TERM1-SHOULD-SEE-THISONLY-TERM1-SHOULD-SEE-THIS[C:\]
```
and term2's contained only its own line, with **zero bytes from the other
terminal in either stream**. The main console (task 0) was independently
confirmed responsive throughout, on its own separate device (VGA/keyboard,
architecturally distinct from both serial lines). Three fully independent,
simultaneously-drivable sessions on one PC-MOS instance.
