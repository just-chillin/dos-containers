# Full command reference

Every command and CONFIG.SYS directive documented in `C:\PCMOS\HELP.TXT`
(extracted directly from the guest disk image — see extraction method
below), organized by the category HELP.TXT itself assigns each entry.
[pcmos-commands.md](pcmos-commands.md) covers the subset relevant to
driving the guest and multitasking in more depth with real examples;
this page is the complete sweep, kept to one line per command since
HELP.TXT itself is the full detail if you need more than a syntax form
and a one-line summary.

## Extraction method

`HELP.TXT` (1917 lines, ~79KB) lives at `C:\PCMOS\HELP.TXT` on
`images/pcmos-hdd.img`, not in git. Read it with a small FAT16 reader
(partition at byte offset 32256 — see [disk-images.md](disk-images.md)):
parse the boot sector for `bps`/`spc`/reserved-sectors/FAT-count/
root-entries/sectors-per-FAT, locate the root directory, walk to
`C:\PCMOS\`, find `HELP.TXT`'s directory entry, and walk its FAT cluster
chain to pull the bytes. **Open the image with `newline=''`** if reading
as text in Python — HELP.TXT uses CRLF line endings, and Python's default
universal-newline translation silently collapses them to `\n`, which
breaks any line-splitting logic written expecting `\r\n` (a real bug hit
while writing this page — a naive `text.split('\r\n')` after opening
without `newline=''` returns a single one-element list, since the CRLFs
were already gone by the time `.read()` returned). Also confirm QEMU
either isn't running or that the read looks complete/sane — see the
writeback-cache trap in [disk-images.md](disk-images.md).

HELP.TXT tags every entry `Intrinsic` (built into `$$SHELL.SYS`) or
`Extrinsic` (a separate `.COM`/`.EXE` file on disk), plus a category in
parens (`General`, `Batch File`, `Configuration`, etc.) — that category is
what this page groups by. The `|` character in some syntax forms below
stands in for CP437 byte `0xB3` (a vertical box-drawing bar, `³` when
misdecoded as Latin-1), which HELP.TXT uses as its "or" separator between
alternatives — e.g. `on|off` means literally `on` or `off`.

## Configuration (CONFIG.SYS directives)

CONFIG.SYS directives. `MEMDEV=`, `SMPSIZE=`, `SLICE=` are covered in more depth in [config-sys.md](config-sys.md) — brief entries here for completeness.

| Command | Type | Description |
|---|---|---|
| `8087=yes` | Intrinsic | In order for more than one application to use a math coprocessor simultaneously in a multi-tasking environment the 8087=yes command statement must be entered in your CONFIG.SYS file. |
| `CACHE=nnnn,{unit},{firstw},{lastw},{drives} /BPS=nnnnn` | Intrinsic | CACHE lets you set up disk caching to speed up file processing on your computer. |
| `COUNTRY=nnn` | Intrinsic | The COUNTRY command statement establishes the format used for the date, time, currency symbol, and number format for currency decimal positions. |
| `DESNOW=yes\|no` | Intrinsic | Some color adapter boards cause a snow-like display when writing to the video screen. |
| `DEVICE={d:}{\path\}filename {operands}` | Intrinsic | DEVICE allows you to load device drivers to install support for non-standard devices. |
| `FREEMEM=none\|m,n` | Intrinsic | FREEMEM allows you to specify what memory address ranges above 640K (C0000) and below 1 megabyte (100000) are not used by hardware. |
| `MEMDEV = {d:}{\path\}filename {/f} {/c} {/e} {/m} {/p} {/x} {d=nn}` | Intrinsic | MEMDEV specifies a System Driver, which tells MOS what type of memory management hardware is in your computer system. |
| `SHELL = {d:}{\path\}filename` | Intrinsic | SHELL specifies the location and name of a user defined command processor that loads in place of MOS's command processor. |
| `SLICE=nnn` | Intrinsic | The SLICE command statement instructs MOS to either not use time slicing, or to activate sharing of the processor's time. |
| `SMPSIZE=nnnK{,nnnK}` | Intrinsic | MOS uses a System Memory Pool (SMP) to supervise all tasks and track all activity on your computer. |
| `USERFILE=d:\path\$$USER.SYS` | Intrinsic | USERFILE defines the directory where the $$USER.SYS file is located. |
| `VTYPE=1\|2\|3\|4\|5 {F}` | Intrinsic | VTYPE allows a user to control certain aspects of MOS's memory allocation, and thereby, task size limits. |

## General commands

| Command | Type | Description |
|---|---|---|
| `.ADDDEV n\|t,device` | Extrinsic | .ADDDEV lets you add a device driver at any time, without having to reboot your computer. |
| `.ALIAS d: {d:}{dirname}{/d}` | Extrinsic | .ALIAS lets you substitute a drive letter for a directory name. |
| `.BREAK on\|off` | Intrinsic | .BREAK instructs MOS to check if you pressed the CTRL BRK or CTRL C keys when a program requests MOS to perform any functions. |
| `.CD \path` | Intrinsic | You may create several levels of directories in MOS. |
| `.CLS` | Intrinsic | .CLS clears the current display on the video screen, and positions the system prompt at the top of the screen. |
| `.COMMAND {d:}{\path} {/c string\|/p}` | Intrinsic | Entering .COMMAND at the system prompt lets you leave the current command processor, leaving it dormant, and move to a new layer of the command processor. |
| `.COMPFILE filename filename` | Extrinsic | .COMPFILE lets you compare the contents of one file to that of another file one byte at a time. |
| `.COPY filename {/a\|/b}{d:\path\}{filename} {/a\|/b}{/v}{/c\|/cn\|/c-}` | Intrinsic | The .COPY command lets you create a copy of a file or a group of files. |
| `.DATE {mm-dd-yy}` | Intrinsic | .DATE sets the internal MOS system date in the format defined by the COUNTRY command statement. |
| `.DIR {\path} {/d}{/sn\|/se\|/sd\|/ss}{/a}{/w}{/p}` | Intrinsic | .DIR displays the contents of a directory. |
| `.DIRMAP {\path}{/f}{/a}` | Extrinsic | .DIRMAP scans a disk and displays the directories on that disk along with the current number of files and total bytes used in each directory. |
| `.DISKCOPY d: d:` | Extrinsic | .DISKCOPY copies the entire contents of one diskette onto another diskette. |
| `.DISKID {d:}{name}` | Extrinsic | .DISKID lets you assign an 11-character name to a diskette or hard disk. |
| `.DOT {on\|off}` | Intrinsic | The .DOT command is included with MOS to let you control the checking for a preceding period with MOS commands. |
| `.ENVSIZE nnnn` | Intrinsic | The .ENVSIZE command lets you specify the minimum size of your environment. |
| `.ERASE {\path} {filename} {/v\|/y}` | Intrinsic | .ERASE deletes a file or group of files from a disk. |
| `.EXCEPT (filename ...) DO command\|batfile` | Intrinsic | .EXCEPT DO lets you exclude a file or a group of files from a command. |
| `.EXPORT {d:\path\} d: {/s} {D:mm-dd-yy} {/m} {/q} {/a} {/?}` | Extrinsic | .EXPORT creates a compressed copy of one or more files for backup purposes. |
| `.FILEMODE {+R\|-R\|+A\|-A} filename` | Extrinsic | .FILEMODE lets you change the "read-only" or "archive" attributes of a file. |
| `.FORMAT d: {/4\|/7\|/8} {/v}` | Extrinsic | You must .FORMAT a new disk before you can write or read information to it. |
| `.HELP {command}` | Extrinsic | You may use .HELP at any time to display an on-line explanation of a MOS command. |
| `.IMPORT d:\path\ {d:\path\} {/o} {/q} {/s} {/?}` | Extrinsic | .IMPORT must be used to restore and decompress files that were backed up with the .EXPORT command. |
| `.MD \path` | Intrinsic | MOS lets you create multiple levels of directories, beginning from the root directory. |
| `.MORE` | Extrinsic | .MORE is a filter that massages standard input to produce standard output in 24 line increments. |
| `.MSORT {/r\|/a}{/dd:\path\}{/fn\|/+n}{/fn,n}{/m}{<infile}{>outfile}` | Extrinsic | .MSORT lets you sort records in a file on a field-by-field basis. |
| `.MSYS d:` | Extrinsic | .MSYS writes a boot sector on a disk. |
| `.ONLY (filename filename ...) DO command\|batfile` | Intrinsic | The .ONLY command lets you limit the action of a command or subsequent sequence of commands to a specified file or group of files. |
| `.PATH {d:}{dirname}{;...}` | Intrinsic | The .PATH command specifies the drives and directories MOS is to search for the executable command file when you enter a command. |
| `.PROMPT {$b}{$d}{$e}{$g}{$h}{$i}{$l}{$n}{$p}{$q}{$t} {$u}{$v}{$_}{$$}{$x}{text}` | Intrinsic | .PROMPT lets you change the appearance of the MOS system prompt. |
| `.RD \path` | Intrinsic | .RD lets you remove an empty directory from the system. |
| `.REL` | Intrinsic | Entering .REL at the system prompt displays the current release of MOS that is running on your computer. |
| `.REMDEV devname` | Extrinsic | You may use the .REMDEV command to remove any device, which was installed with the .ADDDEV command, without rebooting your computer. |
| `.RENAME name name {/m}` | Intrinsic | .RENAME lets you change the name of a file or group of files and optionally move them to a different directory. |
| `.SEARCH {/n}{/v}{/c}{/i} "string" {filename ...}` | Extrinsic | .SEARCH searches one or more files to locate a specific string of characters. |
| `.SET variable=string` | Intrinsic | The .SET command lets you place character strings for specific variables in the environment space. |
| `.SWITCH {task ID}` | Intrinsic | .SWITCH allows you to switch to a specific task by entering the .SWITCH command, rather than using the ALT key - number sequence. |
| `.TIME {hh:mm{:ss{.hh}}}` | Intrinsic | .TIME lets you set or display the MOS system time. |
| `.TYPE filename {/h}` | Intrinsic | .TYPE displays the contents of a file on the video screen. |
| `.VERIFY {d:}{/c /f /v}\|{/h}` | Extrinsic | .VERIFY is a diagnostic command that verifies a disk by checking for file allocation errors. |
| `.WVER {on\|off}` | Intrinsic | .WVER causes any subsequent disk writes to be verified. |

## Batch file commands

| Command | Type | Description |
|---|---|---|
| `.ABORT` | Intrinsic | .ABORT stops all processing within a batch file. |
| `.AUTOCD filename` | Intrinsic | .AUTOCD recovers the current drive and directory that was saved with redirection to an output file from within a batch file. |
| `.BATECHO on\|off` | Intrinsic | .BATECHO controls the initial state of .ECHO in batch files. |
| `.CALL label . . . :label .RETURN` | Intrinsic | .CALL/.RETURN lets you create subprocesses within a batch file by redirecting the order in which commands execute. |
| `.ECHO on\|off` | Intrinsic | When .ECHO is on, batch file statements are displayed on the screen as they execute. |
| `.FLUSH` | Intrinsic | .FLUSH mimics the action of pressing CTRL PgDn to clear the command recall buffer. |
| `.FOR %%character IN (group) DO command {%%character}` | Intrinsic | .FOR IN DO lets you repeat the execution of a command for each member of a user-defined group. |
| `.GOTO label` | Intrinsic | .GOTO redirects processing within a batch file to the line immediately following a specified label. |
| `.IF {NOT} condition command` | Intrinsic | You may use .IF to set up true/false processing. |
| `.INSERT` | Intrinsic | MOS recognizes two modes of command line editing -- Typeover and Insert. |
| `.KEY %%a IN (set of keys) DO command %%a` | Intrinsic | .KEY gives you the ability to prompt for a keystroke from within a batch file and take action dependent upon the key which was pressed. |
| `.NEXT` | Intrinsic | .NEXT makes it possible to use more than ten replaceable operands in a batch file by shifting the operands one position to the left. |
| `.PAUSE {message}` | Intrinsic | .PAUSE temporarily halts processing within a batch file and displays the message, "Press a key when ready." You must then press a key to continue processing, or break out of the batch file with CTRL-BRK or a CTRL C. |
| `.REM {remark}` | Intrinsic | .REM inserts a remark into a batch file. |
| `.STOP` | Intrinsic | .STOP causes an immediate exit from a batch file. |
| `.TEXT {/Sbf} {/Kbf} {/Cbf} {/Pxxyy} . \|bf . .ENDTEXT` | Intrinsic | .TEXT/.ENDTEXT lets you create a display within a batch file that appears on the video screen during its execution. |

## Editor

| Command | Type | Description |
|---|---|---|
| `.ED filename {/v}` | Extrinsic | The MOS Editor provides an easy way for you to create new files or modify existing files. |

## Debug

| Command | Type | Description |
|---|---|---|
| `.DEBUG {filename operands}` | Extrinsic | .DEBUG is an advanced tool that lets you examine the execution of a program in memory. |

## Print spooler

Covered in more depth in [security-and-printing.md](security-and-printing.md).

| Command | Type | Description |
|---|---|---|
| `.PRINT [path] {[/FF\|NOFF] /class[lpt[lines]]} /T=nn /P=x` | Extrinsic | The .PRINT command lets you invoke the print processor and specify the drive and path of the directory to check for print files. |
| `.SPOOL {[/Nm] [path] [/Sc] [/Kxxxx]} {[d[p[c]]] [/Tnnnn] [/LPTx]}` | Extrinsic | The .SPOOL command lets you specify the drive and directory where the print files for a partition are to be sent. |

## Security

Covered in more depth in [security-and-printing.md](security-and-printing.md).

| Command | Type | Description |
|---|---|---|
| `.CLASS dirname c` | Extrinsic | .CLASS lets you assign or change the security class of a directory. |
| `.SIGNOFF` | Intrinsic | Entering .SIGNOFF causes the current user to exit the secured mode and return to the system prompt in an unsecured mode. |
| `.SIGNON {user ID}` | Intrinsic | To access secured items, enter .SIGNON at the system prompt to activate security for your partition. |

## Multi-tasking / multi-user

Covered in depth in [multitasking.md](multitasking.md) and [pcmos-commands.md](pcmos-commands.md) — brief entries here for completeness, see those pages for full syntax, constraints, and the verified working demo.

| Command | Type | Description |
|---|---|---|
| `.ADDTASK memsizeK \| MAX,{task ID},{class},{startup},term ID, port,baud rate} \| {workstation number}` | Extrinsic | The .ADDTASK command lets you create memory partitions (tasks). |
| `.KEYMAP {d:} {filename}` | Extrinsic | The .KEYMAP command lets you assign strings of data to selected keys. |
| `.MOS (function)` | Extrinsic | You may display a list of the utility functions available in .MOS by entering .MOS at the system prompt. |
| `.MOSADM (function)` | Extrinsic | The .MOSADM command provides some extra utilities that you may not want to make available to all users. |
| `.REMTASK task ID \| {ALL}` | Extrinsic | .REMTASK lets you remove a memory partition from the system. |

## System monitor

| Command | Type | Description |
|---|---|---|
| `MONITOR` | Extrinsic | The MOS System MONITOR is a terminate and stay resident (TSR) program that allows you to dynamically add and remove tasks (without returning to MOS and using the ADDTASK or REMTASK commands), change the time slice or priority values for tasks, or turn caching on and off -- all from within the System Monitor program. |

## Installation

| Command | Type | Description |
|---|---|---|
| `.HDSETUP` | Extrinsic | If your computer system is new, you must prepare the hard disk for use with MOS. |

