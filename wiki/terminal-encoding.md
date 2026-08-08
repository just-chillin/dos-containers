# Terminal encoding: the CP437 → UTF-8 mess

PC-MOS's TUIs draw box borders and up/down arrow indicators using DOS's CP437
character set. QEMU's curses backend converts guest bytes with `iconv -f
CP437`, which needs a UTF-8 locale in play to produce correct output. Without
one, it falls back to raw byte output, which a UTF-8-decoding terminal (tmux,
Warp, Terminal.app) then misinterprets as fragments of multi-byte UTF-8
sequences — producing what looks like random CJK characters.

## The fix that works for most of CP437

`run-curses`/`run-hdd` set `LANG=en_US.UTF-8 LC_ALL=en_US.UTF-8` explicitly on
the QEMU command *inside* the tmux session, not relying on ambient shell
environment. This matters because **tmux sessions don't reliably inherit the
launching shell's locale** — confirmed by checking a running QEMU process's
actual environment (`ps eww <pid>`) and finding no `LANG` at all despite the
launching shell having one set.

With this fix, box-drawing (`╔═║╚`) and shading (`░▒▓`) render correctly.

## What's still broken, and why — a real gap, not a config problem

The up/down arrow glyphs used in PC-MOS menu hints (CP437 `0x18`/`0x19`)
still render as mangled CJK **even with the locale fix, and no `LANG`/
`LC_ALL`/`tmux -u` setting changes this**. The root cause is more specific
than a missing locale: those byte values fall in the `0x00`–`0x1F` range,
which is genuinely ambiguous in CP437 — DOS repurposes it for graphical
glyphs (arrows, hearts, suits, ¶, §, …) in text-mode video RAM, but that's
not part of the *standard* CP437 character mapping that `iconv` implements.
`iconv -f CP437` correctly treats those bytes as C0 control characters (which
is what they are in every other context), passes the raw control byte
through, and QEMU's curses layer hands that control character to ncurses —
which emits garbage: typically a **double-width CJK codepoint**, which also
eats an extra screen cell and throws off column alignment for the rest of
that row. Observed concretely: `HDSETUP`/ACU's scrollbar arrows come out as
`鄡` (U+9121) and `錡` (U+9321) instead of `↑`/`↓`, and a row containing one
of these captures as ~53 characters instead of 80 — the corruption isn't
just cosmetic substitution, it can shift everything after it on that line.

This happens **inside QEMU, before tmux ever sees the bytes** — so it's not
fixable from the Makefile/tmux-config side at all, only worked around (see
below). It's otherwise cosmetic for navigation purposes: hotkeys and
`kp_down` still work regardless of what the glyph renders as (see
`driving-the-guest.md`).

**Practical implication beyond "looks wrong": don't trust `tmux-read`'s
column alignment on a row containing one of these glyphs** — a row that
looks like it has fewer than 80 characters may genuinely be missing content
that got eaten by the double-width substitution, not just misrendered.
Cross-check against a screenshot if a row's content or alignment looks off.

## Client-side regression risk when attaching interactively

Fixing the server-side locale can make things render *worse* for a human who
attaches directly (`make tmux-attach`) if their own terminal client wasn't
already treating the tmux session as UTF-8: before the fix, QEMU emitted
single raw bytes (consistently garbled); after the fix, it emits genuine
multi-byte UTF-8 sequences, which a client not expecting UTF-8 can double-decode
into something that looks *more* broken than before. This doesn't affect
`tmux capture-pane` (which reads tmux's internal buffer directly and decodes
correctly regardless of what any attached client does) — only a live human
attaching with a misconfigured client. If this happens, check that the
attaching terminal's own shell has `LANG` set to a UTF-8 locale, or just rely
on `tmux-read`/`screenshot` instead of attaching directly.

## Screenshots sidestep all of this

`make screenshot` grabs the raw VGA framebuffer via the QEMU monitor's
`screendump`, bypassing curses/tmux/terminal encoding entirely. PC-MOS draws
its own glyphs from its own font ROM, so screenshots are pixel-perfect
regardless of any of the above. When you need to be certain of what a screen
actually shows (especially anything with box-drawing or the arrow glyphs),
screenshot it rather than trusting `tmux-read`.
