bits 16
cpu 186
org 0

; Far entry offsets are read by the build script from this table.
dw receive_cc, offset_sample, initial_filter, initial_target, target, current, prepare_envelope
%ifdef ENV2_CC
dw filter_depth, filter_base, key_follow
%ifdef ATTACK_TRACK
dw track_attack
%ifdef PORTAMENTO
dw glide_cc, note_on, initialize_voice, pitch, advance, resolve_glide, glide_action, purge_glide
%ifdef AUTO_GLIDE
dw glide_note_off
%ifdef GLIDE_WHEELS
dw glide_wheels
%ifdef MONO_101
dw mono_program
%ifdef SQUARE_TEST
%ifdef SAVE_GLIDE
dw 0 ; factory extensions disabled, preserve the hook table layout
%else
dw square_test
%endif
%ifdef FX_SEND
dw fx_note, fx_read, fx_write
%ifdef OUT8
dw fx_levels, wet_gain
%endif
%endif
%endif
%endif
%endif
%endif
%endif
%ifdef ENV2_ADSR
dw prepare_env2
; Move the two glide counters into renderer padding at 3F40:06C0.
; Their old 64 bytes become the four per-channel ENV2 banks.
%endif
attack_cc: times 16 db 0
pending_cutoff: db 0
voice_cutoff: times 16 db 0
%endif
depth_cc: times 16 db 0
follow_cc: times 16 db 0
%endif

; Stock OS 4.40 uses DS=0. These bytes are vacant in the stock vector table.
%ifdef VARIABLE8
%define CCSEG cs:
cutoff_cc equ 1306h
start_cc equ 1316h
envelope_cc equ 1326h
%elifdef SWITCH8
; The vector table is live. In particular 008c can change ENV1 sustain.
%define CCSEG cs:
cutoff_cc equ 1300h
start_cc equ 1310h
envelope_cc equ 1320h
%else
%define CCSEG
cutoff_cc equ 004Ah
start_cc equ 005Ah
envelope_cc equ 006Ah
%endif
envelope_parameters equ 03FCh
envelope1_offset equ 0Ch
envelope_cc_base equ 102
voice_table equ 06C76h
voice_size equ 0D8h
voice_channel equ 0Ah
voice_active equ 0B8h

; Store each channel's value with bit 7 set so an untouched channel
; remains on the stock path, including when the requested CC value is zero.
receive_cc:
    push bp
    mov bp, sp
%ifdef ENV2_ADSR
    cmp dl,74
    je .cutoff
    pusha
    cbw                         ; AL = MIDI channel 0..15
    xchg ax,bx
    mov al,dh
    or al,80h
    mov si,.direct
.lookup:
    cmp dl,cs:[si]
    je .found
    add si,3
    cmp si,.end
    jb .lookup
    cmp dl,106
    jne .adsr
    mov cl,64
    call bipolar
    mov cs:[attack_cc+bx],al
    jmp short .done
.direct:
    db 5
    dw time
    db 65
    dw enabled
    db 68
    dw legato
    db 20
    dw start_cc
    db 75
    dw depth_cc
    db 76
    dw follow_cc
.end:
.found:
    add bx,cs:[si+1]
    jmp short .save
.adsr:
    sub dl,102
    cmp dl,8
    ja .fallback
    mov al,dl
    shl al,4
    add bl,al
    add bx,envelope_cc
    cmp dl,5
    jb .scale
    add bx,env2_bank-envelope_cc-80
.scale:
    mov al,dh
    mov cl,99
    mul cl
    mov cl,127
    div cl
    or al,80h
.save:
    mov cs:[bx],al
.done:
    popa
    pop bp
    retf
.fallback:
    popa
    cmp dl,7Ah
    jae .return
    add word [bp+2],15h
    jmp short .return
%else
%ifdef ATTACK_TRACK
    cmp dl, 106
    jne .other_cc
    pusha
    xor bx, bx
    mov bl, al
    ; Signed steps per semitone in units of 1/64. Zero is neutral.
    mov al, dh
    or al, 80h
    mov cl, 64
    call bipolar
    mov cs:[attack_cc+bx], al
    popa
    pop bp
    retf
.other_cc:
%endif
%ifdef ENV2_CC
    cmp dl, 75
    jb .other
    cmp dl, 76
    ja .other
    push bx
    push dx
    mov bl, al
    xor bh, bh
    cmp dl, 75
    je .save
    add bl, 16
