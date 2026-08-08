# CONFIG.SYS

## The directives that matter for multitasking

| Directive | Meaning |
|---|---|
| `MEMDEV=path\$386.SYS` | Loads the 386 memory manager. Required for any task memory above the base 640K. Use `$386.SYS` on a QEMU 386/486 VM. (Other variants exist for real period hardware: `$286N.SYS`, `$GIZMO.SYS`, `$CHARGE.SYS`, `$ALL.SYS` — irrelevant here.) |
| `SMPSIZE=nnnK` (or bare `nnn`, treated as KB) | System Memory Pool — fixed memory MOS uses to supervise all tasks. Defaults to 64K if omitted. **This is the thing that actually gates how many tasks you can add** — undersize it and `ADDTASK` fails with `Insufficient System Memory Pool (SMP) available`. Max 440K (with relocation) / 360K (without). |
| `SLICE=nnn` | Scheduler time-tick allocation per task, 1–255, default 1 (~1/18s). `SLICE=0` disables time-slicing entirely — don't do this if you want preemption. |
| `DEVICE=path\UPDAT501.SYS` | The v5.01 patch loader. Was in the original install's `CONFIG.SYS` before any of our changes — keep it. |
| `FREEMEM=` / `VTYPE=` | Control how much upper-memory/video-memory space is available for task memory (affects max single-task size, ~550-640K typical). Not needed for a couple of small background tasks; matters once you're pushing task-size limits. |
| `CACHE=size,unit,firstw,lastw,drives` | Disk cache. If `firstw`/`lastw` (write-delay timers) are both `0`, write caching is effectively off even though the cache is sized — that's what the installed default (`CACHE=64,2,0,0,C`) does. |

## What ACU's "Expected # of tasks" field actually does

It does **not** create any task directive — CONFIG.SYS has no concept of
tasks at all (they're created at runtime via `ADDTASK`, see
`multitasking.md`). The field only feeds ACU's own SMP-sizing arithmetic:

```
base_SMP  = 32 + (max_tasks * 5)
total_SMP = base_SMP + additional_SMP_field
```

So "Expected # of tasks: 1" (the installer's default) produces `SMPSIZE=37`
— sized for exactly one task, i.e. no room for `ADDTASK` to create anything
else. This is why the first `ADDTASK` after a fresh install needs a manually
bumped `SMPSIZE` first.

ACU only offers 1/5/12/25 as selectable task-count values in its own menu
(not free-entry), with "Additional SMP" as a separate 0–128K-in-16K-steps
field for headroom beyond the formula.

## ACU's CONFIG.SYS header comment

ACU stamps a header on any file it writes:

```
;+ This configuration file created by TSL Auto Configuration Utility.
;+ Do NOT remove or modify this file heading.
;+ Built:  <date> @ <time>
;+
;+ CONFIG-INFO: MAX-TASKS=<n>
;+ CONFIG-INFO: SYSPATH=C:\PCMOS
```

It round-trips its own settings from these comments on reload, and preserves
any lines it doesn't recognize — so hand-editing `SMPSIZE=` directly (rather
than fighting the ACU TUI, see `driving-the-guest.md`'s scancode section) is
both faster and safe; ACU won't clobber it next time you open the tool, though
the `MAX-TASKS=` comment will now be out of sync with reality until you also
update it (cosmetic only — it's not read by anything except ACU's own UI).

## Backups

ACU automatically writes the previous `CONFIG.SYS` to `CONFIG.BAK` before
overwriting — worth checking if you're not sure what the last-known-good state
was.

## A real quirk: ACU's "Abandon Changes" doesn't always abandon

Observed directly: navigating "Edit MOS Parameters" → viewing (not editing)
"Miscellaneous Options" → backing out via ESC → confirming "NO" to "Save
Changes to Configuration?" still resulted in `CONFIG.SYS` being rewritten
(with a "Save Complete" dialog). Nothing was actually lost in this instance —
ACU had in fact usefully added `MEMDEV=$386.SYS` in the process, which we
wanted anyway — but don't assume "NO" at that prompt guarantees the file is
untouched. Verify by reading `CONFIG.SYS` back out afterward (see
`disk-images.md` for the host-side read method) rather than trusting the UI's
own confirmation.
