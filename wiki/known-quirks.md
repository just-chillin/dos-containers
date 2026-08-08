# Known Quirks and Gotchas

Real problems we hit during this session. Check here before assuming your mistake.

## Input/Keyboard

**Arrow keys don't work in PC-MOS TUIs** — QEMU's curses backend only accepts legacy numeric-keypad scancodes (`kp_up`, `kp_down`), not modern extended arrow-key scancodes. Workaround: send navigation via QEMU monitor (`echo "sendkey kp_down" | nc -U /tmp/qemu-monitor.sock`) or use letter hotkeys. See `driving-the-guest.md` for details.

**Letter-hotkey collisions in menus** — if two menu items start with the same letter (e.g., "Memory Management" and "Miscellaneous" both start with M), pressing that letter always picks the first one. No cycling behavior. Workaround: use numeric-keypad navigation (`kp_down`) to select the one you want.

**A running task can eat stray keystrokes** — if you send a command like `SWITCH 0` while a task's console is in the foreground and that task is polling for a keystroke (e.g., `TIMELOG.COM` checks `INT 21h AH=0Bh` each loop), the keystroke gets consumed as "input" to that program, not the command. Workaround: know what task's console is currently active, or send commands from a different terminal. See `driving-the-guest.md` and `multitasking.md`.

## Display/Encoding

**CP437 C0-range glyphs render as garbage CJK** — the up/down arrow glyphs used in PC-MOS menu hints (CP437 bytes 0x18/0x19) render as mangled double-width CJK characters (`鄡`/`錡`) even with correct UTF-8 locale, because QEMU's curses backend treats those bytes as C0 control characters (which is technically correct for every context except text-mode DOS video RAM). This happens inside QEMU before tmux sees it — no tmux config fixes it. Workaround: use screenshots instead of `tmux-read` when you need pixel-accurate rendering. See `terminal-encoding.md`.

**PC-MOS pads columnar output with literal backspace bytes** — when displaying columnar data, PC-MOS uses actual `\x08` (backspace) characters to erase, which some terminal emulators (tmux) render as destructive erasure instead of a cursor movement. The data itself is fine, just the visual rendering is weird. Workaround: use raw socat with `echo=0,icanon=0` to suppress terminal interpretation. See `multi-agent-terminals.md`.

## Disk/Files

**QEMU writeback cache means host-side reads can see stale data** — when QEMU is running with `-cache writeback` (the default for these raw disk images), guest writes get acknowledged immediately but may sit buffered before landing in the host filesystem. Reading a file via `mtools mtype` while the guest is actively writing to it can show the file as empty or truncated, even though the guest sees correct data. Workaround: read from inside the guest (`TYPE filename` via tmux), or stop QEMU and read from the host. See `disk-images.md`.

**PC-MOS file locking is real** — attempting to open a file that another task holds for writing produces `File lock conflict`, not a race condition. This is SHARE-style locking, fully implemented. Workaround: close the writer first, or open with share-deny-none mode if you need concurrent read access. See `disk-images.md`.

## PC-MOS Software Bugs

**ACU's "Abandon Changes" didn't always abandon** — navigating through configuration menus and backing out with "NO" to "Save Changes?" still resulted in `CONFIG.SYS` being rewritten with some changes applied (in our case, ACU usefully added `MEMDEV=$386.SYS` even though we said "no"). Workaround: verify `CONFIG.SYS` afterward by reading it back via mtools, don't trust the UI's confirmation. See `config-sys.md`.

**SFT.COM is a compatibility stub, not real functionality** — despite its name (suggesting "System File Table" inspection), this utility is just an empty stub that returns immediately. Workaround: use other means to inspect open files (or don't, since `FILEMODE.COM` exists for file-mode checking). See `security-and-printing.md`.

**Terminal driver choice matters** — `PCTERM.SYS` doesn't work over a raw socket connection (QEMU's `-chardev socket`), silently failing to produce output. `TTTERM.SYS` works correctly. This matters for multi-agent serial terminals. Workaround: use `TTTERM.SYS` instead. See `multi-agent-terminals.md`.

## Build/Toolchain

**8086 short-jump range limits** — nasm's `Jcc` and `JCXZ` instructions are short-range only (±127 bytes), and a program the size of `TIMELOG.COM` can easily exceed that range. Workaround: invert the condition into a short jump to a label, then do an unconditional near `jmp` to the real target. See `building-dos-programs.md`.

**nasm label-scoping gotcha** — dotted labels (`.sublabel`) create implicit local-label scopes, and if error handlers are placed textually after a top-level label (e.g. after `main_loop:`), references to `.error_label` from before that point silently resolve to the wrong scope, producing "changed during code generation" errors. Workaround: give shared labels real top-level names (no leading dot). See `building-dos-programs.md`.

## Emulation-Specific

**PC-MOS's idle loop busy-polls rather than HLTs** — the kernel never issues a real `HLT` instruction, so QEMU's single TCG thread stays pinned at 98-100% CPU even when the guest is fully idle. A sleeping task (via `INT D4h AH=07h`) helps guest-level fairness and prevents starving other tasks, but does NOT reduce host CPU usage. Workaround: accept that the emulation burns CPU; this is a QEMU+PC-MOS architectural fact, not a fixable bug. See `multitasking-in-qemu.md`.