.save:
    or dh, 80h
    mov cs:[depth_cc+bx], dh
    pop dx
    pop bx
    pop bp
    retf
.other:
%endif
    cmp dl, 74
    je .cutoff
    cmp dl, 20
    je .start
    cmp dl, envelope_cc_base
    jb .stock
    cmp dl, envelope_cc_base + 3
    jbe .envelope
.stock:
    cmp dl, 7Ah
    jae .return
    ; Replay the original branch to the stock CC < 122 dispatcher.
    add word [bp+2], 0EDDA0h - 0EDD8Bh
    jmp short .return
.start:
    push bx
    push dx
    mov bl, al
    xor bh, bh
    or dh, 80h
    mov CCSEG [start_cc+bx], dh
    pop dx
    pop bx
    jmp short .return
.envelope:
    pusha
    mov bl, dl
    sub bl, envelope_cc_base
    shl bl, 4
    add bl, al
    xor bh, bh
    mov al, dh
    mov cl, 99
    mul cl
    mov cl, 127
    div cl
    or al, 80h
    mov CCSEG [envelope_cc+bx], al
    popa
    jmp short .return
%endif
.cutoff:
    pusha
    mov bl, al
    xor bh, bh
    mov al, dh
    or dh, 80h
    mov CCSEG [cutoff_cc+bx], dh
    mov ch, bl
%ifdef ATTACK_TRACK
    call expand_cutoff
    xor bx, bx
%else
    call cc_coefficient
%endif
    mov si, voice_table
    mov dx, 51A0h
.update_voice:
    cmp byte [si+voice_active], 0
    je .next_voice
    cmp [si+voice_channel], ch
    jne .next_voice
%ifdef ATTACK_TRACK
    call shift_voice
.next_voice:
    inc bx
%else
    out dx, ax
    add dl, 20h
    out dx, ax
    sub dl, 20h
.next_voice:
%endif
    add si, voice_size
    add dl, 2
    cmp dl, 0C0h
    jb .update_voice
    popa
.return:
    pop bp
    retf

; Copy the selected keygroup's four envelope values to per-note scratch.
; The stock calculators read this scratch so modulation and presets stay intact.
%ifdef ENV2_ADSR
; ENV1 has consumed scratch by 1417C. Reuse it for the stock ENV2 math.
prepare_env2:
    pusha
    lea di,[si+14h]
    mov bx,env2_bank-envelope_cc
    jmp short prepare_common
%endif
prepare_envelope:
    pusha
    xor bx, bx
%ifdef ENV2_ADSR
    lea di, [si+envelope1_offset]
prepare_common:
    mov al,[68BCh]
    and ax,15
    add bx,ax
%else
    mov bl, [68BCh]
    and bl, 15
    lea di, [si+envelope1_offset]
%endif
    mov si, envelope_parameters
    mov cx, 4
.parameter:
    mov al, CCSEG [envelope_cc+bx]
    test al, al
    js .override
    mov al, es:[di]
    jmp short .store
.override:
    and al, 7Fh
.store:
    mov [si], al
    inc si
    inc di
    add bx, 16
    loop .parameter
%ifdef ENV2_ADSR
    ; DI points to the velocity field following the chosen ADSR.
    mov al,es:[di]
    mov bp,sp
    mov [bp+14],al
    popa
%else
    popa
    mov al, es:[si+envelope1_offset+4]
%endif
    xlatb
    retf

; The patched call takes the relative start in DX:AX.
; Replay the addition of the stock velocity offset (CX) first.
offset_sample:
    add ax, cx
    adc dx, 0
    push bx
    push cx
    push si
    push di
    push bp
    xor bx, bx
    mov bl, [68BCh]
    cmp bl, 15
    ja .done
    mov bl, CCSEG [start_cc+bx]
%ifdef TRIM_START
    sub bl, 80h                 ; clear presence flag, borrow if unset
    jc .done
    mov bp, bx
    mov si, [68B8h]
    ; NO LOOPS and ONE SHOT use trim end. Rendered chops have
    ; empty loop records, even when the original had a valid loop.
    cmp byte es:[si+19], 2
    jae .trim
%else
    test bl, 80h
    jz .done
    mov bp, bx
    and bp, 127
    mov si, [68B8h]
