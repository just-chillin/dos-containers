# Disk images

## Layout

- `images/pcmos-hdd.img` — 500MB raw disk, gitignored, created by `make hdd`.
  MBR with a single active (`0x80`) partition, type `0x06` (FAT16 >32MB),
  starting at LBA 63 → **byte offset 32256**. FAT16, `bps=512, spc=16`
  (8KB clusters), OEM string `TSL 5.01`. This is where PC-MOS is actually
  installed (`C:\PCMOS\...`).
- `pcmos386v501/IMAGES/v501/1_main.img`, `2_additional.img` — the original
  1.44MB FAT12 install floppies, git-tracked inside the submodule. **Booting
  from these without `-snapshot` mutates them** (BIOS/DOS writes timestamps,
  FAT metadata, etc. even just from booting) — this is exactly what happened
  the first time and required `git restore` to clean up. Prefer `run-hdd`
  once PC-MOS is actually installed; only use the floppy targets for the
  install flow itself.
- `pcmos386v501/IMAGES/template/empty-bootable.img` — a blank, valid PC-MOS
  boot floppy with 0 files and ~1.4MB free. Useful as a known-good template if
  you ever need a scratch floppy (copy it somewhere gitignored first).

## Reading/writing the hard disk from the host with mtools

`mtools`' `image@@offset` syntax addresses a partition directly by byte
offset, so you don't need to loopback-mount anything:

```
export MTOOLS_SKIP_CHECK=1   # PC-MOS's FAT is slightly nonstandard; mtools'
                              # sanity checks are overly strict about it
IMG="images/pcmos-hdd.img@@32256"

mdir -i "$IMG" ::                    # list C:\ root
mtype -i "$IMG" ::/CONFIG.SYS        # read a file
mcopy -i "$IMG" -o local.file ::/TARGET.EXT   # write a file to C:\
```

This is dramatically more reliable than driving the ACU TUI or typing through
`DEBUG` for anything beyond trivial changes — no scancode issues, no
navigation dead-ends, fully scriptable.

## The write-lock rule

QEMU must **not** have the image open when mtools writes to it — you'll get
a lock conflict or silent corruption risk. Always:

```
ps aux | grep qemu    # check nothing's running
make tmux-kill         # or pkill -f qemu-system-i386
```

before any mtools write, then relaunch QEMU afterward.

## The writeback-cache trap: reads can appear empty while QEMU is running

QEMU's default cache mode for these disks is `writeback` (confirmed via
`info block` in the monitor) — guest writes get acknowledged immediately but
may sit buffered before actually landing in the host file. **This means
reading a file with mtools from the host *while QEMU is still running and
actively writing to it* can show the file as empty or truncated**, even
though the guest program succeeded and the data is real. This was observed
directly: `TIME1.TXT`/`TIME2.TXT` read as completely empty via `mtype` while
their writer tasks were still active in the guest, despite the guest's own
`TYPE` command showing correct, growing content the whole time.

The monitor's `commit <device>` command (device name from `info block`, e.g.
`ide0-hd0`) is the obvious fix but **doesn't work for a plain raw+writeback
drive** — it errors `Operation not supported` (that command targets
COW/snapshot images with a backing file, not this setup).

What actually works:
1. **Read from inside the guest** (`TYPE filename` via `tmux-send`/`tmux-read`)
   while QEMU is running — always accurate, no caching gap.
2. **Stop the writer task cleanly first** (let the program close its file
   handle), then read from the host — the close() flushes DOS/PC-MOS's own
   buffers and the data becomes visible to mtools shortly after.
3. **Shut down QEMU entirely** — guaranteed consistent, but obviously ends
   the session.

Don't trust a host-side mtools read of a file another process might still be
writing to. Confirm via the guest, or stop the writer first.

## PC-MOS file locking is real and will reject concurrent reads

Attempting to `TYPE` a file from one task while another task holds it open for
writing produces `File lock conflict` — this is genuine SHARE-style locking,
not a bug. Plan around it (read after the writer closes, or use deny-none
share modes if you need concurrent read access while writing).
