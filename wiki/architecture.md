# Kernel architecture

Internals-focused companion to `multitasking.md` (user-facing: ADDTASK,
SWITCH, MOS MAP) and `pcmos-api.md` (INT D4h function surface). This page is
about the mechanisms underneath those — how a "task" is actually represented
in memory and how preemption actually happens, sourced directly from
`pcmos386v501/SOURCES/src/kernel/`.

**A note on reading this source with standard tools**: several kernel `.ASM`
files contain CP437 box-drawing characters in comment banners (the same
character set that causes the terminal-rendering issues documented in
`terminal-encoding.md`). Under a UTF-8 locale, `grep`/`awk` can silently
choke or truncate output on these bytes with no visible error. Read the file
byte-by-byte with an explicit `latin1` decode (Python: `open(path,
'rb').read().decode('latin1')`) rather than trusting `grep -n` to find
everything — this was confirmed directly (`awk` died mid-file on
`MOSINT38.ASM` with a `towc: multibyte conversion failure`, silently
returning partial results before that point).

## Two core data structures

**SCB (System Control Block)** — one per system, a singleton. Defined in
`MOSSCBDF.INC`. Holds the linked-list heads for all tasks
(`scbtcbpf`/`scbtcbpl`, first/last TCB pointers), and critically, three
separate "current task" pointers that are *not* always the same task:
- `scbtcbpc` — the task whose **context** is currently loaded (whose stack
  segment is active).
- `scbtcbpv` — the task **visible** at the console (what you see on screen).
- `scbtcbps` — the task currently being **switched in** (mid-transition).

The fact that these are three distinct fields, not one, is itself
informative: PC-MOS explicitly supports the visible task and the
context-executing task being different (e.g. mid-switch), and code across
the kernel checks `scbtcbpc <> scbtcbps` to detect "am I in the middle of a
context switch right now" — see `chkslice` below.

**TCB (Task Control Block)** — one per task, `MOSTCB.INC` (765 lines,
`tcblen equ $-tcbstart` at the end gives the real struct size). This is
*not* a lightweight descriptor — it's a substantial per-task blob that
includes:
- Linked-list pointers to the next/previous TCB (`tcbtcbpn`/`tcbtcbpp`) —
  tasks are a doubly-linked list hanging off the SCB, not an array.
  There's also a *separate* priority-ordered link (`tcbpripn`, "link to next
  task in priority order") — the scheduler apparently walks tasks in two
  different orders depending on what it's doing.