%endif

    ; DI:CX is the exclusive upper bound, in sample-relative frames.
    ; The L6009's initial endpoint is aligned down in absolute addresses.
    xor bx, bx
    mov bl, es:[si+11h]
    cmp bl, 8
    jae .done
    imul bx, bx, 12
    mov cx, es:[bx+si+26h]
    mov di, es:[bx+si+28h]
    add cx, [68C6h]
    adc di, [68C8h]
    and cx, 0FFC0h
    sub cx, [68C6h]
    sbb di, [68C8h]
    jc .done
    cmp di, es:[si+24h]
    jb .bounded
    ja .trim
    cmp cx, es:[si+22h]
    jbe .bounded
.trim:
    mov cx, es:[si+22h]
    mov di, es:[si+24h]
.bounded:
    sub cx, 1
    sbb di, 0
    jc .done
    sub cx, ax
    sbb di, dx
    jc .done

    ; offset = floor((last - start) * (127 + 99 * CC) / 12700).
    ; Use a three-word product and two 16-bit divisions on the V50.
    push ax
    push dx
    imul bp, bp, 99
    add bp, 127
    mov ax, cx
    mul bp
    mov si, ax
    mov bx, dx
    mov ax, di
    mul bp
    add ax, bx
    adc dx, 0
    mov bp, 12700
    div bp
    mov bx, ax
    mov ax, si
    div bp
    pop dx
    pop cx
    add ax, cx
    adc dx, bx
.done:
    pop bp
    pop di
    pop si
    pop cx
    pop bx
    retf

; First filter output on voice setup. Replay the stock load and OUT.
initial_filter:
%ifdef ATTACK_TRACK
    push bx
    xor bh, bh
    shr bl, 1
    mov al, cs:[pending_cutoff]
    mov cs:[voice_cutoff+bx], al
    pop bx
%endif
    mov ax, [681Ah]
    call override_filter
    out dx, ax
    mov dx, 51C0h
    retf

; Replace the stock conversion calls at coefficient writes. The
; conversion itself is also used outside voice writes and stays intact.
initial_target:
    call stock_coefficient
    call override_filter
    and al, 0FEh
    retf
target:
    call stock_coefficient
    call override_filter
    mov dx, 51C0h
    retf
current:
    call stock_coefficient
    call override_filter
    mov dx, 51A0h
    retf

override_filter:
%ifdef ATTACK_TRACK
    ; CC74 is always applied upstream of the stock modulation calculations.
    ret
%else
    push bx
    push si
    xor bh, bh
    imul si, bx, voice_size / 2
    xor bx, bx
    mov bl, [voice_table+si+voice_channel]
    cmp bl, 15
    ja .done
%ifdef ENV2_CC
    ; When depth is enabled, CC74 was already applied before ENV2.
    test byte cs:[depth_cc+bx], 80h
    jnz .done
    test byte cs:[follow_cc+bx], 80h
    jnz .done
%endif
    mov bl, CCSEG [cutoff_cc+bx]
    test bl, 80h
    jz .done
    mov al, bl
    call cc_coefficient
.done:
    pop si
    pop bx
    ret

cc_coefficient:
    push di
    and al, 7Fh
    ; Expand 7 bits to 8, replicating the high bit into the low bit.
    shl al, 1
    cmp al, 80h
    jb .lookup
    inc al
.lookup:
    xor ah, ah
    call stock_coefficient
    and al, 0FEh
    pop di
    ret
%endif

stock_coefficient:
    or ah, ah
    jz .lookup
    js .zero
    mov al, 0FFh
    jmp short .lookup
.zero:
    xor al, al
.lookup:
    xor ah, ah
    mov di, ax
    shl di, 1
    add di, 0C870h
    push es
%ifdef DISK_BOOT
    ; Disk boot relocates the table to 0F69:C870h.
    mov ax, 0F69h
    mov es, ax
    mov ax, es:[word di+0]
%else
    ; Runtime CS:C870h corresponds to F000:3450h in the stock EPROM.
    mov ax, 0F000h
    mov es, ax
    mov ax, es:[di+3450h-0C870h]
%endif
    pop es
    ret

%ifdef ENV2_CC
; Select the starting cutoff before stock key tracking and envelope math.
filter_base:
    push bx
    xor bx, bx
    mov bl, [68BCh]
    cmp bl, 15
    ja .panel
