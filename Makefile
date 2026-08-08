QEMU          := qemu-system-i386
QEMU_IMG      := qemu-img

PCMOS_DIR     := pcmos386v501
FLOPPY_MAIN   := $(PCMOS_DIR)/IMAGES/v501/1_main.img
FLOPPY_AUX    := $(PCMOS_DIR)/IMAGES/v501/2_additional.img

IMAGES_DIR    := images
HDD           := $(IMAGES_DIR)/pcmos-hdd.img
HDD_SIZE      := 500M

MONITOR_SOCK  := /tmp/qemu-monitor.sock

# QEMU-emulated ISA NE2000 NIC + user-mode networking. hostfwd exposes the
# guest's port 80 as localhost:8080 on the Mac, so a DOS program listening
# on port 80 (see wiki/webserver.md) is reachable from the host without any
# guest-side port-forwarding config. iobase/irq here MUST match the packet
# driver load command in the guest: NE2000.COM 0x60 9 0x300 (int60h, IRQ9,
# I/O 0x300) -- see `make net-load-driver`.
#
# guestfwd is the reverse direction: a guest program connecting to
# 10.0.2.100:80 gets proxied (via `nc`, spawned fresh per connection) to
# whatever's listening on the Mac's localhost:8765. NOT 10.0.2.2 -- that's
# SLIRP's own virtual gateway address and is reserved; 10.0.2.100 is just an
# unused address on the guest-visible /24 that guestfwd claims for itself.
# This is set at -netdev creation time, so it can't be hot-added via the
# monitor -- changing the target port means a QEMU restart.
NET_FLAGS     := -netdev user,id=net0,hostfwd=tcp::8080-:80,guestfwd=tcp:10.0.2.100:80-cmd:nc\ localhost\ 8765 \
                  -device ne2k_isa,netdev=net0,iobase=0x300,irq=9

# Agent-terminal serial sockets. QEMU's Nth -serial becomes COM(N) as PC-MOS
# sees it (first = COM1/0x3F8, second = COM2/0x2F8), matching the
# DEVICE=$SERIAL.SYS /AD=03F8,IN=4/AD=02F8,IN=3 line in CONFIG.SYS.
TERM1_SOCK    := /tmp/pcmos-com1.sock
TERM2_SOCK    := /tmp/pcmos-com2.sock

SCREENSHOTS_DIR := screenshots
SCREENSHOT_PPM   := $(SCREENSHOTS_DIR)/screen.ppm
SCREENSHOT_PNG   := $(SCREENSHOTS_DIR)/screen.png

TMUX          := tmux
TMUX_SESSION  := pcmos
TMUX_COLS     := 80
TMUX_ROWS     := 25

.PHONY: run-floppy hdd swap-main swap-aux monitor clean \
        run-curses run-hdd tmux-attach tmux-read tmux-send tmux-kill screenshot \
        run-hdd-agents term1-attach term1-read term1-send term1-kill \
        term2-attach term2-read term2-send term2-kill terms-kill \
        run-hdd-net net-load-driver

# Boot with the Cocoa GUI display, full screen.
# No -snapshot: writes from the guest persist directly to $(FLOPPY_MAIN)
# and $(HDD) -- including into the tracked images in the pcmos386v501
# submodule, so expect it to show as modified in git after booting.
run-floppy: hdd
	$(QEMU) \
		-fda $(FLOPPY_MAIN) \
		-hda $(HDD) \
		-boot a \
		-display cocoa,zoom-to-fit=on,full-screen=on

# Create the persistent virtual hard disk once; safe to re-run.
hdd: $(HDD)

$(HDD):
	mkdir -p $(IMAGES_DIR)
	$(QEMU_IMG) create -f raw $(HDD) $(HDD_SIZE)

# Swap drive A: to the main / auxiliary floppy on a running instance
# (requires run-curses's monitor socket to be up).
swap-main:
	echo "change floppy0 $(CURDIR)/$(FLOPPY_MAIN)" | nc -U $(MONITOR_SOCK)

swap-aux:
	echo "change floppy0 $(CURDIR)/$(FLOPPY_AUX)" | nc -U $(MONITOR_SOCK)

