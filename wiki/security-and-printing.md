# Security classes, printing/spooling, and file sharing

## Security classes

PC-MOS has **26 security classes, A–Z**, plus a "blank/null" class that
means unrestricted (full access) — this is why the `class` operand in
`ADDTASK` (see `multitasking.md`) defaults to blank: an unclassified task has
full access to everything.

### The access model (from source)

Confirmed in `pcmos386v501/SOURCES/src/kernel/MOSFUTL2.ASM` (`classbits`,
line 386) and the two INT D4h security-check functions in `MOSINT38.ASM`:

- Each task's TCB carries a **class-permission bitmap** (`tcbcmap`): 2 bits
  per class letter, 4 classes packed per byte, giving each of the 26 classes
  an access level **0–3** for that task. `3` = full access; lower values are
  presumably graduated restriction (the exact meaning of 0/1/2 isn't spelled
  out in the source comments available — only that `3` is checked as the
  "full access" threshold everywhere it's used).
- **`INT D4h AH=2Eh`** — check partition security access. `BX`=task id (`-1`
  = current task). A task always has access to itself; checking another task
  looks up that task's own class via `classlvl` and requires level 3.
- **`INT D4h AH=2Fh`** — check class security access. `BX`=task id, and the
  class to check comes from `tcl`. Same level-3 threshold.
- File/directory access checks (`MOSFUN0F.ASM`, `MOSFUTIL.ASM`,
  `MOSFUN39.ASM`) all call the same `classlvl` routine — e.g.
  `MOSFUN39.ASM:1718`, commented `; must have read/write access to dir entry`.
  So the same class-bitmap mechanism gates both inter-task access checks and
  file/directory access.

### User-facing commands

- **`.CLASS dirname c`** — assign/change a directory's security class to
  letter `c`. Once you set a directory to a class you don't have access to,
  *you* lose access to it too (per HELP.TXT — a real footgun to be careful
  of). To (re)classify a single *file* rather than a directory, you have to
  use `.COPY`, not `.CLASS`.
- **`.CLASS pd`** — with no `dirname`, changes/displays the **current
  partition's own class** (`p`) and the **current user's default output
  class** (`d`) instead. Use `*` in either position to just display the
  current value without changing it; use `_` to delete/clear a class. The
  partition class here is the same one originally set via `ADDTASK`'s
  `class` operand.
- **`.FILEMODE {+R|-R|+A|-A} filename`** — a different, simpler thing: DOS's
  ordinary read-only/archive file *attributes*, not the class-security
  system. `+R`/`-R` toggle read-only; `+A`/`-A` toggle the archive bit (used
  by `.EXPORT` to track what's changed since last export). `.DIR` shows
  these as trailing `R`/`*` markers. Wildcards allowed.

### `SFT.COM` is a stub, not a real tool

Extracted and checked directly: `SFT.COM` in `C:\PCMOS` contains only two
strings — `SFT Fake Version 1.00 (910624)` and `$NOT on PC-MOS`. It's a
**compatibility shim**, not a functional System-File-Table inspector —
almost certainly present so that DOS software expecting to find/probe
`SFT.COM` (some period database/network software did this, e.g. Novell or
SHARE-adjacent tooling) doesn't fail outright when it looks for it, since
PC-MOS has its own native file-sharing model and doesn't need a real one.
Don't expect it to do anything useful if invoked directly.

## Printing and spooling

This is a real subsystem, not just a couple of flags — see
`pcmos386v501/DOCS/advanced/advsysman/PCMOS-Ch7.pdf` ("MOS-ASM" chapter 7)
for the full picture; HELP.TXT's own `.SPOOL`/`.PRINT` entries defer to it
("See your User Guide for an explanation of the optional operands") and are
not sufficient on their own.

### The model

- **`.SPOOL`**, run in a task, loads a TSR that intercepts that task's
  printer (LPT) output and redirects it to a **spool file** in a directory
  (default `C:\SPOOL`) instead of a real printer.
- **`.PRINT`**, run in a *different, dedicated* task, watches that same
  directory, picks up spool files, and actually sends them to a physical
  printer. **`.PRINT` and `.SPOOL` must never be invoked in the same
  partition** (HELP.TXT is explicit about this, twice).
- This lets N tasks all "print" concurrently without contending for the
  physical printer directly — their output just becomes files, and one
  dedicated printer task drains the queue.

### Spool file naming: Disposition + Priority + Class

A spool file's 3-character extension encodes its handling:
- **1st char = Disposition** — what happens to the file after it prints.
  Confirmed values: `N` = normal (print then presumably delete/deactivate),
  `H` = hold (PRINT ignores it, letting you inspect/edit before releasing
  it). The full enumerated set of disposition letters isn't spelled out in
  the extracted text — treat `N`/`H` as the two confirmed values, don't
  assume others.
- **2nd char = Priority** — controls print ordering among queued files.
- **3rd char = Class** — one of the 26 class letters (independent concept
  from the security-class system above, despite reusing the same A–Z
  letter space) — used to route files to *particular printers* when running
  multiple print queues. Three supported topologies, per the manual:
  1. One `.PRINT` task, multiple classes, routes different classes to
     different printers itself — only one printer active at a time.
  2. Multiple `.PRINT` tasks all watching **one shared directory**, each
     filtering by a distinct class letter to avoid two PRINT tasks grabbing
     the same file.
  3. Multiple `.PRINT` tasks, each watching its **own directory** — no class
     conflict possible, but the SPOOL→directory assignment is fixed at
     SPOOL-load time (can't be changed dynamically the way class can be, via
     the spooler's popup menu).

### Command syntax

```
.SPOOL {[/Nm] [path] [/Sc] [/Kxxxx]} {[d[p[c]]] [/Tnnnn] [/LPTx]}
.SPOOL OFF                              ; unload the spooler TSR

.PRINT [path] {[/FF|NOFF] /class[lpt[lines]]} /T=nn /P=x
```
The individual flag meanings beyond what's above (`/Nm`, `/Sc`, `/Kxxxx`,
`/Tnnnn`, `/FF`/`NOFF`, `/T=nn`, `/P=x`) are documented in
`PCMOS-Ch7.pdf`/the User Guide in more granular detail than was worth fully
transcribing here — read that PDF directly if you need to actually construct
a non-trivial SPOOL/PRINT invocation; this page covers the *model*, not
every flag.

### Printer contention across tasks

- **`.MOSADM HOLD task LPTx {nnnn}`** — reserve a printer for a specific task
  for `nnnn` seconds, so other tasks' output doesn't interleave with a job
  in progress.
- **`MOS ROUTE LPTx TO LPTy`** (or `TO COMn`) — redirect a logical printer
  device to a different physical port/device system-wide, e.g.
  `MOS ROUTE LPT1 TO COM5` to send "LPT1" output over a serial port, or
  `MOS ROUTE LPT2 TO LPT2` to cancel a previous redirection back to normal.
  Useful for apps hardcoded to a specific LPT number that don't actually
  match your physical setup.

## File sharing / locking

PC-MOS has file sharing built into the kernel (there's no separate
`SHARE.EXE` to load, unlike stock MS-DOS) — already noted from direct
observation in `disk-images.md` and `multitasking.md`: a second task trying
to open a file that another task holds open gets `File lock conflict`.

The actual mechanism is the standard DOS `INT 21h AH=3Dh` open-mode byte,
which `pcmos-api.md` documents at the field level. The share-deny bits
(bits 6–4 of `AL`) are the relevant piece for concurrent access:

| Share mode (bits 6-4) | Meaning |
|---|---|
| `000` | Compatibility mode — no other process may open the file at all while this handle is open, in any mode (the strictest, and the DOS default many programs use without thinking about it) |
| `001` | Deny all — other opens fail, even for read |
| `010` | Deny write — others may open for read only |
| `011` | Deny read — others may open for write only |
| `100` | Deny none — others may open for read and/or write freely |

`TIMELOG.COM` (see `multitasking.md`, `pcmos-api.md`) used the plain
`AH=3Ch` create call, which defaults to compatibility-mode sharing — that's
exactly why a second task's `TYPE` against a file the first task still had
open for writing failed with a lock conflict. Opening with an explicit
deny-none mode (`AL` share bits `100`) would allow concurrent read access
while a writer still has the file open, at the cost of the reader possibly
seeing a half-written line.

`FILEMODE.COM`'s read-only attribute (above) is a completely separate,
coarser mechanism — it's a static per-file flag, not a live lock tied to an
open handle.
