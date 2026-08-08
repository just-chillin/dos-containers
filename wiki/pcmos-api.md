# PC-MOS API (INT D4h)

PC-MOS/386's own system calls live behind software interrupt **`INT D4h`**
(also aliased at the older `INT 38h` — both land on the same handler; use
D4h). This is on top of, not a replacement for, standard DOS `INT 21h` calls,
which PC-MOS implements compatibly.

Source: the kernel dispatcher and function bodies in
`pcmos386v501/SOURCES/src/kernel/MOSINT38.ASM`, confirmed by reading the
actual assembly (not just docs — a couple of documented functions turned out
to be dead stubs in v5.01, see below).

## The sleep call — the important one

```
AH = 07h            ; wait for event
AL = 02h            ; wait-for-timer-ticks bit (see bitmask below)
BX = tick count      ; 18.2 ticks/second, so BX=18 ≈ 1 second
INT D4h
```

This **deschedules the task** properly (shows as `WAIT` in `MOS MAP`) rather
than burning its timeslice — confirmed empirically in the multitasking demo,
where a 1-second-interval logger showed `WAIT` status between writes the
whole time it ran.

`AL` is a bitmask, OR together what you're waiting for:
```
1   = wait for keystroke
2   = wait for timer ticks   <- what we use
4   = wait for hardware interrupt
8   = wait for serial port change
0x80 = wait, call a user-supplied poll routine
```
`AL=0` waits forever until another task explicitly wakes you — don't use
that for a simple timed sleep. Don't OR in bit 0 (keystroke) unless you
specifically want a keypress to cut the sleep short.

Constraints: `BX=0` with the timer bit set is an error (invalid parameter,
carry set). Max ~65535 ticks (~1 hour) since BX is 16-bit. Clobbers AX, BX,
CX, DX, SI, DI, ES.

**Fallback for plain DOS / if this call is ever unsupported**: it returns
carry set if unsupported. Fall back to polling `INT 21h AH=2Ch` (get time)
until the seconds field changes. Not ideal (busy-waits, though the preemptive
scheduler means it can't starve other tasks — see `multitasking.md`), but
correct.

### Dead ends noted so as not to re-discover them

- **`INT D4h AH=06h`** — old docs describe this as "time wait", but in the
  v5.01 source it's literally just `ret`. A no-op. Don't use it.
- **`INT 15h AH=86h`** (BIOS wait) — PC-MOS does **not** intercept this; it
  falls through to the raw BIOS, which busy-waits/HLTs and hogs your
  timeslice under the hypervisor. Avoid.
- **`INT 28h`** (DOS idle) — PC-MOS does hook this, but it only actually
  sleeps on every 3rd invocation, for a fixed ~6 ticks, and wakes on any
  keystroke. Usable as a crude last-resort yield, not a real timed sleep.
- **`INT 2Fh AX=1680h`** (the standard Windows/DPMI "release timeslice"
  call) — genuinely supported as a pure yield, but it's a yield, not a timed
  sleep. Could be layered with clock-polling as a portable alternative to
  `INT D4h`, not needed here.

## Other useful INT D4h functions

- **`AH=19h`** → current task's ID in `BX`. Used in `TIMELOG.COM` to stamp
  each log line with which task wrote it, so two instances' output is
  distinguishable even if they ever shared a file.
- **`AH=1Ah`** → read/set/exchange task priority (mirrors `MOSADM PRI`).
- **`AH=1Bh`** → read/set/exchange task time slice (mirrors `MOSADM SLICE`).
- **`AH=02h`** → current SCB (system control block) segment in `ES:BX`.
- **`AH=04h`, `BX=-1`** → current TCB (task control block) segment in `ES`.

Full function table (00h–31h) is documented in the module header of
`MOSINT38.ASM` if you need something beyond the above — grep it rather than
trusting secondary sources, since (as the dead-ends above show) documentation
and shipped behavior have drifted in at least a couple of spots.

## Standard DOS calls used alongside it

All confirmed present and standard in the `INT 21h` dispatch table
(`MOSFUN00.ASM`, `MOSFUN39.ASM`):

- `AH=2Ch` get time → `CH`=hour, `CL`=min, `DH`=sec, `DL`=1/100ths.
- `AH=3Ch` create file, `AH=3Dh` open, `AH=3Eh` close.
- `AH=40h` write, `AH=42h` lseek (`AL=2` seeks to end — use before each
  append-write if multiple writers might touch the file, though PC-MOS's own
  file locking will reject truly concurrent writers anyway — see
  `disk-images.md`).
- `AH=09h` print `$`-terminated string, `AH=0Ah` buffered line input,
  `AH=0Bh` check-keystroke-status (non-blocking — this is what `TIMELOG.COM`
  polls each loop to know when to stop; see the keystroke-eating gotcha in
  `driving-the-guest.md`).
- PSP command tail is completely standard: length byte at `0x80`, text at
  `0x81`, leading space, no terminator beyond the length.
