# Multitasking under QEMU emulation

`multitasking.md` covers PC-MOS's task model as a user (`ADDTASK`, `SWITCH`,
`MOS MAP`). `architecture.md` covers the scheduler's guest-side mechanism
from kernel source (TCB/SCB, the timer-tick gate, V86 memory isolation).
Neither asks the question this page answers: what does "two tasks running
concurrently" actually mean when the "hardware" underneath is a single-vCPU
software emulator on a Mac, not a real 386 board? All findings below are
from direct empirical measurement against the live VM plus a source grep,
not assumption.

## There is exactly one thread executing guest instructions

`qemu-system-i386` for this VM is genuinely multi-threaded — confirmed via
`ps -M <pid>`, 5 threads total — but four of them sit at ~0% CPU (monitor
socket, chardev I/O for the two agent-terminal serial ports, management).
**One thread sits pinned at 98-100% CPU continuously**, sampled repeatedly.
That's the TCG (Tiny Code Generator) execution thread: QEMU's software
binary-translation loop that fetches, translates, and executes the guest's
i386 instruction stream. This machine is Apple Silicon; QEMU's HVF
accelerator only applies when guest and host architectures match (ARM-on-ARM
or x86-on-x86), so an i386 guest here gets no hardware-assisted virtualization
at all — pure emulation, one instruction stream, one thread.

Concretely: PC-MOS's "concurrent" tasks are **two layers of time-slicing
stacked on one physical resource**:

1. **Guest layer**: PC-MOS's own preemptive scheduler time-slicing tasks
   against each other (see `architecture.md`'s scheduler section for the
   actual gating mechanism).
2. **Host layer**: macOS's own scheduler giving that one TCG thread whatever
   fraction of one real CPU core it gets, competing against everything else
   on the machine — other apps, other agent forks in this very session,
   etc.

The multitasking demo's proof (overlapping timestamps in `TIME1.TXT`/
`TIME2.TXT`, both tasks showing live in `MOS MAP`) is real and correct
concurrency *at the guest OS's own abstraction level* — genuinely
interleaved execution, not sequential. It is not, and cannot be, parallel
execution on the host in any hardware sense. Both tasks' instructions still
funnel through that single TCG thread, one instruction at a time, exactly as
PC-MOS's own scheduler decides to interleave them.

## The scheduler's clock is a real emulated timer, and it tracks wall time well

PC-MOS ticks its scheduler at 18.2Hz off the PC's standard timer chip
(architecture.md: `MOSNXTSK.ASM`'s maintenance routine, "once every 1/18
second"). QEMU emulates the underlying 8253/8254 PIT and delivers its
IRQ0 to the guest at that same real-world rate — TCG paces this against the
host's actual clock (it is not free-running/uncapped for timer devices; a
free-running guest clock would make 18.2Hz meaningless), which is what lets
guest-side "one second" correspond to something close to one real second.

This is independently verifiable from data already sitting on the disk
image, not just asserted: `TIME1.TXT` (`C:\TIME1.TXT`, still present,
126 lines) logs from `11:07:22.26` to `11:09:25.84` — 125 intervals across
123.58 seconds of *guest* clock time, i.e. **0.9886 seconds average per
interval**. `TIMELOG.COM` sleeps via `INT D4h AH=07h, BX=18` — 18 ticks at
a true 18.2Hz PIT rate is `18 / 18.2 = 0.989` seconds. Measured 0.9886s
against a theoretical 0.989s is essentially exact agreement. That's strong
evidence the emulated PIT is delivering ticks at the correct real-time rate
over a sustained, multi-minute run, not drifting or free-running.

(Aside, not scheduling-related but worth flagging: the same file's FAT
directory-entry modification timestamp reads `2026-08-08 20:05` — a
completely different time-of-day than the `11:07`-`11:09` timestamps
*inside* the file. The guest's own clock and whatever clock stamps FAT
directory entries are evidently not on the same time base in this setup.
Not investigated further here; flagging in case it matters for anything
timestamp-sensitive later.)

