# Installing PC-MOS from scratch

The full flow used to go from a blank virtual hard disk to a booted, usable
PC-MOS/386 system, in case it needs repeating (e.g. a fresh `images/` after
`make clean`).

## 1. Create the blank disk and boot the installer floppy

```
make hdd          # creates images/pcmos-hdd.img, 500MB raw, blank
make run-curses   # boots pcmos386v501/IMAGES/v501/1_main.img (-boot a)
```

The floppy autoboots straight into the PC-MOS installer.

## 2. Partition with HDSETUP

The installer runs `HDSETUP` for you as part of the flow. Key screens, driven
via `tmux-send`/`tmux-read` (see `driving-the-guest.md` for the scancode
gotcha — function keys like `F3` work directly, arrow-key navigation does
not):

- "Is this the first time you've seen this screen..." → **Y** the first
  time, **N** on the repeat after a reboot.
- Backup warning → **Y** to proceed (irrelevant for a fresh virtual disk).
- Installation option menu → **1**, "Install PC-MOS on a NEW system", for a
  blank disk.
- "Delete all partitions on all drives?" → **Y** (only affects the one
  virtual disk attached to this QEMU instance — see the reassurance note
  below).
- Partition editor: **F3** to add a primary partition, type the size in MB
  (e.g. `499` for a ~500MB disk) + Enter to accept, **Esc** to finish, **Y**
  to write changes to disk.
- "Prepare system for reboot and press any key" → any key. Reboots
  automatically back into the installer's next phase.

## 3. Format and copy system files

- "Do you wish to format Drive C:?" → **Y**, then confirm the data-loss
  warning → **Y**.
- Boot drive confirmation (only one bootable partition exists) → any key.
- "\PCMOS" as the system directory → **Y** (the default, and what all our
  paths assume).
- **"Insert the AUXILIARY Diskette into Drive A"** → this is where you swap
  floppies via the QEMU monitor rather than physically:
  ```
  make swap-aux
  ```
  (swaps to `2_additional.img`; `make swap-main` swaps back). Press a key to
  continue once swapped, then swap back to `1_main.img` when it next asks for
  the system diskette.

## 4. First boot, evaluation notice

Completion message: "PC-MOS has been successfully installed on your system."
Then a shareware/evaluation notice about a 60-minute-per-boot timer and a
physical sealed envelope for permanent registration (not available to us —
see `evaluation-timeout.md`, this is a non-issue for our purposes). Press
through both. You land at a `[C:\]` prompt on the freshly installed system.

## 5. Boot from the hard disk going forward

Once installed, use `-boot c` instead of re-running the floppy installer:
```
make run-hdd
```
(`run-curses` with `-boot a` will happily re-run HDSETUP/INSTALL again if you
use it after this point — that's a real trap, not just a hypothetical; it
happened once during this project. `run-hdd` is the target to reach for once
PC-MOS is actually installed.)

## Optional: ACU (Auto-Configuration Utility)

Run `ACU` from `C:\PCMOS` (or it auto-runs post-install) to tune memory
management, video, disk caching, and misc settings, writing `CONFIG.SYS`.
See `config-sys.md` for what it actually writes and a real quirk where
"Abandon Changes" didn't fully abandon changes. For anything beyond trivial
tweaks, editing `CONFIG.SYS` directly via mtools (see `disk-images.md`) is
faster and avoids ACU's menu-collision navigation issues (see
`driving-the-guest.md`).
