# Manual PDFs: index and extracted facts

`pcmos386v501/DOCS/` has the official PC-MOS/386 documentation as PDFs — mostly
scanned originals with an OCR text layer of **variable quality** (some are
clean, some are badly garbled character-substitution soup). This page indexes
what's in each one and pulls out concrete facts not already covered elsewhere
in the wiki. Where OCR quality was too poor to quote reliably, that's noted
rather than guessed at.

To re-extract any of these yourself: `brew install poppler`, then
`pdftotext -layout file.pdf out.txt`.

## tech/FAQJune96.pdf — clean OCR, genuinely useful

"Top Twenty" real-world support Q&A from The Software Link's support team,
dated June 1996. High-value, concrete, and well worth reading directly for
anything not summarized below:

- **`rel` command** confirms install status: run `rel` at `C:\` — it reports
  serial number, OS version, and the word `EVAL` for evaluation copies. This
  is the authoritative way to check if a copy is registered vs. still
  time-limited (see `evaluation-timeout.md`). Getting a copy permanently
  registered is a matter of obtaining a 4-digit "init code" (from the
  original diskette's serial number) and running `init xxxx` — not available
  to us, but documents the mechanism.
- **PC-MOS does not support extended memory or DPMI at all.** Once `$386.SYS`
  loads, it claims *all* upper memory for itself (tasks, cache, system
  overhead) — no application can access upper memory directly. This is a
  meaningfully stronger statement than "memory management is required" (see
  `config-sys.md`) — it's architecturally exclusive.
- **Expanded memory (EMS) is a separate mechanism from upper memory
  management**, via `$EMS.SYS` (the FAQ spells it `SEMS.SYS` in one place —
  likely an OCR/typo artifact, cross-check the actual filename on disk if it
  matters) — requires a free 64K-aligned window (default `E0000`), and each
  user must set a limit with `MOSADM EMSLIMIT nnnK` in their startup batch.
- **SFT.COM** must be run before installing/running WordPerfect 6.0 and
  FoxPro — it's a TSR that satisfies a `FILES=` requirement those installers
  check for. Ships with PC-MOS "update 6" and later; if missing, was
  originally downloadable from the vendor's site.
- **Slow keyboard/printing under WordPerfect/Lotus/WordStar/Quicken/PFS
  products**: fix is `MOS NODIS` + `MOS TSR on` before running the app, then
  `MOS DIS` after — undocumented elsewhere in this wiki, a real practical
  workaround.
- **Color terminal support** (Relisys 170 via `TRTERM.SYS`, Wyse 370 via
  `W7TERM.SYS`) — confirms the `*TERM.SYS` naming maps to specific real
  terminal/workstation hardware, not just generic types.
- **Intelligent serial cards**: Maxpeed Series II / 4Plus (needs
  `MAX2.SYS`), Stargate ACL (`$ACL.SYS`), non-intelligent Digiboard boards
  supported; Digiboard boards needing a memory address + driver are not.
- **IDE/SCSI over 1024 cylinders** needs a controller that remaps
  geometry — Tekram Enhanced IDE/SCSI explicitly recommended; Adaptec
  controllers are explicitly **not** compatible with this PC-MOS version
  (per HardwareTips.pdf, below, too).
- **Disk defragmentation**: no PC-MOS-native tool recommended — the
  suggested workflow is booting plain DOS 6.x from a floppy, defragmenting
  under DOS, then rebooting back into PC-MOS.
- Version fingerprinting: Booster II = `updat501.sys` v1.41 (patches 1-7),
  Booster I = v1.36 (patches 1-5), Update 6 = v1.24 (patches 1-4). **Our
  installed system reports `UPDAT501.SYS driver installed, version 1.24`** at
  boot — i.e. we're on plain Update 6 baseline, Booster not applied (see the
  Booster Guide section below for what that would add).

## tech/HardwareTips.pdf — short, clean, practical

Direct vendor hardware guidance, mid-90s:
- BIOS with **LBA support** needed to see hard disks over 1024 cylinders.
- **Disable CMOS Shadow ROM / VGA BIOS shadowing** — PC-MOS and its drivers
  use that upper-memory range themselves.
- Recommended: Tekram Enhanced IDE / Tekram SCSI. **Adaptec explicitly not
  compatible** with the then-current PC-MOS version.
- PCI video cards can conflict with Maxpeed multiport serial products.
- Maxpeed Series II multiport serial cards are the recommended intelligent
  serial option (`MAX2.SYS`, uses an upper-memory address rather than a
  hardware IRQ — faster than non-intelligent Boca/Digiboard cards with
  16450/16550 UARTs).
- **Any PC used as a terminal connecting to PC-MOS must run EmuLink 4.2**
  (a separate paid product, $99 at the time) — this is the terminal-emulation
  client software; see `tech/Emulink42Features.pdf` below and cross-reference
  `device-drivers.md`/`networking.md` if they exist by the time you're
  reading this.

## tech/TaskSizeTips.pdf — short, clean, directly expands multitasking.md

Goes deeper than what's already in `multitasking.md` on *why* task sizes are
what they are:

- PC-MOS loads its own kernel/SMP/cache-descriptor overhead into a
  384K-ish reserved area first; only once that's exhausted does it start
  eating into the 640K task area. **Typical 5-user systems end up with
  ~550K available per task.**
- **Monochrome video hosts get more task space** than VGA hosts, because
  PC-MOS can reclaim the VGA memory-save-area address range for task memory
  when there's no VGA to save. This is what `VTYPE=5F` (mentioned already in
  `config-sys.md`) is actually trading away — you gain task size, you lose
  the ability to run VGA graphics apps (e.g. no WordPerfect 6.0 "View").
  Don't use `VTYPE=2F` — described here as inadequate and specifically
  incompatible with EmuLink users.
- Recommended **30% SMP reserve** — PC-MOS is described as reaching a real
  performance threshold once 70% of SMP is allocated, not just a hard
  failure point.
- Confirms the **split SMPSIZE** mechanic already noted in `config-sys.md`
  (`SMPSIZE=65K,20K`) with the reasoning: one chunk must fit in contiguous
  `FREEMEM` range, the rest comes from base memory — splitting is how you
  control how much SMP eats into task space specifically.
- **PC-MOS Booster gives roughly +24K task size** on top of baseline — see
  below.

## tech/PCMOS Troubleshooting Guide.pdf — large, badly OCR'd, TOC still useful

The 44-topic table of contents survived OCR well enough to be a useful
symptom index even though the body text is heavily garbled (character
substitutions throughout — don't trust direct quotes from it). Topics
covered, if you need to dig into one via `pdftotext -layout` yourself:
halts during boot / when MEMDEV loads / when a device driver loads / with
FREEMEM set; insufficient-memory errors for applications; can't switch to
graphics mode; "Insufficient SMP" / "Internal Error #4"; "Invalid $USER.SYS
file"; math coprocessor miscalculation; COM ports or EMS not activating;
multiuser apps misbehaving; slow application performance; SMP depletion on
app launch; workstation initialization errors (including specifically with
VNA); printing not working / working slowly / not reaching a specific
workstation; mouse not working; a long list of specific `InternalError #`
codes (E1 "unable to remove task", E3 "unable to restart task", E8
"terminal not in list", and about a dozen more numbered/lettered codes);
divide-by-zero errors.

