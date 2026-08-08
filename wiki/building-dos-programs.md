# Building DOS programs

## The in-repo toolchain can't run on this host

`pcmos386v501/BIN/` has a full period MS C + MASM + LINK toolchain
(`CL.EXE`, `C1.EXE`/`C2.EXE`/`C3.EXE`, `MASM.EXE`, `LINK.EXE`,
`EXE2BIN.EXE`, etc.) — but these are all 16-bit DOS executables. They need an
actual DOS environment to run, and this project's own build (`build.sh`,
`SOURCES/src/MAKEMOS.BAT`) is written around **dosemu2**, which has no macOS
build (Linux-only, installed from a PPA in CI). No DOSBox/dosemu/Wine was
installed on this host either. So: can't use the repo's own toolchain
directly on macOS.

## What actually works: nasm, cross-assembling on the host

```
brew install nasm mtools
nasm -f bin program.asm -o PROGRAM.COM
```

`-f bin` with `org 0x100` at the top of the source produces a flat binary
that's already a valid `.COM` file — no linker step needed. This is how
`src/timelog.asm` → `TIMELOG.COM` was built.

Then get it onto the guest's C: drive with mtools (see `disk-images.md` for
the full recipe — writes directly into the disk image at the partition
offset, no floppy-swapping needed, as long as QEMU isn't holding the file
open).

### nasm gotchas specific to this small a program

- **8086 `Jcc`/`JCXZ` are short-jump only** (±127 bytes). A program this size
  can easily exceed that range between a conditional check and its handler.
  Nasm will error `short jump is out of range` at assemble time — fix by
  inverting the condition into a short jump to a local label that then does
  an unconditional near `jmp` to the real target, rather than trying to make
  the conditional itself reach.
- **Label scoping**: nasm treats `label:` following a `.sublabel:` as
  implicitly starting a new local-label scope for anything indented with a
  leading dot after it. If error handlers/exit paths are placed textually
  after another top-level label (e.g. after `main_loop:`), references to
  `.no_name` etc. from *before* that point silently resolve to the wrong
  scope, producing confusing "changed during code generation" errors on a
  second pass. Fix: give shared exit/error labels real top-level names (no
  leading dot) rather than relying on them being implicitly scoped correctly
  from a distant call site.

## What would work but wasn't needed here: Open Watcom

For anything beyond trivial assembly, [Open Watcom v2](https://github.com/open-watcom/open-watcom-v2)
is a legitimate, still-maintained C/C++ cross-compiler with real 16-bit
real-mode DOS target support, buildable from source on Apple Silicon macOS
(`OWTOOLS=CLANG ./build.sh && ./build.sh rel`, binaries land in
`rel/armo64`). No prebuilt macOS binary is published (only Linux/Windows/OS2/DOS
in their release assets) — building it is compiling an entire compiler suite
from source, so budget real time for it. Confirmed compile/link invocation
once built:
```
wcc -0 -s hello.c              ; -0: 8086 target, -s: no stack checking
wlink name hello.exe system dos file hello.o
```
Reach for this over hand-written assembly once a program needs real data
structures, isn't tiny, or you'd rather write it in C than 8086 assembly.
