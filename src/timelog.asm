; TIMELOG.COM -- append a timestamp to a file once per second.
;
; Written to demonstrate PC-MOS/386 preemptive multitasking: run two
; instances as separate tasks (see ADDTASK in the wiki), each logging to its
; own file, then compare the files. Overlapping timestamps across both files
; is the proof that they ran concurrently rather than sequentially.
;
; Usage:  TIMELOG <filename>
;         TIMELOG            (prompts for the filename)
;
; Each line is:  <task-id> HH:MM:SS.hh
; The task ID comes from the PC-MOS API so you can tell instances apart even
; if two of them ever share an output file.
;
; Press any key to stop.
;
; Build:  nasm -f bin timelog.asm -o TIMELOG.COM

        cpu     8086
        org     0x100

; ---------------------------------------------------------------------------
; PC-MOS API (INT D4h). See wiki/pcmos-api.md.
; ---------------------------------------------------------------------------
MOS_API         equ 0xD4
MOS_WAIT        equ 0x07        ; AH: wait for event
MOS_WAIT_TIMER  equ 0x02        ;   AL bit 1: wait for timer ticks, BX = ticks
MOS_TASKID      equ 0x19        ; AH: get current task id -> BX
TICKS_PER_SEC   equ 18          ; timer runs at 18.2 Hz

start:
        ; ------------------------------------------------------------------
        ; Get the filename from the command tail at PSP:80h (length) / 81h.
        ; A .COM starts with DS = ES = CS = PSP, so these are directly
        ; addressable. Falls back to prompting when run with no argument.
        ; ------------------------------------------------------------------
        xor     ch, ch
        mov     cl, [0x80]              ; command tail length
        mov     si, 0x81
        call    skip_blanks             ; tail always leads with a space
        jcxz    .prompt
        mov     di, filename
        call    copy_arg
        jmp     have_name

.prompt:
        mov     dx, msg_prompt
        mov     ah, 0x09
        int     0x21
        mov     dx, inbuf
        mov     ah, 0x0A                ; buffered input
        int     0x21
        mov     dx, msg_crlf
        mov     ah, 0x09
        int     0x21
        xor     ch, ch
        mov     cl, [inbuf+1]           ; bytes actually read
        jcxz    .empty
        mov     si, inbuf+2
        mov     di, filename
        call    copy_arg
        jmp     have_name
.empty:
        jmp     no_name                 ; 8086 Jcc/JCXZ are short-range only,
                                        ; so branch via a near jump
have_name:
        cmp     byte [filename], 0
        jne     .named
        jmp     no_name
