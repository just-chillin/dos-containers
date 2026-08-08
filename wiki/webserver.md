# C++ webserver on PC-MOS/386

PC-MOS/386 itself has no TCP/IP (only NetBIOS/ARCnet-adjacent hardware
protocols — see `networking.md`). Getting an actual HTTP server running
means bringing a period-appropriate DOS TCP/IP stack, a packet driver for
QEMU's emulated NIC, and QEMU-level network plumbing to reach it from the
host. All three pieces are real, live, and verified reachable as of this
writing — this page is the integration plan plus what's already prepared.

## Architecture

```
Mac host (localhost:8080)
   |  QEMU -netdev user,hostfwd=tcp::8080-:80
   v
QEMU emulated NE2000 ISA NIC (-device ne2k_isa, iobase 0x300, irq 9)
   |
   v
NE2000.COM packet driver (loaded in the guest, INT 0x60)
   |
   v
mTCP stack (TCPLIB, linked into HTTPSRV.EXE)
   |
   v
HTTPSRV.CPP -- our C++ server, port 80
```

## The stack: mTCP

[mTCP](https://github.com/mbbrutman/mTCP) (GPLv3, Michael Brutman) is a
real, still-maintained DOS TCP/IP stack, genuinely written in C++ (not C —
this matters, since the ask was specifically for a C++ webserver, and
`TcpSocket` is a real class, not a struct-and-functions C API wearing a
`.cpp` extension). Cloned to `~/repos/mTCP` (sibling of `~/repos/dos-containers`
and `~/repos/open-watcom-v2` — a third-party checkout, not part of this
repo).

Source layout that matters:
- `src/TCPINC/TCP.H` — the `TcpSocket` class (`listen()`, `recv()`,
  `send()`, `close()`, `isRemoteClosed()`, etc.) and `TCPINC/TCPSOCKM.H` —
  `TcpSocketMgr` (`getSocket()`, `accept()`, `freeSocket()`).
- `src/APPS/SAMPLE/SAMPLE.CPP` — **the real template used for our server**.
  `APPS/FTPSRV/FTPSRV.CPP` was the originally-suggested reference but at
  4,300+ lines of multi-client FTP protocol state machine, it's far more
  than an HTTP/1.0 responder needs. SAMPLE.CPP's listen/accept loop (~200
  lines) is the actual minimal pattern: `TcpSocketMgr::getSocket()` →
  `listen()` → loop pumping `PACKET_PROCESS_SINGLE` / `Arp::driveArp()` /
  `Tcp::drivePackets()` → `TcpSocketMgr::accept()` → serve → `close()` →
  `freeSocket()`.

### Two separate config files — don't confuse them

mTCP apps need two distinct `.cfg` files, both conventionally ending in
`.cfg`, which is exactly why they're easy to mix up:

1. **Compile-time header** (`src/httpsrv.cfg` in this repo) — a C header
   consumed by the Watcom compiler via `-DCFG_H="httpsrv.cfg"`. Toggles
   which mTCP features get compiled in (`COMPILE_TCP`, `TCP_LISTEN_CODE`,
   `TCP_MAX_SOCKETS`, etc.). **Never leaves the host** — it's a source
   file, not a runtime artifact.
2. **Runtime config** (`src/httpsrv.mtcp.cfg` in this repo, deploy to the
   guest as e.g. `C:\HTTPSRV.CFG`) — a plain `KEY value` text file read at
   program startup via the `MTCPCFG` environment variable
   (`SET MTCPCFG=C:\HTTPSRV.CFG`). Sets the packet driver interrupt, IP
   address, netmask, gateway. Parsed by `Utils::parseEnv()` in
   `TCPLIB/UTILS.CPP` — only `PACKETINT` and `IPADDR` are actually
   mandatory (checked after the parse loop); `NETMASK`/`GATEWAY`/`HOSTNAME`
   are included anyway for correctness against the real QEMU topology.

Our runtime config hardcodes a **static IP** (`10.0.2.15`, gateway
`10.0.2.2`) matching QEMU's `-netdev user` backend's built-in NAT defaults,
rather than running mTCP's `DHCP.EXE` client first. Deliberate
simplification: one less program to deploy, one less boot step, no DHCP
lease-timing race. If the QEMU networking setup ever changes to a
different backend (bridged/tap), this needs to change to match.

## QEMU networking flags -- LIVE, verified end-to-end

Added to the Makefile as `NET_FLAGS`, folded into a new `run-hdd-net`
target (agent terminals + networking together -- see `Makefile`):

```
-netdev user,id=net0,hostfwd=tcp::8080-:80 \
-device ne2k_isa,netdev=net0,iobase=0x300,irq=9
```

`hostfwd=tcp::8080-:80` exposes the guest's port 80 as `localhost:8080` on
the Mac. `ne2k_isa` with `iobase=0x300,irq=9` matches this exact QEMU
build's defaults (confirmed via `-device ne2k_isa,help`) and the packet
driver invocation below.