One passage that did OCR cleanly enough to trust: a boot-time MEMDEV halt is
generally a memory conflict — fix by setting `FREEMEM=N` (removing other
FREEMEM statements) to isolate whether it's a conflict at all, then
determining exactly which devices occupy which addresses in the 640K–1MB
range (checking CMOS Shadow ROM settings too) and building correct FREEMEM
statements around them.

## v5/PCMOSv501BoosterGuide.pdf — clean OCR

"Booster" is a free-standing update package (own `INSTALL.EXE`) applicable
to any PC-MOS 5.01 system, layered on top of whatever update level is
currently installed. **Our installed system is not Boosted** (see the FAQ
section above — we're at plain v1.24/"Update 6"). What it adds, per this
guide's table of contents:
- `$SSHELL.SYS`/`COMMAND.COM`/`ADDTASK.COM` changes enabling **larger
  tasks**.
- `$MEMSEL.SYS` — lets a single boot floppy serve both memory-managed 286
  and 386 systems.
- `SMPDUMP.EXE` — a tool for tuning `SMPSIZE` to reclaim memory (goes with
  the tuning advice in TaskSizeTips.pdf above).
- Installation prerequisites worth knowing if we ever apply it: **only task
  0 may be active** (`REMTASK ALL` first), and **disk caching must be off**
  (`MOSADM CACHE OFF`) for the duration of the install since it patches
  critical boot files.

## v5/MOS501NewFeatures.pdf — clean OCR, short

What v5.01 added over prior versions — mostly not relevant to us except:
- **`DOSVER`** command/CONFIG.SYS directive: makes PC-MOS report itself as
  any DOS version 3.x–5.x, globally or per-task, for apps that version-check
  before running. Not otherwise documented in this wiki yet.
- Large disk volume support (>32MB, up to 2GB partitions / 4GB drives),
  DOS-5-compatible — relevant background for why our 500MB image partitions
  cleanly.
- `SERINFO` utility (also shipped, seen in `C:\PCMOS\SERINFO.COM`) — reports
  serial port usage/config, for admins.

## tech/Emulink42Features.pdf — clean OCR, terminal-client product notes

EmuLink is the **client-side** terminal emulator — the software that runs on
a separate PC to let it act as a PC-MOS terminal (see HardwareTips.pdf
above: required on any machine connecting as a terminal, not on the PC-MOS
host itself). Release 4.2 changelog confirms the `*TERM.SYS`
driver-to-hardware mapping is real and specific: e.g. `HGTERM.SYS` (v5.04)
is a Hercules-monochrome-graphics-capable replacement for `ELTERM.SYS`, and
matching `IB`/`OB` buffer sizes must be kept consistent between
`EMULINK.SYS`, `$SERIAL.SYS`, and the terminal driver in use. If
`device-drivers.md` exists by the time you're reading this, check there
first — this may be redundant with deeper driver-level coverage written in
parallel.

## tech/MOS501Foxpro.pdf — very poor OCR, low confidence

FoxPro-specific integration notes. OCR quality here is bad enough that
individual sentences aren't reliably reconstructable. What's extractable
with confidence: **`SFT.COM` must be run before installing FoxPro**
(consistent with the FAQ entry above), and there are references to patch
files (`P4.PAT`, `JP2.PAT`) applied to EmuLink terminal drivers
(`PCTERM.SYS`/`HGTERM.SYS`) fixing printing-related character corruption and
Num Lock/Scroll Lock/Caps Lock state sync at the terminal. If FoxPro
compatibility ever actually matters, re-run `pdftotext` and read this one
directly rather than trusting a summary — too much was unreconstructable
here to be confident in a paraphrase.

## v5/PCMOSv501Install.pdf, v5/PCMOSv501UserGuide.pdf, v5/PCMOS501Readme.pdf

Not deeply mined for this pass — `install-from-scratch.md` already covers
the practical install flow we actually used, and the User Guide (12MB, by
far the largest doc) is a general reference likely to overlap heavily with
`HELP.TXT` (already the primary source for `pcmos-commands.md` and any
parallel command-reference page). Worth a targeted `pdftotext` + grep pass
if a future need points at a specific User Guide topic not covered
elsewhere in this wiki, rather than a blind full read.

## tech/RCCTechTipsAugust96.pdf

Short (113-line) tech-tips bulletin, same vendor/support-team origin as the
FAQ. Not separately mined for this pass — check it directly if a problem
comes up that isn't covered by FAQJune96.pdf above; it's the same style of
document and likely to be similarly information-dense for its size.
