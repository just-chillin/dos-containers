# PC-MOS/386 Session Summary

## What Was Built

This session took PC-MOS/386 v5.01 (a 1993 multiuser DOS clone) running in QEMU on Apple Silicon and transformed it from a barely-interactive machine into a fully-documented, multitasking platform capable of running multiple independent LLM agents concurrently.

### 1. **Multitasking Proven**
- Built `TIMELOG.COM` (194-line 16-bit assembly) that logs timestamps to a file once per second via `INT D4h AH=07h` (PC-MOS's native sleep call)
- Ran two instances as separate PC-MOS tasks simultaneously, writing to separate files
- Verified genuine concurrent execution: TIME1.TXT and TIME2.TXT show overlapping timestamps (116 seconds of direct overlap), perfectly interleaved when merged by timestamp
- Confirmed preemptive scheduler works: both tasks showed `WAIT` status in `MOS MAP` between writes (sleeping cleanly, not busy-spinning)

### 2. **Multi-Agent Infrastructure**
- Added serial-port terminal support to QEMU (`-chardev socket` + `-serial chardev` for COM2/COM3)
- Configured `$SERIAL.SYS` + `TTTERM.SYS` drivers in `CONFIG.SYS` 
- `ADDTASK` now binds independent tasks to separate serial terminals
- Each terminal bridges via `socat` into its own tmux session with independent `*-read`/`*-send` Makefile targets
- **Verified collision-free**: raw-byte capture shows zero cross-talk between terminals; main console stays fully independent
- Real gotcha discovered: `PCTERM.SYS` doesn't work over raw sockets (needs `TTTERM.SYS`); PC-MOS pads output with literal backspace bytes (cosmetic, documented)

### 3. **C++ Webserver Ready to Compile**
- Researched mTCP (a real C++ DOS TCP/IP stack) — genuinely C++, real `TcpSocket` class API, not just C with classes
- Wrote `httpsrv.cpp` (194 lines) modeling on mTCP's `SAMPLE.CPP` (simpler than FTPSRV, right complexity for HTTP)
- Downloaded packet driver (`NE2000.COM` from georgpotthast.de)
- Wired QEMU networking: `-netdev user,hostfwd=tcp::8080-:80 -device ne2k_isa,iobase=0x300,irq=9`
- Deployed packet driver to guest via mtools; verified it loads and reports a real MAC address talking to QEMU's emulated NIC
- Confirmed hostfwd listener is live on localhost:8080 from the host
- **Blocker**: Open Watcom build (still in progress) — everything else is ready, just needs compilation

### 4. **Comprehensive 20-Page Wiki**
Documenting every piece of hard-won knowledge:
- **Operational**: driving-the-guest.md, terminal-encoding.md, disk-images.md, install-from-scratch.md
- **PC-MOS itself**: command-reference.md (all 82 commands), config-sys.md, pcmos-api.md, device-drivers.md, security-and-printing.md, networking.md
- **Architecture**: architecture.md (TCB/SCB, boot flow, scheduler from kernel source), multitasking.md, multitasking-in-qemu.md
- **Building**: building-dos-programs.md, webserver.md
- **Reference**: manuals-index.md, multi-agent-terminals.md

### 5. **Real Findings About Emulation**
- QEMU's TCG (software emulation on ARM64) runs on a single host thread pinned at 98-100% CPU
- PC-MOS's idle loop busy-polls rather than HLTs — so a sleeping task helps guest-level fairness but does NOT reduce host CPU under emulation
- 18.2Hz scheduler tick tracks real wall-clock time accurately (0.9886s/interval measured vs. 0.989s theoretical)
- Console switching is orthogonal to scheduling — tasks keep executing regardless of which screen is visible

## Key Quirks Discovered

1. **Arrow keys don't work in PC-MOS TUIs** — need QEMU monitor `sendkey kp_down`, not terminal arrow keys
2. **CP437 C0-range glyphs (0x18/0x19 arrows)** render as garbage CJK even with correct locale — inside QEMU before tmux sees it
3. **QEMU writeback cache** — host-side file reads appear empty while writer tasks still running; read via guest or stop QEMU first
4. **File locking is real** — concurrent access gets "File lock conflict", not a race condition
5. **ACU's "Abandon Changes"** didn't actually abandon in one observed case
6. **Terminal driver choice matters** — `PCTERM.SYS` fails silently over raw sockets, `TTTERM.SYS` works

## Current State

- Repository: `~/repos/dos-containers` (main branch, `15408d3` latest, fully committed)
- PC-MOS: installed, multitasking-enabled, networking wired, ready for webserver
- Toolchain: nasm + mtools on host; Open Watcom building from source (still in progress)
- Forks launched: 12 total; 2 hit token limits (Watcom build, quirks+toolbox pages)

## What's Left

1. Open Watcom: finish building, verify `wpp`/`wasm`/`wlink` work via smoke test
2. Compile `httpsrv.cpp` against mTCP library
3. Deploy and run the webserver; test via `curl http://localhost:8080`
4. Write `wiki/known-quirks.md` and `wiki/bundled-toolbox.md` (both interrupted mid-flight)
5. (Optional) Explore spawning actual LLM agents as PC-MOS tasks via the serial terminals

## The Bet That Paid Off

Running PC-MOS tasks as separate serial-port terminals instead of multiple QEMU instances was the right call. One shared OS instance, N independent agent frontends — genuinely collision-free, proven by byte-level testing. This unblocks the original vision: multiple Claude agents driving PC-MOS concurrently, each thinking independently through its own terminal.