%ifndef ATTACK_TRACK
    test byte cs:[depth_cc+bx], 80h
    jnz .base
    test byte cs:[follow_cc+bx], 80h
    jz .panel
.base:
%endif
    mov al, CCSEG [cutoff_cc+bx]
    test al, 80h
    jz .panel
%ifdef ATTACK_TRACK
    call expand_cutoff
    mov cs:[pending_cutoff], al
%else
    and ax, 7fh
    shl al, 1
    cmp al, 80h
    cmc
    adc al, 0
%endif
    pop bx
    retf
.panel:
    pop bx
    mov al, es:[si+7]
    xlatb
%ifdef ATTACK_TRACK
    mov cs:[pending_cutoff], al
%endif
    retf

; Replace only the filter depth load. Keep stock XLAT, velocity scaling
; and the separate ENV2 pitch path. Round each half to the nearest panel step.
filter_depth:
    push bx
    push cx
    xor bx, bx
    mov bl, [68BCh]
    cmp bl, 15
    ja .panel
    mov al, cs:[depth_cc+bx]
    test al, 80h
    jz .panel
    mov cl, 50
    call bipolar
    jmp short .lookup
.panel:
    mov al, es:[si+0bh]
.lookup:
    pop cx
    pop bx
    xlatb
    retf

key_follow:
    push bx
    push cx
    xor bx, bx
    mov bl, [68BCh]
    cmp bl, 15
    ja .panel
    mov al, cs:[follow_cc+bx]
    test al, 80h
    jz .panel
    mov cl, 24
    call bipolar
    jmp short .done
.panel:
    mov al, es:[si+8]
.done:
    pop cx
    pop bx
    mov dh, 2bh
    retf

bipolar:
    sub al, 0c0h
    js .negative
    mul cl
    add ax, 31
    mov cl, 63
    div cl
    ret
.negative:
    neg al
    mul cl
    add ax, 32
    shr ax, 6
    neg al
    ret
%endif

%ifdef ATTACK_TRACK
; AH is the inverse attack index after stock velocity and CC102 processing.
; Subtract round((key-64)*amount/64), clamped to the stock rate table.
track_attack:
    push bx
    push cx
    mov cl, ah
    xor ch, ch
    xor bx, bx
    mov bl, [68BCh]
    cmp bl, 15
    ja .done
    mov al, [681Eh]
    sub al, 64
    imul byte cs:[attack_cc+bx]
    test ax, ax
    jns .round
    dec ax
.round:
    add ax, 32
    sar ax, 6
    sub cx, ax
    jns .upper
    xor cx, cx
.upper:
    cmp cx, 99
    jbe .done
    mov cx, 99
.done:
    mov ah, cl
    pop cx
    pop bx
    mov di, 6030h
    mov al, ah
    retf

expand_cutoff:
    and ax, 7fh
    shl al, 1
    cmp al, 80h
    cmc
    adc al, 0
    ret

; Shift both ends of the live ramp like stock 14DCC. Keep its rate and
; the per-voice key, ENV2 and pressure offsets. BX is the voice number.
shift_voice:
    pusha
    xor cx, cx
    mov cl, cs:[voice_cutoff+bx]
    mov cs:[voice_cutoff+bx], al
    sub ax, cx
    jz .done
    mov cx, ax
    add [si+0aah], ax
    add [si+0b4h], ax
    mov ax, [si+0b4h]
    call stock_coefficient
    and al, 0feh
    add dl, 20h
    out dx, ax
    sub dl, 20h
    in ax, dx
    or al, 1                    ; Targets have their low bit cleared.
    ; Invert the cutoff lookup with the same eight probes as stock 14DEB.
    push es
    push word 0f69h
    pop es
    xor bx, bx
    mov di, 100h
.search:
    or bx, di
    cmp ax, es:[bx+0c870h]
    jae .keep
    xor bx, di
.keep:
    shr di, 1
    cmp di, 1
    ja .search
    pop es
    shr bx, 1
    mov ax, bx
    add ax, cx
    call stock_coefficient
    out dx, ax
.done:
    popa
    ret
%endif

%ifdef PORTAMENTO
%include "portamento.inc"
%ifdef SQUARE_TEST
%ifdef SAVE_GLIDE
%include "glide-storage.inc"
%else
%include "square-test.inc"
%endif
%endif
%endif