- Scheduling fields: `tcbpri` (priority, default 2), `tcbslice` (configured
  slice length, default 1 tick), `tcbslcnt` ("each task's slice counter" —
  the live countdown, distinct from the configured `tcbslice`), `tcbwait`
  (wait-state flags), `tcbpoll` (address of a polling routine to resolve a
  wait — this is the mechanism behind INT D4h AH=07h/0Fh's `0x80` "call
  user poll routine" bit).
- Its own **stack**, inline at the end of the struct (`tcbminstk`, 1500
  bytes, comment: "stack must always be the last item in the tcb, this is
  to allow for variable size stacks"). Each task's TCB *is* its stack
  segment.
- Full **video state**: mode, page, cursor positions for 4 pages, palette,
  video-RAM save handle. This is the mechanism behind "each task keeps its
  own persistent virtual screen" (observed behavior, documented in
  `driving-the-guest.md`) — it's not simulated by redrawing, the previous
  screen content is genuinely saved per-task.
- Its own **file I/O state**: pointer to its task file block chain, current
  directory block, DTA, PSP (`tcbpsp`, pinned at a hardcoded offset `2deh`
  for Windows/286 2.11 compatibility — the source has a build-time assertion
  for this, `.err` if the offset ever drifts).
- Its own **keyboard buffer**, IRQ intercept vectors (per-IRQ, 5 levels
  deep), and a "class permission map" (`tcbcmap`, 2 bits × 26 letters —
  the actual bit-level encoding behind the `class` operand in `ADDTASK`).

The practical upshot: a PC-MOS "task" is much closer to a real lightweight
process (its own stack, own file table, own video buffer, own keyboard
state, own IRQ vector table) than to a cooperative overlay — which is
consistent with it surviving genuine concurrent execution cleanly, as
observed in the `TIMELOG.COM` demo.

## Boot flow

`INIT.ASM` / `MOSINIT.ASM` / `MOSINIT2.ASM`. The CONFIG.SYS-relevant part is
`procnfg` (`MOSINIT2.ASM:1084`), which reads the file (`readcnf`,
`MOSINIT2.ASM:2307`) and dispatches each line to a per-directive handler —
confirmed by name, one proc per keyword: `pcbrek` (BREAK), `pccnty`
(COUNTRY), `pcdevc` (DEVICE), `pc8087` (8087/80287/80387), `pcfree`
(FREEMEM), `pcheps` (SMPSIZE — see `config-sys.md` for the actual sizing
arithmetic this implements), `pcmmdv`/`pcmmvd` (MEMDEV/MMVID), `pcslic`
(SLICE), `pcshel` (SHELL), `pcuser` (USERFILE), `pcvtype` (VTYPE), `pcdisksw`
(DISKSW), `pckbrate`/`pckbbios` (KBRATE/KBBIOS), `pcldrive` (LASTDRIVE),
`pcdosver` (DOSVER). This is a straightforward line-by-line dispatch table,
not a general parser — each directive is its own hand-written routine.

Task 0 (the host/console partition) is created through the same task-init
path as any `ADDTASK`ed task (see below) — there's no separate "boot task"
code path, task 0 is just the first entry in the TCB chain, created during
init instead of by a later `ADDTASK` command.

## Task creation: `mositask` (`MOSITASK.ASM:601`)

The actual implementation behind `ADDTASK`. Given a TCB already allocated
and cleared (by INT D4h AH=00, now largely superseded — modern `ADDTASK.COM`
does its own allocation, see the source for specifics if needed) and a
pointer to the startup batch filename string:

1. `inittcb` sets constant/default TCB fields.
2. Determines the command processor to load: for task 0 (foreground, checked
   via `scbtcbpf == scbtcbpl`, i.e. "is this the only/first task"), uses
   `scbshell` (the CONFIG.SYS `SHELL=` value or its default). For any
   background task, calls `findcomspec` — **searches the calling task's
   environment for a `COMSPEC=` string**. This is the source-level
   confirmation of something observed empirically: a task's startup batch
   file runs in a fresh environment that does not inherit the launching
   task's `PATH=`, but it does specifically go looking for `COMSPEC=` to
   find `COMMAND.COM` — two different inheritance rules for two different
   variables, not "the environment is copied" or "the environment is empty."
3. Opens the command processor read-only as a sanity check
   (`3D00h`/read-open) before committing to anything else — errors here
   abort cleanly with nothing allocated yet.
4. `setbegend` computes `tcbbegad`/`tcbendad` — the task's memory address
   range. **This range is what the scheduler later uses to decide whether
   it's safe to preempt** (see `chkslice` below) — it's not just
   bookkeeping, it's load-bearing for the scheduling algorithm.

## The scheduler: how preemption is actually gated

This is the mechanically interesting part, and it explains something that
might otherwise look surprising: how can 16-bit real-mode DOS-compatible
software be preemptively multitasked at all, given that DOS itself and BIOS
routines are famously **not reentrant**? Naive timer-driven preemption would
eventually interrupt code mid-way through a non-reentrant DOS/BIOS call and
corrupt kernel state.

PC-MOS's answer, found in `MOSNXTSK.ASM`:

**The timer ISR** (`lidtint08`, `MOSNXTSK.ASM:1256`) hooks IRQ0. Every tick,
after chaining to the previous INT 8 handler (BIOS clock update etc. — with
its own careful safety checks about whether it's safe to call the
intercepted handler at all, see `li8a`/`li8b`), it does the actual slice
accounting:
```asm
mov es,[scbtcbpc]
cmp byte ptr [tcbslcnt],0
je li8f
dec [tcbslcnt]        ; tcbslcnt is each task's slice counter.
jnz li8g
li8f:
mov ax,[bp+4]          ; the CS of the code that was interrupted
call chkslice
li8g:
call userpoll
```
So: decrement the *current* task's live slice counter every tick; only once
it hits zero does it even consider a switch, by calling `chkslice`.

**`chkslice`** (`MOSNXTSK.ASM:1179`) is a chain of safety gates, not a direct
switch:
```asm
cmp [tcbbegad],0          ; has this task's memory range been set up yet?
je  mosi8x                ; no -> don't switch
cmp ax,[tcbbegad]         ; is the interrupted CS below the task's memory?
jb  mosi8x                ; yes -> we're not in task code, don't switch
cmp ax,[tcbendad]         ; is the interrupted CS above the task's memory?
jae mosi8x                ; yes -> not in task code, don't switch
; ... also checks scbinmos, scbinirq, scbttrap1/2 flags ...
call mossaver              ; only now: actually save context and pick next
call mosrestore
```
**A task switch only happens if the code that got interrupted was provably
executing inside that task's own memory range** (`CS` between
`tcbbegad`/`tcbendad`), and not inside the MOS kernel, not inside a serial
IRQ handler, not mid-way through a non-interruptable I/O sequence to the
timer/counter chip. If the timer tick lands while execution is inside kernel
code (which it very often will, since DOS API calls are frequent), the
switch is simply deferred to a later tick — it doesn't force a switch and
doesn't corrupt anything, it just waits for a tick where the interrupted
context is safely inside task-owned code.

