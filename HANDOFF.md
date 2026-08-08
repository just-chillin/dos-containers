# Handoff: C++ Webserver on PC-MOS/386

## Where things stand

Everything is ready except the final compile-deploy-run of the webserver itself. This is now a mechanical integration task.

## Verified working right now

- **Open Watcom v2** built and confirmed working: `~/repos/open-watcom-v2/rel/armo64/{wpp,wasm,wlink}`. Smoke test passed — compiled and linked a trivial `hello.c` to a genuine MS-DOS executable.
  ```bash
  export WATCOM=/Users/corrina/repos/open-watcom-v2/rel
  export PATH=$PATH:$WATCOM/armo64
  export INCLUDE=$WATCOM/h
  export LIB=$WATCOM/lib286
  ```
- **mTCP** (C++ DOS TCP/IP stack) cloned at `~/repos/mTCP`.
- **Webserver source** written at `~/repos/dos-containers/src/httpsrv.cpp` (194 lines, real C++ against mTCP's `TcpSocket` API, modeled on `~/repos/mTCP/APPS/SAMPLE/SAMPLE.CPP`), plus `src/httpsrv.cfg` (compile-time config) and `src/httpsrv.mtcp.cfg` (runtime config, static IP `10.0.2.15`/gateway `10.0.2.2` matching QEMU's default `-netdev user` subnet).
- **Packet driver** staged at `~/repos/dos-containers/vendor/ne2000/NE2000.COM` (crynwr NE2000 driver), already deployed to the guest's `C:\` and verified loading correctly (reports MAC `52:54:00:12:34:56`, QEMU's default).
- **QEMU networking** wired into the Makefile as `NET_FLAGS` / `run-hdd-net`: `-netdev user,id=net0,hostfwd=tcp::8080-:80 -device ne2k_isa,netdev=net0,iobase=0x300,irq=9`. Host-side `nc -zv localhost 8080` confirmed the port-forward listener is live.
- **Multi-agent serial terminals** also live in the same Makefile (`term1`/`term2` targets) — unrelated to the webserver but coexists fine.

## What's left (the actual remaining work)

1. **Build TCPLIB** (mTCP's core library) — object list from `~/repos/mTCP/APPS/FTPSRV/`'s Makefile: `packet arp dns eth ip tcp tcpsockm utils timer ipasm trace udp`. Compile the `.cpp` files with `wpp`, the one `.asm` file (`ipasm.asm`) with `wasm`.
2. **Build `httpsrv.cpp`** against TCPLIB:
   ```bash
   wpp httpsrv.cpp -0 -ml -oh -ok -ot -s -oa -ei -zp2 -zpw -we -ob -ol+ -oi+ \
       -i=<mTCP TCPINC dir> -i=$INCLUDE -DCFG_H="httpsrv.cfg"
   wlink system dos option map option eliminate option stack=4096 \
       name httpsrv.exe file *.obj
   ```
3. **Deploy** `httpsrv.exe` and `httpsrv.mtcp.cfg` to guest `C:\` via mtools (same pattern as `TIMELOG.COM` — stop QEMU first for the write-lock):
   ```bash
   mcopy -i images/pcmos-hdd.img@@32256 -o httpsrv.exe httpsrv.mtcp.cfg ::/
   ```
4. **Boot** with `make run-hdd-net`, at the guest prompt:
   ```
   NE2000.COM 0x60 9 0x300
   HTTPSRV.EXE
   ```
5. **Test** from the host: `curl http://localhost:8080` should return the canned HTML response.

## Reference docs already written

- `wiki/webserver.md` — full architecture + build recipe (same content as above, more detail)
- `wiki/multi-agent-terminals.md` — the serial-terminal infra, if relevant
- `wiki/known-quirks.md` — check this first if something behaves unexpectedly
- `wiki/disk-images.md` — the mtools write-lock and writeback-cache gotchas that will bite you if you're not careful about QEMU process state during deploy

## Known risk areas for whoever does this next

- mTCP's actual API might have small signature differences from what `httpsrv.cpp` assumes — it was written by reading the real headers, but was **never actually compiled or tested** (Watcom wasn't ready yet when it was written). Expect to fix a handful of real compile errors.
- The exact `wpp` flags above are from mTCP's own Makefile for a *different* program (FTPSRV) — verify they're right for a fresh single-file build, don't just trust them blindly.
- CONFIG.SYS on the guest may need adjustment if SMP or memory is tight when adding another loaded driver (NE2000.COM) on top of the multi-agent terminal drivers already configured — check `MOS MAP`/error messages if `ADDTASK`-style memory issues show up.
