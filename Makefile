QEMU          := qemu-system-i386
QEMU_IMG      := qemu-img

PCMOS_DIR     := pcmos386v501
FLOPPY_MAIN   := $(PCMOS_DIR)/IMAGES/v501/1_main.img
FLOPPY_AUX    := $(PCMOS_DIR)/IMAGES/v501/2_additional.img

IMAGES_DIR    := images
HDD           := $(IMAGES_DIR)/pcmos-hdd.img
HDD_SIZE      := 500M

MONITOR_SOCK  := /tmp/qemu-monitor.sock

SCREENSHOTS_DIR := screenshots
SCREENSHOT_PPM   := $(SCREENSHOTS_DIR)/screen.ppm
SCREENSHOT_PNG   := $(SCREENSHOTS_DIR)/screen.png

TMUX          := tmux
TMUX_SESSION  := pcmos
TMUX_COLS     := 80
TMUX_ROWS     := 25

.PHONY: run-floppy hdd swap-main swap-aux monitor clean \
        run-curses run-hdd tmux-attach tmux-read tmux-send tmux-kill screenshot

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

tmux-attach:
	$(TMUX) attach -t $(TMUX_SESSION)

tmux-read:
	$(TMUX) capture-pane -p -t $(TMUX_SESSION)

# e.g. make tmux-send CMD="DIR"
tmux-send:
	$(TMUX) send-keys -t $(TMUX_SESSION) "$(CMD)" Enter

tmux-kill:
	$(TMUX) kill-session -t $(TMUX_SESSION)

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
