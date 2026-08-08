# PC-MOS/386 wiki

Operational knowledge for working with the PC-MOS/386 v5.01 guest in this repo,
gathered while installing it, driving it programmatically, building a
multitasking demo, multi-agent terminal infrastructure, and a C++ webserver.
Written for an agent (or human) picking this up cold.

Start with `driving-the-guest.md` if you just need to interact with a running
VM. The rest fill in specific gotchas and domain knowledge as you need them.

## Driving the guest

- [driving-the-guest.md](driving-the-guest.md) — tmux/monitor/screenshot loop, the scancode gotcha, hotkey collisions
- [terminal-encoding.md](terminal-encoding.md) — CP437→UTF-8 mojibake and how it's worked around
- [disk-images.md](disk-images.md) — FAT layout, mtools, the write-lock and writeback-cache traps
- [install-from-scratch.md](install-from-scratch.md) — HDSETUP → format → MSYS → INSTALL flow
- [evaluation-timeout.md](evaluation-timeout.md) — the 60-minute demo-disk timer

## PC-MOS itself

- [command-reference.md](command-reference.md) — all 82 commands from HELP.TXT, organized by category
- [pcmos-commands.md](pcmos-commands.md) — the multitasking-relevant `.`-prefixed commands in depth
- [config-sys.md](config-sys.md) — MEMDEV/SMPSIZE/SLICE and what ACU actually writes
- [pcmos-api.md](pcmos-api.md) — INT D4h function table, the sleep call, INT 21h basics
- [architecture.md](architecture.md) — kernel internals: TCB/SCB, boot flow, scheduler mechanism, from source
- [device-drivers.md](device-drivers.md) — $SERIAL, terminal drivers, $MOUSE/$RAMDISK/$PIPE/$EMS, keyboard layouts
- [security-and-printing.md](security-and-printing.md) — security classes, SPOOL/PRINT, file-sharing/lock modes
- [networking.md](networking.md) — LANserve, NetBIOS, and disambiguating ARNET/VNA/EmuLink from real networking
- [manuals-index.md](manuals-index.md) — what's in each of the 13 official PDF manuals

## Multitasking

- [multitasking.md](multitasking.md) — the task model: ADDTASK, switching, scheduler, the verified two-task demo
- [multitasking-in-qemu.md](multitasking-in-qemu.md) — how it actually runs under emulation: single host thread, the busy-poll idle-loop finding, timing verification
- [multi-agent-terminals.md](multi-agent-terminals.md) — multiple independent agents driving one PC-MOS instance via separate serial-port terminals

## Building things for PC-MOS

- [building-dos-programs.md](building-dos-programs.md) — nasm `.COM` recipe, why the in-repo MASM toolchain can't run here, Open Watcom for C/C++
- [webserver.md](webserver.md) — mTCP + NE2000 packet driver + QEMU networking: a C++ HTTP server on PC-MOS/386