.named:

        ; ------------------------------------------------------------------
        ; Create the file (truncating any previous run's output), then keep
        ; the handle open for the lifetime of the program.
        ; ------------------------------------------------------------------
        mov     dx, filename
        xor     cx, cx                  ; normal attributes
        mov     ah, 0x3C
        int     0x21
        jc      err_create
        mov     [handle], ax

        ; Task id is fixed for our lifetime, so render it once.
        mov     ah, MOS_TASKID
        int     MOS_API
        jc      .no_taskid              ; not running under PC-MOS
        mov     ax, bx
        jmp     .store_taskid
.no_taskid:
        xor     ax, ax
.store_taskid:
        mov     di, out_task
        call    put_2digits

        mov     dx, msg_running
        mov     ah, 0x09
        int     0x21

; ---------------------------------------------------------------------------
; Main loop: timestamp, write, sleep ~1s, until a key is pressed.
; ---------------------------------------------------------------------------
main_loop:
        mov     ah, 0x2C                ; get time -> CH=hr CL=min DH=sec DL=1/100
        int     0x21
        push    dx
        mov     al, ch
        mov     di, out_hh
        call    put_2digits
        mov     al, cl
        mov     di, out_mm
        call    put_2digits
        pop     dx
        mov     al, dh
        mov     di, out_ss
        call    put_2digits
        mov     al, dl
        mov     di, out_ff
        call    put_2digits

        mov     ah, 0x40                ; write
        mov     bx, [handle]
        mov     cx, out_len
        mov     dx, outbuf
        int     0x21
        jc      err_write

        ; Echo to the screen too, so a human watching the task sees progress.
        mov     dx, outbuf
        mov     cx, out_len
        mov     bx, 1                   ; stdout
        mov     ah, 0x40
        int     0x21

        ; ------------------------------------------------------------------
        ; Sleep ~1 second. INT D4h/AH=07h is PC-MOS's "wait for event" call --
        ; it deschedules the task instead of burning its timeslice, which is
        ; what makes the two instances interleave cleanly. Under plain DOS
        ; this returns carry (unsupported), so fall back to polling the clock.
        ; ------------------------------------------------------------------
        mov     ah, MOS_WAIT
        mov     al, MOS_WAIT_TIMER
        mov     bx, TICKS_PER_SEC
        int     MOS_API
        jnc     .slept
        call    poll_one_second
.slept:

        mov     ah, 0x0B                ; stdin status -- any key pressed?
        int     0x21
        or      al, al
        jz      main_loop

        mov     ah, 0x0C                ; flush the keystroke
        mov     al, 0
        int     0x21

        mov     ah, 0x3E                ; close
        mov     bx, [handle]
        int     0x21
        mov     dx, msg_done
        jmp     die

no_name:
        mov     dx, msg_usage
        jmp     die
err_create:
        mov     dx, msg_err_create
        jmp     die
err_write:
        mov     bx, [handle]
        mov     ah, 0x3E
        int     0x21
        mov     dx, msg_err_write
die:
        mov     ah, 0x09
        int     0x21
        mov     ax, 0x4C01
        int     0x21

; ---------------------------------------------------------------------------
; Helpers
; ---------------------------------------------------------------------------

; Advance SI past spaces/tabs, decrementing CX. Stops at CX=0.
skip_blanks:
.next:
        jcxz    .done
        mov     al, [si]
        cmp     al, ' '
        je      .eat
        cmp     al, 9
        jne     .done
.eat:
        inc     si
        dec     cx
        jmp     .next
.done:
        ret

; Copy up to CX bytes from DS:SI to ES:DI, stopping at the first blank or
; control character, and NUL-terminate. Uppercases as it goes -- PC-MOS is
; happy either way, but it keeps the on-disk name tidy.
copy_arg:
.next:
        jcxz    .done
        mov     al, [si]
        cmp     al, ' '
        jbe     .done                   ; blank, CR, or other control char
        cmp     al, 'a'
        jb      .store
        cmp     al, 'z'
        ja      .store
        sub     al, 0x20
.store:
        mov     [di], al
        inc     si
        inc     di
        dec     cx
        jmp     .next
.done:
        mov     byte [di], 0
        ret

; Render AL (0-99) as two ASCII digits at DI. Clobbers AX.
put_2digits:
        aam                             ; AH = AL/10, AL = AL%10
        add     ax, '00'
        mov     [di], ah
        mov     [di+1], al
        ret

; Fallback delay for non-PC-MOS hosts: spin until the seconds field changes.
; Only reached when the MOS wait call reports itself unsupported.
poll_one_second:
        push    cx
        push    dx
        mov     ah, 0x2C
        int     0x21
        mov     cl, dh                  ; remember starting seconds
.wait:
        mov     ah, 0x2C
        int     0x21
        cmp     dh, cl
        je      .wait
        pop     dx
        pop     cx
        ret

; ---------------------------------------------------------------------------
; Data
; ---------------------------------------------------------------------------
handle          dw 0

; One output record: "NN HH:MM:SS.hh", CRLF-terminated.
outbuf:
out_task        db '00'
                db ' '
out_hh          db '00'
                db ':'
out_mm          db '00'
                db ':'
out_ss          db '00'
                db '.'
out_ff          db '00'
                db 13, 10
out_len         equ $ - outbuf

msg_prompt      db 'Log file name: $'
msg_crlf        db 13, 10, '$'
msg_running     db 'Logging once per second. Press any key to stop.', 13, 10, '$'
msg_done        db 'Stopped.', 13, 10, '$'
msg_usage       db 'Usage: TIMELOG <filename>', 13, 10, '$'
msg_err_create  db 'Could not create the log file.', 13, 10, '$'
msg_err_write   db 'Write failed.', 13, 10, '$'

inbuf           db 64, 0                ; INT 21h/0Ah buffer: max, actual, text
                times 66 db 0

filename        times 80 db 0
