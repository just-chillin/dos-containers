# PC-MOS/386 wiki

Operational knowledge for working with the PC-MOS/386 v5.01 guest in this repo,
gathered while installing it, driving it programmatically, and building a
multitasking demo. Written for an agent (or human) picking this up cold.

Start with `driving-the-guest.md` if you just need to interact with a running
VM. The rest fill in specific gotchas and domain knowledge as you need them.

- [driving-the-guest.md](driving-the-guest.md) — tmux/monitor/screenshot loop, the scancode gotcha, hotkey collisions
- [terminal-encoding.md](terminal-encoding.md) — CP437→UTF-8 mojibake and how it's worked around
- [disk-images.md](disk-images.md) — FAT layout, mtools, the write-lock and writeback-cache traps
- [pcmos-commands.md](pcmos-commands.md) — the `.`-prefixed command set, HELP.TXT extraction
- [config-sys.md](config-sys.md) — MEMDEV/SMPSIZE/SLICE and what ACU actually writes
- [multitasking.md](multitasking.md) — task model, ADDTASK, switching, scheduler
- [pcmos-api.md](pcmos-api.md) — INT D4h function table, the sleep call, INT 21h basics
- [building-dos-programs.md](building-dos-programs.md) — nasm `.COM` recipe, why the in-repo MASM toolchain can't run here
- [install-from-scratch.md](install-from-scratch.md) — HDSETUP → format → MSYS → INSTALL flow
- [evaluation-timeout.md](evaluation-timeout.md) — the 60-minute demo-disk timer
