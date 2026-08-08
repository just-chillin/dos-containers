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

## Build recipe — VERIFIED WORKING end-to-end

Open Watcom finished building; this recipe was actually run and produced a
working `HTTPSRV.EXE` that served real HTTP responses to `curl` on the host.
Two real bugs hit and fixed along the way, both easy to hit again if this is
ever rebuilt from a slightly different starting point:

**Bug 1 — macro quoting.** `CFG_H` gets used inside mTCP's headers as
`#include CFG_H`, so the macro's *value* needs to include literal quote
characters (`"httpsrv.cfg"`, not `httpsrv.cfg`) or the preprocessor sees a
bare unquoted `#include` target and fails with `E054: invalid #include
directive`. Passing `-DCFG_H="httpsrv.cfg"` through `bash -c`/`eval` strips
the quotes before `wpp` ever sees them. Fix: single-quote the whole argument
in the shell so the double quotes survive into argv literally —
`'-DCFG_H="httpsrv.cfg"'` — and don't route it through `eval`.

**Bug 2 — this Watcom build emits `.o`, not `.obj`.** `wlink`'s `file *.obj`
glob (straight from mTCP's own `SAMPLE/MAKEFILE`) then matches nothing.
Fix: rename `*.o` → `*.obj` before linking (or just list the actual `.o`
files explicitly, comma-separated — `wlink`'s `file` directive doesn't
handle a bare space-separated argv list from shell glob expansion well
either way, comma-separation is the reliable form).

```bash
export WATCOM=~/repos/open-watcom-v2/rel
export PATH=$PATH:$WATCOM/armo64
export INCLUDE=$WATCOM/h
export LIB=$WATCOM/lib286

TCP_H=~/repos/mTCP/src/TCPINC
TCP_C=~/repos/mTCP/src/TCPLIB
COMMON_H=~/repos/mTCP/src/INCLUDE

# TCPLIB, once
for f in packet arp eth ip tcp tcpsockm udp utils dns timer trace; do
  wpp "$TCP_C/$f.cpp" -0 -mc '-DCFG_H="httpsrv.cfg"' -oh -os -s -zp2 -zpw -we \
      "-i=$TCP_H" "-i=$COMMON_H"
done
wasm -0 -mc "$TCP_C/ipasm.asm"

# our server
wpp httpsrv.cpp -0 -mc '-DCFG_H="httpsrv.cfg"' -oh -os -s -zp2 -zpw -we \
    "-i=$TCP_H" "-i=$COMMON_H"

# link (rename .o -> .obj first if this build emits .o)
for f in *.o; do mv "$f" "${f%.o}.obj"; done
wlink system dos option map option eliminate option stack=4096 \
    name httpsrv.exe file arp.obj,dns.obj,eth.obj,httpsrv.obj,ip.obj,ipasm.obj,\
packet.obj,tcp.obj,tcpsockm.obj,timer.obj,trace.obj,udp.obj,utils.obj
```

Result: `httpsrv.exe`, 70014 bytes, valid MS-DOS executable. `-mc` (compact
memory model) matches SAMPLE's `MAKEFILE` — mTCP's buffers need more than
tiny/small model allows. Both compile passes were clean (`no warnings, no
errors`) on the first attempt once the quoting was fixed — the earlier
prep work (reading the real `TCP.H`/`TCPSOCKM.H` headers before writing any
code) paid off completely; zero API-mismatch fixes were needed.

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

## Status: DONE, verified end-to-end

Every step below actually happened, in this order, in one session:

1. Open Watcom finished building; smoke test (`wcc`/`wlink` on a trivial
   `hello.c`) confirmed the toolchain works.
2. TCPLIB + `httpsrv.cpp` built clean per the recipe above — zero API fixes
   needed, two build-tooling bugs fixed (macro quoting, `.o` vs `.obj`).
3. `HTTPSRV.EXE` and `httpsrv.mtcp.cfg` (deployed as `HTTPSRV.CFG` on the
   guest's 8.3 filesystem) copied onto `C:\` via mtools, write-lock rule
   observed (`make tmux-kill` first).
4. Booted with `make run-hdd-net`, `make net-load-driver` (packet driver
   loads, reports MAC `52:54:00:12:34:56`), `SET MTCPCFG=C:\HTTPSRV.CFG`,
   `C:\HTTPSRV.EXE` — prints `Listening on port 80. Press Ctrl-Break to
   stop.`
5. From the Mac: `curl -sv http://localhost:8080/` returned a genuine
   `HTTP/1.0 200 OK` with the full canned HTML body. The guest's own console
   simultaneously logged `Connection from 10.0.2.2:54873` — proof the
   request actually reached the DOS program's accept loop, not some
   shortcut in QEMU's NAT layer.

A 1993 multiuser DOS kernel, running under 486-protected-mode emulation on
Apple Silicon, served a real HTTP response over a real (emulated) NIC to a
real `curl` process on the host, via C++ code built with a compiler that was
itself compiled from source in the same session.

**Not built** (genuine v2 ideas, not blockers): concurrent multi-client
handling (currently one connection at a time), real file serving from disk
instead of a canned response, request routing, keep-alive/HTTP/1.1.

## The reverse direction: DOS fetching from the Mac

`hostfwd` (above) only goes one way — guest listens, host connects in. To
have the guest *initiate* a connection out to a service running on the Mac,
QEMU's user-mode networking needs a **`guestfwd`** rule instead, which
proxies guest-initiated connections to an arbitrary host-side command.

```
-netdev user,id=net0,...,guestfwd=tcp:10.0.2.100:80-cmd:nc\ localhost\ 8765
```

- **`10.0.2.100`, not `10.0.2.2`** — `10.0.2.2` is SLIRP's own virtual
  gateway address and is reserved; QEMU rejects it as a `guestfwd` target
  with `Conflicting/invalid host:port in guest forwarding rule`. Any other
  unused address on the guest-visible `/24` works; `10.0.2.100` was picked
  arbitrarily.
- The `cmd:` value is a real shell command, spawned fresh per connection,
  with the guest's TCP stream wired to its stdin/stdout. `nc localhost 8765`
  proxies straight to a plain `python3 -m http.server 8765` running on the
  Mac — no custom glue needed on the host side at all.
- This is set at `-netdev` creation time, same as `hostfwd` — not
  hot-addable via the monitor, a QEMU restart is required to change it.

**Client**: mTCP ships a real, ready-to-use HTTP client, `APPS/HTGET` — no
code needed, just build it. It uses `-ml` (large memory model) in its own
`MAKEFILE`, unlike `httpsrv`'s `-mc` — **Watcom object files built with
different memory models can't be linked together**, so TCPLIB had to be
compiled a second time from the same source, once per model
(`build/httpsrv/` vs `build/htget/`). Otherwise identical build recipe to
`httpsrv` above, substituting `HTGET.CPP`/`HTGET.CFG` and htget's own flag
set (`-oh -ok -ot -s -oa -ei -zp2 -zpw -we -ob -ol+ -oi+`, from its
`MAKEFILE`).

Deployed `HTGET.EXE` + a runtime `HTGET.CFG` (same `PACKETINT`/`IPADDR`/
`GATEWAY` format as `httpsrv.mtcp.cfg`, since both are just mTCP stack
config, not program-specific) via mtools, same as everything else. Real
mistake made and fixed: forgot the runtime `HTGET.CFG` on the first attempt
— `HTGET.EXE` failed immediately with `Config file 'C:\HTGET.CFG' not
found`, a clean, honest error, not a hang or crash.

**Verified working**: `HTGET.EXE http://10.0.2.100/` returned
`Server return code: 200 OK` and printed the Mac server's actual HTML body
on the guest console, confirming the round trip: DOS → packet driver →
QEMU NE2000 emulation → SLIRP → `guestfwd` → `nc` → Python's
`http.server` → back the same way.

**One real, unresolved oddity**: after printing the fetched content,
`HTGET.EXE` printed `End: heap is corrupted!` before returning to a clean
prompt. This is not specific to anything built in this session — it's
mTCP's own `Utils::endStack()` (`TCPLIB/UTILS.CPP`), which unconditionally
runs Watcom's `_heapchk()` on every app's shutdown path and prints exactly
this message if it fails. It fires *after* all real work is done (content
already fetched and displayed, network already torn down) and the process
still returns cleanly to `C:\` — functionally harmless in this run, but a
genuine signal, not nothing. Not yet root-caused; a reasonable first guess
is something specific to this from-source Apple Silicon Watcom build's C
runtime/heap allocator defaults versus whatever the mTCP project's own
official DOS binaries are built and tested against, but that's speculation,
not a confirmed diagnosis. Worth revisiting if a future program's shutdown
behavior looks less clean than this one's did.

## Real internet access, and the TLS wall (or lack thereof)

`guestfwd` (above) is only needed to reach services on the Mac's own
loopback. Genuine outbound internet access needs no special QEMU config at
all — SLIRP's default NAT-out behavior already handles it — but **does**
need a `NAMESERVER` line in the runtime `.cfg` (the `IPADDR`/`GATEWAY`
config alone has no DNS resolver configured). SLIRP provides a built-in DNS
forwarder at **`10.0.2.3`** (a third reserved address in the same family as
the `10.0.2.2` gateway — don't confuse the two).

**mTCP has no TLS/SSL support anywhere in its codebase** (confirmed by
grepping the full source tree) — expected, for a minimal real-mode DOS
stack. The interesting part is that this barely matters in practice:
`HTGET.EXE http://google.com/` gets a real `301` to `http://www.google.com/`
(not straight to `https://`), and fetching *that* gets a genuine
`Server return code: 200 OK` with **15,037 bytes** of the actual, current,
Closure-compiled-JS-heavy Google homepage — plain HTTP still works for at
least this endpoint, no HTTPS enforcement hit. So a client with zero crypto
support, built for an OS from 1993, can still successfully fetch a live 2026
website. `-o <file>` (before the URL, not after — matches the usage string's
`htget [options] <URL>` ordering, argument-order-sensitive despite looking
like it shouldn't be) saves the response instead of dumping it to the
console, which is the only sane way to look at 15KB of minified JS on an
80x25 text console anyway.
