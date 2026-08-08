# Networking

PC-MOS/386 has three genuinely distinct multi-user/multi-machine pathways
that are easy to conflate because of overlapping naming ("net-" prefixes on
things that aren't networking). This page covers the two real LAN/network
components (LANserve, NetBIOS) plus the adjacent driver families whose names
suggest networking but aren't, so future research doesn't re-tread this
confusion.

## The three pathways, disambiguated

1. **Serial terminals** (`$SERIAL.SYS` + a `*TERM.SYS` driver) — covered in
   `multitasking.md`/`device-drivers.md`. Each user is a physically wired
   serial terminal. Not networking at all.
2. **VNA/VGNA workstation hardware** — a *local* multi-workstation adapter
   card, not a network. See below; easy to mistake for a network product
   given the name.
3. **Real LAN networking** — LANserve + NetBIOS, below. This is the only one
   of the three that involves actual network protocol/wiring between
   separate machines.

`ADDTASK`'s operands reflect this split directly: `{term ID},{port},{baud}`
for pathway 1, or `{workstation number}` for pathway 2 (see
`multitasking.md`). Real LAN clients (pathway 3) aren't `ADDTASK`'d as local
tasks at all — LANserve exposes drives/printers *from* a PC-MOS server *to*
other machines on the wire; it's a server role, not a terminal-attachment
mechanism.

## LANSERVE.COM — the LAN server

Confirmed via strings in `pcmos386v501/BIN/LANSERVE.COM`: this is a
"**LANLink 5X Server**" (rel 2.1c per the binary). Its live status screen
shows exactly what it serves and how it's doing:

```
Drives:      Printers:     Port:
Speed (bps): I/O count:    Retries:
Open FCBs:   Open handles:
```

So LANSERVE is a file/print server — it shares PC-MOS drives and printers
out to other machines on a LAN, and tracks connection speed, retry counts,
and open file/handle counts per client. "LANLink" appears to be the
underlying product name TSL licensed/branded this around; no further
detail on the wire protocol was found in the source tree beyond this driver
binary itself — the DOCS PDFs that likely cover its setup in more depth are
scanned images with no usable text layer (see `install-from-scratch.md`'s
sibling limitation noted for ACU screens; same issue here, `strings`/no
`pdftotext` on this host yields nothing from them).

## $NETBIOS.SYS — real NetBIOS

Confirmed via strings in `pcmos386v501/SOURCES/src/mos5src/ref/$NETBIOS.SYS`:

```
NETBMOS NETBIOS Version v5.01
(c) Copyright 1987 - 1992  The Software Link, Incorporated
$ADAPTERS=09
```

A genuine NetBIOS protocol driver, loaded via `DEVICE=` in `CONFIG.SYS` like
any other driver. `ADAPTERS=` is a config parameter (network adapter count).
This is the actual network-protocol layer other LAN-aware software (like
LANSERVE, or third-party NetBIOS applications) would sit on top of.

### NETNAME.COM — set the machine's NetBIOS name

Source header (`pcmos386v501/SOURCES/src/latest/NETNAME.ASM`): *"provide
NETBIOS with a machine name"*. A small utility, does exactly what it says —
registers a unique NetBIOS name for the machine so it's addressable on the
network. Traces back to a converted "MultiLink NETNAME" utility (comment:
"Converted MultiLink NETNAME to MOS NETNAME", 1987) — MultiLink was an
earlier TSL/related multitasking product this code lineage predates PC-MOS
itself.

### INT D4h AH=14h — "netbios post API"

Listed in the `MOSINT38.ASM` module's function-table header comment (see
`pcmos-api.md`) as a **non-saver** function (bypasses the normal
register-save layer that most `INT D4h` functions go through — see
`pcmos-api.md` for what that means). Consistent with a NetBIOS "post"
routine: NetBIOS commands are normally asynchronous, completing via a
callback/post routine once the network operation finishes, and being a
non-saver function would make sense for something invoked from an interrupt
context. The exact handler body wasn't independently located in this pass
(grepping for it directly in the available `MOSINT38.ASM` copies came up
empty — it may be under a differently-named label than a literal "netbios"
string match, or the module-header table entry may not correspond 1:1 to a
same-file implementation). Treat "non-saver NetBIOS post callback" as the
working description; verify the exact label/line if you need to actually
call this function.

## What's *not* networking, despite the names

### $ARNET.SYS — not ARCnet, a serial multiplexer board