## Why a properly-sleeping task should be cheap — and a real complication found

The naive expectation: a task blocked in `WAIT` status (`INT D4h AH=07h`)
should cost the host ~nothing, since PC-MOS's scheduler skips `WAIT` tasks
when dispatching (architecture.md) — no reason to execute that task's
instructions at all while it's parked. Contrast with the documented busy-poll
fallback (`pcmos-api.md`, for hosts where the MOS wait call is unsupported):
a task spinning on `INT 21h AH=2Ch` in a tight loop keeps handing TCG real
instructions to translate and execute the entire time, at genuine host CPU
cost.

**That framing is only half the picture.** The TCG thread was measured
pinned near 100% CPU *continuously*, including while the guest sat mostly
idle at a command prompt with terminal-attached tasks doing nothing — not
just during the earlier busy multitasking demo. Grepping the entire kernel
source tree (`MOSNXTSK.ASM`, `MOSINT28.ASM`, `MOSINT38.ASM`, and a repo-wide
sweep of every kernel `.ASM` file) for the `HLT` instruction finds **zero
uses in actual kernel logic** — the only two hits anywhere are in
`DEBUG.ASM`'s disassembler opcode table (teaching PC-MOS's `DEBUG.COM` how
to *display* an HLT byte if a user program contains one, not executing one
itself).

So PC-MOS's own base idle loop — what runs when literally every task is
blocked — appears to be a pure busy-poll design, like much circa-1993
DOS-adjacent real-mode code written to be portable across clone BIOSes that
didn't reliably support HLT-then-wake-on-interrupt. That means: **the
`INT D4h AH=07h` wait call is real and valuable at the guest-scheduling
level** (it's what makes fair interleaving between tasks possible at all,
and it's why a WAIT task doesn't starve others or occupy PC-MOS's own
dispatch attention) — but it does **not** appear to translate into the
host-level TCG thread actually idling, because the kernel's own fallback
idle path, underneath all the tasks, keeps the CPU busy regardless. A
task properly sleeping is cheap *relative to a task busy-polling* (fewer
total guest instructions retired system-wide), but "PC-MOS is idle" is not
the same as "the host thread is idle" the way it would be on real 1993
hardware with power management, or the way it would be if the base idle
loop used HLT.

This is a genuine, somewhat surprising finding, not the expected result —
flagging it clearly rather than asserting the tidier "sleeping tasks are
free" story that seemed intuitive going in.

## Console switching is orthogonal to scheduling — empirically true, source-level separation not independently re-confirmed here

Observed directly in the multitasking demo: both `TIMELOG.COM` instances
kept incrementing their logs regardless of which task's console was
currently visible via `SWITCH`. The expected explanation, consistent with
architecture.md's TCB/SCB model: which task's virtual screen is currently
painted to the one emulated VGA framebuffer, and which task the active
terminal's keyboard input routes to, is an I/O-routing concern layered on
top of the scheduler — not an input to its dispatch decision. A search for
an explicit source-level assertion of that separation (a dedicated
console-switch routine distinct from the dispatcher) wasn't run down further
in this pass beyond what architecture.md already covers (`MOSNXTSK.ASM`,
`MOSTCB.INC`, `MOSITASK.ASM`) — the empirical evidence stands (we tested it
directly and it held), but treat the *exact* source location of that
separation as unverified-at-this-tier rather than cited fact.

## Corollary: multi-agent serial terminals don't change this picture

Attaching more tasks to independent serial terminals (see
`multi-agent-terminals.md` if present by the time you're reading this, for
the feature itself) doesn't change anything above — it's still the same
single TCG thread running PC-MOS's same scheduler across a larger task set.
More concurrently-busy tasks divide the same finite host CPU budget further;
a properly-sleeping task still contributes ~nothing extra to guest
instruction count (though see the HLT finding above for why the *floor*
isn't zero regardless). Nothing about serial-terminal attachment is special
to the scheduler — `$SERIAL.SYS`-attached tasks are scheduled exactly like
console/background tasks, just with different I/O routing.
