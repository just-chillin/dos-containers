# Bundled Toolbox

`pcmos386v501/BIN/` contains 174 files beyond PC-MOS itself — a complete 1990s DOS development and utility ecosystem. Most are binaries from the era (usable directly under PC-MOS), plus a few source files and supporting docs.

## Development Toolchain (cross-ref `building-dos-programs.md`)

**Microsoft C compiler suite** (CL.EXE, C1.EXE/C2.EXE/C3.EXE, CVPACK.EXE) — the original toolchain for PC-MOS itself. Won't run on macOS (16-bit DOS binaries), but available if you ever have a DOS environment.

**MASM** (MASM.EXE, LINK.EXE, EXE2BIN.EXE) — Microsoft Macro Assembler and linker. Same caveat: DOS-only binaries.

**CodeView debugger** (CV.EXE) — Microsoft's integrated debugger for C/assembly, DOS era. Historical interest; modern alternatives (nasm + gdb or lldb) are easier to use on macOS.

**Open Watcom v2** — cross-compiler building from source (documented in `building-dos-programs.md`). The modern, still-maintained alternative to the Microsoft toolchain.

## Disk/File Utilities (Norton-style)

**Norton Utilities clones**: NU.EXE, NDD.EXE, SPEEDISK.EXE, UNDEL.EXE, UNERASE.COM, SYSINFO.COM — disk diagnostics, defragmentation, and file undelete. Useful if you corrupt something on the guest disk; otherwise historical.

**DEBUG.COM** — standard DOS debug utility. Shipped with DOS. Useful for low-level inspection/modification, already documented in the session's history.

**SEARCH.COM, GREP.COM** — file search utilities. `GREP.COM` is a port of the Unix grep command. Useful for finding text in files on the guest.

**TOUCH.COM** — create empty files or update timestamps (Unix-style). Useful for scripting.

**FC.EXE** — file compare utility (DOS standard). Good for verifying before/after states.

**MORE.COM, LIST.COM** — file paging/viewing utilities. `LIST.COM` is a third-party enhanced pager (handles colors, syntax highlighting on capable terminals).

**TYPE** — built-in DOS command; displays file contents. See `pcmos-api.md` and `pcmos-commands.md`.

## Archive/Compression

**PKZIP.EXE, PKZ110.EXE, PKUNZIP.EXE, PKZIPFIX.EXE** — PKZIP archive tools (the de facto 1990s standard for DOS). If you need to zip/unzip something onto the guest, these are already there.

**ARCE.EXE, ARCX.EXE** — older ARC archive tools (predecessor to ZIP). Historical; PKZIP is the practical choice.

## Communications

**MAIL.EXE, MAIL.HLP, MAIL.PIF, MAILER** — an email client and mailer infrastructure. Likely included for multi-user messaging on networked PC-MOS systems; useless without a mail server configured.

**MODEM.COM** — modem initialization utility. Relevant for the serial-terminal multi-agent infrastructure if anyone tries to use dial-up; otherwise historical.

## Text/File Viewing

Already covered above (MORE.COM, LIST.COM, GREP.COM, SEARCH.COM).

## System Information

**SYSINFO.COM** — dumps system configuration. Useful for confirming memory, drives, and installed devices.

**MSORT.EXE** — a sorting utility (likely MS's own sort). Useful in batch scripting.

## Uncategorized / Undetermined

**RCD.EXE, RCD.HLP, RCD.SYS** — unclear from the name; possibly a "remote change directory" or similar shell extension. No source/docs were readily determinable; treat as historical utility.

**HELP.EXE, HELP.NDX, HELP.TXT** — the built-in help system (documented in `pcmos-commands.md`).

**Various `.PAT` files** (`E31_P2.PAT`, `LL5M.PAT`, `LL5MDEMO.PAT`, etc.) — patch files for the kernel or system. Likely applied during installation or can be applied manually; not user-facing tools.

**MOS.COM** — the core MOS/PC-MOS command itself (though the system runs as MOS internally).

**FILTER.COM, PRINT.COM, SPOOL.COM** — spooling and print-queue management. Documented in `security-and-printing.md`.

**MONITOR.COM** — the interactive task manager TSR. Documented in `multitasking.md` and `pcmos-commands.md`.

**MOSADM.COM** — command-line task administration (priorities, slices, switching). Documented in `multitasking.md`.

**ADDTASK.COM, REMTASK.COM** — runtime task creation/removal. Documented in `multitasking.md`.

**ALIAS.COM, DIRMAP.COM** — drive aliasing utilities for deep-directory shortcuts. Documented in HELP.TXT.

**SETMOUSE.COM** — mouse driver initialization. Part of the `$MOUSE.SYS` infrastructure; documented in `device-drivers.md`.

**VERIFY.EXE, EXPORT.EXE, IMPORT.EXE** — file integrity/backup utilities. Likely related to the multi-user file-sharing model.

**HDSETUP.EXE, HDSETUP.HLP, HDSETUP.MSG** — hard-disk partitioning/setup tool. Documented in `install-from-scratch.md`.

**ACU.BAT, ACU.EXE, ACU.MNU** — the Auto-Configuration Utility. Documented in `config-sys.md`.

**INIT.COM** — system initialization. Likely run during startup; not user-facing.

**COMPFILE.EXE** — possibly a file compression utility; undetermined.

**BOX.BIN, BOX2.BIN, PATCH.BIN, PATCH2.BIN** — binary patch/resource files. Likely system internals.

## Summary

The toolbox is a snapshot of a complete DOS development environment circa 1993 — everything you'd need to write, debug, and ship DOS software on a multiuser system. Most of it is historical now, but if you need to e.g. undelete a file or zip something up on the guest, it's all there.