Confirmed via strings in `pcmos386v501/SOURCES/src/mos5src/ref/$ARNET.SYS`:

```
$ARNET.SYS V1.01 (920916)
$Cannot install MOS Arnet Inteligent Serial Communications driver!
$Arnet Smartport board not found!
$This driver requireks PC-MOS 4.10 or Higher.
$This Driver requires PC-MOS Memory Mangement Driver.
Smartport$SmartPort Lite$Smartport/2A$Smartport Plus$Smartport Plus (MC)$Unknown SmartBoard$
```

Despite the "net" in the name, this is **not** an ARCnet card driver — it's
for **Arnet-brand "SmartPort" intelligent serial multiplexer boards**, a
family of hardware (SmartPort, SmartPort Lite, Smartport/2A, Smartport Plus,
Smartport Plus MC) that puts many serial ports on one board with onboard
intelligence to offload interrupt handling from the host CPU. This is a
hardware-accelerated variant of pathway 1 (serial terminals) for
high-density multi-user setups, not a LAN component. Requires PC-MOS 4.10+
and the memory management driver (`MEMDEV=`).

### VNA / VGNA — a local workstation adapter card, not a network

Confirmed via source headers:
- `pcmos386v501/SOURCES/src/vgna/VGNA.ASM`: *"VGNA (Video Graphics Network
  Adapter) ... Purpose: MOS interface to ALI VGNA"*.
- `pcmos386v501/SOURCES/src/vna/DDTVNA.ASM`: *"ddtvna.asm - ali (video
  network adapter) card ddt ... purpose: mos interface to ali vna"*.

Despite "Network Adapter" in the expansion, this is a driver for a
**physical multi-workstation card** (made by ALI) that lets several dumb
terminal-like workstations plug directly into slots/ports on one card
inside the host PC — each workstation gets its own video output and
keyboard input multiplexed by the card, not by a network protocol. This is
exactly the **"workstation number"** pathway referenced in `ADDTASK`'s
syntax (see `multitasking.md`) — a third, hardware-local way to give a task
its own physical display+keyboard, alongside base-console and serial-terminal
tasks. `MAXWKS equ 32` in the VNA source caps it at 32 workstations per
board. Not networking in any wire-protocol sense.

### EmuLink — an unrelated comms/terminal program

`pcmos386v501/BIN/EMULINK.COM`/`.SYS`/`.FON`/`.OLD` are **not** part of the
VNA/VGNA hardware driver family despite superficially adjacent naming.
Strings from the binary:

```
PC-EmuLink Version 3.1
PC-EmuLink Version 3.1   Dialing Directory
PC EmuLink Version 3.1   File Transfer
```

This is a **terminal emulation / dial-up communications program** (has a
dialing directory and file transfer, classic period modem-comms software
shape), bundled alongside PC-MOS but not an OS networking component. Source
lives at `pcmos386v501/SOURCES/src/*/EMULINK.DEF` across the usual multiple
source-tree copies. Out of scope for this page beyond this note; document
further only if EmuLink itself becomes relevant to something.

## CD-ROM access — not networking, but nowhere better to put it yet

The top-level `pcmos386v501/README.md` credits "the cdrom driver from Rod
Roark (sources)" — this is **CD-Link**, found at
`pcmos386v501/SOURCES/src/cdlink/`. From `CDLINK.DOC`:

> CD-Link is a device driver that allows DOS applications to access CD-ROM
> disk readers as if they were "standard" DOS-compatible disk drives... an
> alternative to Microsoft's CD-ROM Extensions... Supporting High Sierra and
> ISO 9660 disk formats.

Config syntax:
```
DEVICE=CDLINK.SYS [D=devicename] [C=cachefilespec] [K=cachefilesize]
                  [N=numberofdrives] [O=offsetvalue] [H=numberofhandles]
                  [L=longreadsectors] [T=numberoftasks]
```
Notable: uses a hard-disk cache file (default `C:\CDLINKCA.CHE`, 122K
default size) for performance, and redirects at the `INT 21h` level for
compatibility. The `T=numberoftasks` parameter is PC-MOS-specific (not
present in the plain-DOS invocation) — consistent with needing to know how
many concurrent tasks might access the CD-ROM simultaneously in a
multi-user system. `CDSTAT.COM` reports usage statistics for tuning.
Donated to the public domain / relicensed GPLv3 by Rod Roark per the repo's
top-level README and `SOURCES/src/cdlink/README.MD`.
