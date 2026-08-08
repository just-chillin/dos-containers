# Device drivers

PC-MOS's drivers are loaded via `DEVICE=` lines in `CONFIG.SYS` (see
`config-sys.md`), all shipped in `C:\PCMOS\`. This page covers the drivers
beyond the memory-manager (`MEMDEV=`) family already documented there.

Source citations point at `pcmos386v501/SOURCES/src/latest/` — the repo has
several parallel source snapshots (`jim/`, `mossrc1/`, `mos501src/`,
`mos5src/`, `kernel/`, `latest/`); `latest/` is the one used throughout.

## $SERIAL.SYS — serial port driver

The driver behind every multi-user terminal connection. Full syntax from the
source header (`_SERIAL.ASM:20-38`):

```
DEVICE=$SERIAL.SYS /port params /port params ... /port params
```
where each port's params are `param=value,...,param=value`:

| Param | Meaning | Default | Range |
|---|---|---|---|
| `AD=` | port I/O address | `03F8` (port 1), `02F8` (port 2) | any 16-bit address |
| `IB=` | input buffer size | 64 | 32–65535 |
| `OB=` | output buffer size | 1024 | 16–65535 |
| `HS=` | handshaking | `N` (none) | `N`, `DTR`, `RTS`, `XOFF`, `XPC` (`HS=DRP` is a shortcut for `DTR`+`RTS`+`XPC` together) |
| `IN=` | IRQ level | 3 (or 4, depending on port) | 0–7 |
| `CN=` | connection type | `L` (local) | `L` local, `R` remote, `T` terminate-remote |

All options except the port address are "sticky" — they carry forward to
every subsequent port on the same line unless overridden. Real example (from
the EmuLink docs, see below): `DEVICE=C:\EMULINK\EMULINK.SYS /AD=03E8,IB=16384,HS=P,IN=5`.

Used with `ADDTASK`'s `term ID,port,baud` operands (see `multitasking.md`) to
attach a task to a specific serial line.

## Terminal drivers (`*TERM.SYS`)

All 18 shipped terminal drivers, confirmed against source (`SOURCES/src/latest/*DEF.INC`
headers, `MAKETERM.MAK` build rules, and `MOSDDTSH.ASM`'s `IFDEF`-guarded
`title` lines):

| Driver | Emulates |
|---|---|
| `19TERM.SYS` | Zenith Z-19 |
| `31TERM.SYS` | IBM 3101 |
| `3ATERM.SYS` | ADM 3A |
| `52TERM.SYS` | VT52 |
| `ANTERM.SYS` | ANSI-standard terminal |
| `EXTERM.SYS` | Excel 42/44 |
| `T1TERM.SYS` | TeleVideo 910 |
| `TTTERM.SYS` | generic "glass teletype" (`TELETYPE` mode) |
| `AVTERM.SYS` | ADDS Viewpoint |
| `TVTERM.SYS` | TeleVideo 912C / 920C / 925 |
| `W7TERM.SYS` | Wyse 370 (color) |
| `TRTERM.SYS` | Relisys TR-170 |
| `SRTERM.SYS` | SunRiver EGA (requires a SunRiver Host Adapter card; must load before the mouse driver) |
| `UNTERM.SYS` | AMR/TSL's own EGNA — "Enhance Graphics Network Adapter" — proprietary graphics terminal hardware; must load before the mouse driver |
| `PCTERM.SYS` | "PC Shadow Terminal" — another PC-MOS/DOS PC acting as a dumb terminal into this host |
| `ATTERM.SYS` | AT&T 605 |
| `ELTERM.SYS` | **EmuLink** terminal (see below — a remote PC running the EmuLink program, not a physical terminal) |
| `HGTERM.SYS` | EmuLink terminal with Hercules monochrome graphics support (replaces `ELTERM.SYS` for that case; see below) |

Most of these (everything except `ATTERM`/`ELTERM`/`HGTERM`/`PCTERM`/`W7TERM`/
`TRTERM`, which share a different engine, `MOSDDTSH.ASM`) are built from one
shared table-driven engine (`MOXDDTGN.ASM`) plus a per-terminal escape-sequence
table (`19DEF.INC`, `31DEF.INC`, etc., copied to `TERMDEF.INC` at build time) —
see `MAKETERM.MAK`. Two terminals mentioned in the build log as having existed
but not shipped in this tree: `A1TERM.SYS` (AT&T 615), `V4TERM.SYS` (DEC
VT420), `SWTERM.SYS` (Sherwood).

Wired into a task via `ADDTASK`'s `term ID` operand (the driver name without
`.SYS`) — see `multitasking.md`.

## EmuLink — remote/dial-up terminal access

**EmuLink is a separate TSL product** (`PC EmuLink`, confirmed from
`pcmos386v501/DOCS/tech/Emulink42Features.pdf`), not a driver in the usual
sense: it's a program (`EMULINK.COM`/`.EXE`) that runs on a **remote PC**
(connected via serial cable, modem, or even inside a Windows 3.x DOS box) and
turns that PC into a terminal talking to a PC-MOS host — full two-way file
transfer and clipboard cut/paste supported when run under Windows.

On the **host** side, the connecting task uses `ELTERM.SYS` as its terminal
driver (or `HGTERM.SYS` instead, specifically for a remote EmuLink PC with
Hercules monochrome graphics — add via `ADDTASK` with `HGTERM` in place of
`ELTERM`, and note the task's `VMODE` defaults to `MONO`; switch to `HG1`/`HG2`
via `MOS VMODE` for actual graphics). Both require the matching `$SERIAL.SYS`
port config, and IMPORTANTLY the `IB=`/`OB=` buffer sizes on host and remote
must match (`16384` each, per the docs, for Hercules graphics support).
Hercules graphics also requires the **host** to be a 386/486 (direct video
port addressing) with a Hercules or VGA card (not both), and the **remote**
EmuLink PC to have Hercules or a VGA card configured for Hercules full-page
mode.

Real `EMULINK.SYS` config example from the docs (only needed if using a COM
port other than 1/2):
```
DEVICE=C:\EMULINK\EMULINK.SYS /AD=03E8,IB=16384,HS=P,IN=5
```

## VNA / EGNA — proprietary graphics network adapter

`VNA.SYS`, `VGNA.SYS`, `VGNAPLUS.ROM` relate to TSL/AMR's own **EGNA**
hardware ("Enhance Graphics Network Adapter" — confirmed from the `UNTERM.ASM`/
`VNAPLUS.ASM` source title lines), a proprietary card-based terminal/network
adapter, driven by `UNTERM.SYS` (see the terminal driver table above). This
predates and is unrelated to the `$NETBIOS.SYS`/`LANSERVE.COM` LAN networking
stack — see `networking.md` for that. `VNAPLUS.ASM` in the source tree is
specifically a keyboard test utility for VNAPlus hardware, not the driver
itself.

## $MOUSE.SYS / MOUSE.COM / SETMOUSE.COM

`$MOUSE.SYS` implements the PS/2-style `INT 15h` function `C2h` BIOS mouse
interface generically (`_MOUSE.ASM:1-20`) — functions include enable/disable,
reset, set sample rate, set resolution, read device type, and extended
commands. `SETMOUSE.COM` is a runtime configuration utility for it. Must be
loaded *after* `SRTERM.SYS`/`UNTERM.SYS` if either of those is in use (both
say so explicitly in their own startup messages).

## $RAMDISK.SYS

```
DEVICE=$RAMDISK [size] [work-address]
```
(`_RAMDISK.ASM:1-3`). Originally written for AT Gizmo / All Card memory
expansion hardware — an artifact of the driver's age, not a real constraint
under `$386.SYS` memory management.

## $PIPE.SYS — inter-task communication

Named pipes for IPC between tasks. ACU's config fields
(`SOURCES/src/acu/ED_PIPE.C:91-95`) are: pipe name, buffer size (bytes),
and whether to return EOF on an empty pipe (vs. blocking) — matches an `/N`
command-line option mentioned in the source changelog ("indicate you want the
pipe not to wait — instead return EOF").

## $EMS.SYS — Expanded Memory (LIM 4.0)

```
DEVICE=$EMS.SYS [size]
```
(`_EMS.ASM:1-2`). Implements LIM EMS 4.0, with task-specific EMS data areas
under MOS's dynamic patching. ACU's fields (`ED_EMS.C:163-166`) are: install
Y/N, and buffer address (hex) — note the source has a *commented-out*
"Memory size (KB)" field, suggesting size was dropped from the ACU UI at some
point even though the driver itself still takes a size argument on the
`DEVICE=` line directly. A `/G=` option for global (not per-task) EMS
allocations was added later (source changelog, `_EMS.ASM` c. 08/12/90).

## $KB??.SYS — international keyboard layouts

One driver per layout: `$KBBE` (Belgium), `$KBCF` (Canadian French), `$KBDK`
(Denmark), `$KBFR` (France), `$KBGR` (Germany), `$KBIT` (Italy), `$KBLA`
(Latin America), `$KBNL` (Netherlands), `$KBNO` (Norway), `$KBPO` (Portugal),
`$KBSF` (Swiss French), `$KBSG` (Swiss German), `$KBSP` (Spain), `$KBSV`
(Sweden), `$KBUK3`/`$KBUK4` (UK variants). Selected via the `COUNTRY=`
CONFIG.SYS directive / ACU's country-code field (see `config-sys.md`).
Runtime keyboard remapping is also available via `KEYMAP.COM`.

## MINBRDPC.SYS — Intel Inboard 386/PC accelerator

```
DEVICE=MINBRDPC.SYS [/CW=nn] [/HW=nn] [/FW=nn]
```
(`MINBRDPC.ASM:16-22`). Driver for the **Intel Inboard 386/PC**, a real
1980s 386-upgrade accelerator card for base IBM PC/XT machines. `/CW`, `/HW`,
`/FW` set wait-state counts for default/hard-disk/floppy-disk access
respectively. Works alongside `MISPEED.COM` (also shipped in `C:\PCMOS`).
Irrelevant to a QEMU 386/486 VM — included here for completeness since it's
on the shipped disk.

## ENHDISK.SYS — not fully determined

Present as a compiled `.SYS` in `pcmos386v501/BIN/ENHDISK.SYS`, but **no
corresponding source file was found** anywhere in `SOURCES/src/`, and it's
not documented in `HELP.TXT` or the install/user guide PDFs checked. The name
suggests an "enhanced disk" driver of some kind (possibly a caching or
large-disk driver), but this is speculation — don't trust it without further
evidence. Flagging explicitly rather than guessing further.