This connects directly to the API dispatcher: `mosint38`
(`MOSINT38.ASM:603`, the actual INT D4h/38h entry point) calls
`incinmos`/sets nesting flags around every system call
(`MOSINT38.ASM:646-647`, `mos38xx: call incinmos / inc [tcbnest]`, mirrored
by `decinmos` on the way out) — the same `scbinmos`-style flag that
`chkslice` checks. **Being inside any INT D4h call makes you unswitchable
until you leave it.** That's the actual mechanism, not just a documentation
convention — "the scheduler is preemptive" (stated plainly in
`multitasking.md`) means "preemptive between task-owned instructions,"
which in practice is nearly all the time for a normal program, but never
mid-syscall.

## The API dispatcher itself

`mosint38` (`MOSINT38.ASM:603`), the real entry point behind both INT 38h
and INT D4h:

1. `AH=15h` is special-cased to an immediate `iret` — a pure hook point,
   confirmed by the source comment as being for LAN software, not a real
   function.
2. **Non-saver fast path**: a linear byte scan (`repne scasb`) against a
   table `nsf_tbl` of function numbers (the ones documented in
   `pcmos-api.md` as bypassing the "saver" layer: `14h, 25h, 26h, 27h, 28h,
   29h, 2ah`). If `AH` matches, it jumps directly into that function via a
   parallel offset table `nsf_ofs`, **skipping the entire
   `mossaver`/context-switch-safety dance below**. These are presumably fast
   read-only queries (get selector addresses, check flags) where the
   overhead of a full context save would dominate the actual work.
3. **Normal path**: switch `DS` to the current task's TCB
   (`mgetscb`/`scbtcbpc`), set `tcbd40f` if `AH=0Fh` (the flag that makes
   function 0Fh's wait honor force-wake, per `pcmos-api.md`), call
   `incinmos`, increment the reentrancy nest counter, call `mossaver` (the
   actual context save — this is the real preemption-safety boundary
   described above), then dispatch through `vct38` — a flat jump table,
   `AH` doubled as a word index, bounds-checked against `lnvct38` (out of
   range or a zero table entry both produce "invalid function code" with
   carry set — this is the source of the exact error behavior noted in
   `driving-the-guest.md`/elsewhere for out-of-range function calls). After
   the function returns: `mosrestore`, decrement nest, `decinmos`, `iret`.

So the function table documented at the API level in `pcmos-api.md` is
implemented as a genuinely flat, bounds-checked jump table — not a cascade
of `cmp`/`je`, and not virtualized/polymorphic in any way. Function numbers
are real array indices.

## Memory management: `$386.SYS` runs tasks in Virtual-8086 mode

Confirmed directly in `pcmos386v501/SOURCES/src/kernel/_386.ASM` (9735
lines): task context save areas are explicitly labeled `ncastack`/`ncairegs`
— **"v86 stack"**, **"v86 flags,di,si,dx,ax,bx,cx,es,ds,bp"**. This is the
concrete meaning behind the boot banner's "486 Protected mode and paging are
now active" line: the *kernel* runs the CPU in real 32-bit protected mode
(ring 0), but each **task** runs inside a Virtual-8086 mode sandbox — the
same architectural trick used by EMM386/QEMM-class memory managers and
later by Windows 3.x/9x's "DOS box." This is what lets unmodified real-mode
16-bit DOS software (segmented addressing, `INT` calls, direct hardware
access assumptions) run completely unmodified while still giving the
supervisor real memory protection: `vprotect` (`_386.ASM:1595`, MEMDEV API
function `06h`) uses page-level write protection so that a write to
protected memory raises `INT 6`, which the kernel intercepts and reports
with the offending `CS:IP` — i.e. **paging is used for protection
enforcement, not for giving tasks more than 1MB of flat address space each**.
Each task still lives in a real-mode-style segmented world; paging is the
policeman, not the address space extender.

This also explains the earlier practical finding that `MEMDEV=` (loading
`$386.SYS`) is a hard prerequisite for `ADDTASK`ing memory above the base
640K (`config-sys.md`/`multitasking.md`): without a memory manager loaded,
there's no V86-mode supervisor to sandbox additional tasks into, so
everything is stuck sharing the single real-mode address space task 0 boots
into.
