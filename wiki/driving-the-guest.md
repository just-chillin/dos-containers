# Driving the guest

## The loop

1. `make run-hdd` (boots the installed system, `-boot c`) or `make run-curses`
   (boots the floppy installer, `-boot a`) — starts QEMU with `-display curses`
   inside a detached tmux session named `pcmos`, plus a QEMU monitor on a unix
   socket at `/tmp/qemu-monitor.sock`.
2. `make tmux-read` — dump the current guest screen as text. QEMU's curses
   backend renders the guest's VGA text buffer as literal characters, and tmux
   buffers whatever's drawn to its pane independent of any attached client —
   so this works with no OCR, no vision model, no human needed.
3. Decide what to do based on that text.
4. `make tmux-send CMD="..."` — type a line + Enter. Or for control keys, call
   `tmux send-keys -t pcmos <key>` directly (see below for which keys work).
5. Repeat.

This is the intended pattern for automating installers, ACU, and running
programs: read the prompt, respond, read the next screen.

## The scancode gotcha — arrow keys don't work

PC-MOS's own TUIs (ACU, HDSETUP) are 1993-era software that only recognizes
the **legacy numeric-keypad scancode** for cursor movement, not the modern
"extended" scancode a dedicated arrow-key cluster (or a terminal's arrow keys)
sends. `tmux send-keys -t pcmos Down` does **nothing** in these menus — tested
and confirmed repeatedly, not a one-off glitch.

The fix: send the keypad-specific scancode through the QEMU monitor instead of
through the terminal at all:

```
echo "sendkey kp_down" | nc -U /tmp/qemu-monitor.sock
```

`kp_up`, `kp_down`, etc. are documented QEMU QKeyCode names distinct from
`up`/`down`. This bypasses curses' keyboard path entirely and is the only
reliable way to move a highlighted selection in these menus.

**Letter hotkeys work directly via `tmux send-keys`** and are usually less
fiddly than `kp_down` when they're unambiguous. But **they collide when two
items share a first letter** — e.g. in ACU's "MOS Configuration" menu,
pressing `M` always jumps to "Memory Management", never "Miscellaneous" (which
also starts with M), no matter how many times you press it or from what
cursor position. There's no letter-cycling behavior — it's a first-match linear
scan every time. When hotkeys collide, fall back to `kp_down`/`kp_up`.

**Function keys work directly**, e.g. `tmux send-keys -t pcmos F3` — needed for
function-key-driven TUIs like HDSETUP's partition editor.

## Selection highlighting isn't visible in plain-text capture

`tmux capture-pane -p` strips color/attribute codes, so you can't tell which
menu item is currently highlighted from the plain text alone — every item
looks the same. To check, either:
- Press Enter and see which submenu opens (destructive if wrong — you'll need
  to back out), or
- Capture with escape codes and check for the highlighted background code:
  ```
  tmux capture-pane -e -p -t pcmos | grep -c '\[46m'
  ```
  (cyan background `\e[46m` marks the selected row in ACU; verify empirically
  for other screens, this isn't a documented convention.)

## Don't rely on Ctrl+Alt+2/Ctrl+Alt+1 for the monitor console

The standard QEMU convention for switching between the display and the
monitor console (Ctrl+Alt+2 / Ctrl+Alt+1) is unreliable inside a real
terminal — terminals don't consistently pass those modifier combinations
through. Use the monitor's unix socket instead:

```
make monitor CMD="info block"
```

or directly: `echo "<command>" | nc -U /tmp/qemu-monitor.sock`.

## Screenshots are pixel-accurate and bypass all of the above

`make screenshot` uses the monitor's `screendump` command to grab the raw VGA
framebuffer straight from the emulated video card — completely bypassing
curses/tmux/terminal encoding. See `terminal-encoding.md` for why this matters:
screenshots render PC-MOS's CP437 box-drawing and arrow glyphs perfectly, even
when the tmux text capture shows them as mangled CJK characters. When in doubt
about what a screen actually looks like, screenshot it.

## Stale QEMU processes hold file locks

Before running any target that touches `images/pcmos-hdd.img` or either floppy
image, run `ps aux | grep qemu`. A leftover process from a previous run makes
a new launch fail instantly with `Failed to get write lock`. If this happens
inside `run-curses`/`run-hdd`, tmux's sole pane exits immediately, which kills
the whole session — so the symptom you'll actually see is `make tmux-read`
failing with `no server running`. Fix: kill the stale process, retry.

## A running task can eat your keystrokes

If you `tmux-send` a command while the console is showing a task that's
polling for a keypress (e.g. this repo's `TIMELOG.COM`, which checks
`INT 21h AH=0Bh` in its loop to know when to stop), your keystrokes go to
*that program*, not to whatever you meant to type next. Concretely: sending
`SWITCH 0` while attached to a running `TIMELOG.COM` task doesn't switch
tasks — it gets read as "a key was pressed," and the program stops. Always
know what's actually running in the foreground task before sending a command
that isn't meant for it.

## Each PC-MOS task keeps its own persistent screen buffer

Switching away from a task and back (`SWITCH n`) shows you that task's screen
exactly as you left it — nothing is lost, but nothing updates while you're not
looking at it either. If you want to confirm a task did something *while you
were away*, don't trust the screen you land on; run a fresh command to get
current state.