**Verified working, in order:**
1. `NE2000.COM` copied to guest `C:\` via mtools.
2. Booted with `make run-hdd-net` -- `$SERIAL.SYS`/`TTTERM.SYS` (agent
   terminals) and the new NIC coexist fine, no conflict.
3. `make net-load-driver` runs `NE2000.COM 0x60 9 0x300` in the guest.
   Output confirmed: `Packet driver for NE2000, version 11.4.3`,
   `My Ethernet address is 52:54:00:12:34:56` -- exactly QEMU's default
   NIC MAC, proving the emulated NE2000 and the packet driver are talking.
4. QEMU monitor `info network` confirms `net0: type=user,net=10.0.2.0` --
   matches the static IP already staged in `httpsrv.mtcp.cfg`
   (`10.0.2.15`, gateway `10.0.2.2`).
5. From the host: `nc -zv localhost 8080` succeeds -- the hostfwd listener
   is live and accepting. (Nothing is actually serving on the guest port 80
   yet, so this only proves the QEMU-side plumbing, not an actual HTTP
   response -- that's still blocked on Watcom, see below.)

Everything short of the compiled `HTTPSRV.EXE` itself is now confirmed
working.

## Packet driver

`NE2000.COM` (crynwr-style, 1993, 8,693 bytes) — downloaded and confirmed
as a real DOS `.COM` executable, stored at
`~/repos/dos-containers/vendor/ne2000/NE2000.COM` (source:
`georgpotthast.de/sioux/pktdrv/ne2000.zip`; Crynwr's own site no longer
hosts a plain NE2000 driver, only the unrelated Lance-based NE2100). Load
on the guest with:

```
NE2000.COM 0x60 9 0x300
```

(software interrupt 0x60, IRQ 9, I/O base 0x300 — matches both the QEMU
device flags above and `PACKETINT 0x60` in the runtime config).

## Build recipe (once Open Watcom is built)

```
cd <tcplib source dir, ~/repos/mTCP/src/TCPLIB>
wpp <name>.cpp -0 -mc -DCFG_H="<path to>/httpsrv.cfg" -oh -os -s -zp2 -zpw -we -i=../TCPINC -i=../INCLUDE
```
for each of: `packet arp eth ip tcp tcpsockm udp utils dns timer trace` (the
TCPLIB object list from `APPS/SAMPLE/MAKEFILE`), plus:
```
wasm -0 -mc ipasm.asm
wpp httpsrv.cpp -0 -mc -DCFG_H="httpsrv.cfg" -oh -os -s -zp2 -zpw -we -i=<TCPINC> -i=<INCLUDE>
wlink system dos option map option eliminate option stack=4096 name httpsrv.exe file *.obj
```
`-mc` (compact memory model) matches SAMPLE's `MAKEFILE` — mTCP's buffers
need more than tiny/small model allows. The full object list and exact
flags are also just sitting in `~/repos/mTCP/src/APPS/SAMPLE/MAKEFILE` as a
working reference if anything above needs double-checking against a
newer/different mTCP release.

## `src/httpsrv.cpp`

Written against the real headers (not guessed) — `TcpSocket`/`TcpSocketMgr`
signatures confirmed directly in `TCP.H`/`TCPSOCKM.H` before writing a line
of this. Scope, deliberately minimal for a first working version:

- Listens on port 80, one connection at a time (no concurrent client
  handling — a real multi-client version would track several `TcpSocket*`
  and service all of them each loop pass instead of blocking on one).
- Reads until it sees a full request line (`\n`), ignores everything else
  including headers.
- Always returns the same canned `200 OK` HTML page (no routing, no file
  serving) — introduces itself, names the stack, and dates the kernel it's
  running on for a bit of personality.
- After `send()`-ing, spins the packet-processing loop up to 200 times
  waiting for the socket's `outgoing`/`sent` ring buffers to drain before
  closing — closing immediately after enqueueing risks the FIN reaching the
  client before the response data does, on a stack this simple with no
  automatic linger/drain behavior.
- Ctrl-Break handling matches every other mTCP app's convention (hook
  before `initStack`, `Utils::endStack()` is the only clean exit once the
  timer interrupt is hooked).

**Real, quotable v2 ideas, not built now**: actual file serving from disk,
concurrent multi-client handling (track an array of `TcpSocket*` instead of
one), basic request routing beyond "return the same page for everything",
keep-alive / HTTP/1.1.

## What's left to do (the actual integration step)

Done: QEMU networking flags added and live (`run-hdd-net`), packet driver
deployed and confirmed loading correctly in the guest, host-side hostfwd
path confirmed accepting connections. Remaining, strictly blocked on
Open Watcom's build finishing (checked repeatedly this session, not ready
yet -- `~/repos/open-watcom-v2/rel/armo64/` doesn't exist):

1. Confirm `wpp`/`wasm`/`wlink` exist and work (reuse the existing
   hello-world smoke test from setting up Watcom, no need to redo it).
2. Build TCPLIB once, then `httpsrv.cpp`, per the recipe above. Fix
   whatever the compiler actually complains about — the API calls here were
   written against the real headers, but this hasn't been compiled yet, so
   treat the first build as the real verification step, not this document.
3. Get `HTTPSRV.EXE` and `httpsrv.mtcp.cfg` (renamed to `HTTPSRV.CFG` on
   the 8.3 guest filesystem) onto `C:\` via mtools — same pattern as
   `TIMELOG.COM`/`NE2000.COM`, remember the write-lock rule (stop QEMU
   first, `make tmux-kill` releases it).
4. Boot with `make run-hdd-net`, `make net-load-driver`,
   `SET MTCPCFG=C:\HTTPSRV.CFG`, `HTTPSRV.EXE`.
5. From the Mac: `curl http://localhost:8080/` — that's the actual proof
   this works, not any step before it.