# Send an arbitrary monitor command, e.g.: make monitor CMD="info block"
monitor:
	echo "$(CMD)" | nc -U $(MONITOR_SOCK)

clean:
	rm -f $(HDD)

# Boot with the curses display inside a detached tmux session, pinned to a
# fixed 80x25 size (PC-MOS/386's native text mode) regardless of what
# terminal later attaches. This turns the guest screen into plain text
# that can be read/driven programmatically:
#   make tmux-read              -- dump the current guest screen as text
#   make tmux-send CMD="DIR"    -- type a line into the guest and press Enter
#   make tmux-attach            -- attach interactively yourself
#   make tmux-kill               -- tear down the session
# LANG is set explicitly because tmux sessions/panes don't reliably inherit
# it, and without a UTF-8 locale ncursesw falls back to raw-byte output for
# PC-MOS's CP437 box-drawing/arrow characters, which then gets misdecoded
# as garbage multi-byte UTF-8 (shows up as random CJK characters).
run-curses: hdd
	$(TMUX) new-session -d -s $(TMUX_SESSION) -x $(TMUX_COLS) -y $(TMUX_ROWS) \
		'LANG=en_US.UTF-8 LC_ALL=en_US.UTF-8 $(QEMU) -fda $(FLOPPY_MAIN) -hda $(HDD) -boot a -display curses -monitor unix:$(MONITOR_SOCK),server,nowait'
	$(TMUX) set-option -t $(TMUX_SESSION) window-size manual

# Same as run-curses, but boots the installed hard disk (-boot c) instead of
# the floppy installer. Use this once PC-MOS is actually installed on $(HDD)
# -- run-curses/-boot a re-runs HDSETUP/INSTALL every time otherwise.
run-hdd: hdd
	$(TMUX) new-session -d -s $(TMUX_SESSION) -x $(TMUX_COLS) -y $(TMUX_ROWS) \
		'LANG=en_US.UTF-8 LC_ALL=en_US.UTF-8 $(QEMU) -hda $(HDD) -boot c -display curses -monitor unix:$(MONITOR_SOCK),server,nowait'
	$(TMUX) set-option -t $(TMUX_SESSION) window-size manual

# Same as run-hdd, but adds two extra serial ports (COM1/COM2, socket-backed)
# so a SECOND and THIRD PC-MOS task -- attached to those ports via
# `ADDTASK mem,,,,TTTERM,1,baud` / `,,,,TTTERM,2,baud`, see
# wiki/multi-agent-terminals.md -- can be driven independently of the main
# console (this pcmos session) and of each other. This is what makes it
# possible for more than one agent to drive the SAME running PC-MOS instance
# concurrently, with no shared input stream and no keystroke collisions,
# instead of needing separate QEMU VMs.
run-hdd-agents: hdd
	$(TMUX) new-session -d -s $(TMUX_SESSION) -x $(TMUX_COLS) -y $(TMUX_ROWS) \
		'LANG=en_US.UTF-8 LC_ALL=en_US.UTF-8 $(QEMU) -hda $(HDD) -boot c -display curses -monitor unix:$(MONITOR_SOCK),server,nowait \
			-chardev socket,id=term1,path=$(TERM1_SOCK),server=on,wait=off \
			-chardev socket,id=term2,path=$(TERM2_SOCK),server=on,wait=off \
			-serial chardev:term1 -serial chardev:term2'
	$(TMUX) set-option -t $(TMUX_SESSION) window-size manual

# Same as run-hdd-agents, but also attaches a QEMU-emulated NE2000 NIC with
# user-mode networking (see NET_FLAGS above). This is the target to use for
# anything that needs the guest to reach the network, e.g. the webserver in
# wiki/webserver.md. Combined with the agent-terminal ports rather than kept
# as a separate opt-in target: this project's actual trajectory is "one
# PC-MOS instance, driven by multiple agents, with network access", so
# there's little reason to keep maintaining a networkless variant in lockstep.
run-hdd-net: hdd
	$(TMUX) new-session -d -s $(TMUX_SESSION) -x $(TMUX_COLS) -y $(TMUX_ROWS) \
		'LANG=en_US.UTF-8 LC_ALL=en_US.UTF-8 $(QEMU) -hda $(HDD) -boot c -display curses -monitor unix:$(MONITOR_SOCK),server,nowait \
			-chardev socket,id=term1,path=$(TERM1_SOCK),server=on,wait=off \
			-chardev socket,id=term2,path=$(TERM2_SOCK),server=on,wait=off \
			-serial chardev:term1 -serial chardev:term2 \
			$(NET_FLAGS)'
	$(TMUX) set-option -t $(TMUX_SESSION) window-size manual

# Load the NE2000 packet driver in the guest's currently-visible console
# (task 0). Must match NET_FLAGS' iobase/irq. Run this once per boot, after
# NE2000.COM has been copied to C:\ (see wiki/webserver.md).
net-load-driver:
	$(TMUX) send-keys -t $(TMUX_SESSION) "C:\\NE2000.COM 0x60 9 0x300" Enter

tmux-attach:
	$(TMUX) attach -t $(TMUX_SESSION)

tmux-read:
	$(TMUX) capture-pane -p -t $(TMUX_SESSION)

# e.g. make tmux-send CMD="DIR"
tmux-send:
	$(TMUX) send-keys -t $(TMUX_SESSION) "$(CMD)" Enter

tmux-kill:
	$(TMUX) kill-session -t $(TMUX_SESSION)

# Agent terminals: each bridges one of run-hdd-agents' serial sockets into
# its own tmux session via socat, so it can be read/driven with the exact
# same capture-pane/send-keys pattern as the main console -- but it's a
# genuinely separate serial line, so it never collides with $(TMUX_SESSION)
# or with the other terminal. First connect (attach/read/send) auto-starts
# the bridge if it isn't already running.
term1-attach: ; @$(MAKE) -s _term-bridge N=1; $(TMUX) attach -t pcmos-term1
term1-read:   ; @$(MAKE) -s _term-bridge N=1; $(TMUX) capture-pane -p -t pcmos-term1
term1-send:   ; @$(MAKE) -s _term-bridge N=1; $(TMUX) send-keys -t pcmos-term1 "$(CMD)" Enter
term1-kill:   ; -$(TMUX) kill-session -t pcmos-term1 2>/dev/null

term2-attach: ; @$(MAKE) -s _term-bridge N=2; $(TMUX) attach -t pcmos-term2
term2-read:   ; @$(MAKE) -s _term-bridge N=2; $(TMUX) capture-pane -p -t pcmos-term2
term2-send:   ; @$(MAKE) -s _term-bridge N=2; $(TMUX) send-keys -t pcmos-term2 "$(CMD)" Enter
term2-kill:   ; -$(TMUX) kill-session -t pcmos-term2 2>/dev/null

terms-kill: term1-kill term2-kill

# Internal: start the socat bridge for terminal N if not already running.
# raw+echo=0+icanon=0 gives socat a transparent character-at-a-time pipe --
# no host-side line buffering or local echo to fight with PC-MOS/PCTERM's
# own handling of the line.
_term-bridge:
	@$(TMUX) has-session -t pcmos-term$(N) 2>/dev/null || \
		( $(TMUX) new-session -d -s pcmos-term$(N) -x $(TMUX_COLS) -y $(TMUX_ROWS) \
			'socat STDIO,raw,echo=0,icanon=0 UNIX-CONNECT:$(TERM$(N)_SOCK)' && \
		  $(TMUX) set-option -t pcmos-term$(N) window-size manual )

# Pixel-accurate screenshot of the guest's current display, taken straight
# from the emulated VGA framebuffer via the QEMU monitor -- bypasses
# curses/tmux/terminal encoding entirely, so it's unaffected by the
# CP437-to-UTF8 rendering issues that affect tmux-read. Requires a monitor
# socket to be up (run-curses or run-floppy with -monitor attached).
# Uses macOS's `sips` to convert the monitor's PPM output to PNG.
screenshot:
	mkdir -p $(SCREENSHOTS_DIR)
	echo "screendump $(CURDIR)/$(SCREENSHOT_PPM)" | nc -U $(MONITOR_SOCK) > /dev/null
	sips -s format png $(SCREENSHOT_PNG:.png=.ppm) --out $(SCREENSHOT_PNG) > /dev/null
	@echo $(SCREENSHOT_PNG)
