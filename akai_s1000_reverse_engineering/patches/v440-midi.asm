bits 16
cpu 186
org 0

; Far entry offsets are read by the build script from this table.
dw receive_cc, offset_sample, initial_filter, initial_target, target, current, prepare_envelope

; Stock OS 4.40 uses DS=0. These bytes are vacant in the stock vector table.
cutoff_cc equ 004Ah
start_cc equ 005Ah
envelope_cc equ 006Ah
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
    mov [start_cc+bx], dh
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
    mov [envelope_cc+bx], al
    popa
    jmp short .return
.cutoff:
    pusha
    mov bl, al
    xor bh, bh
    mov al, dh
    or dh, 80h
    mov [cutoff_cc+bx], dh
    mov ch, bl
    call cc_coefficient
    mov si, voice_table
    mov dx, 51A0h
.update_voice:
    cmp byte [si+voice_active], 0
    je .next_voice
    cmp [si+voice_channel], ch
    jne .next_voice
    out dx, ax
    add dl, 20h
    out dx, ax
    sub dl, 20h
.next_voice:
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
prepare_envelope:
    pusha
    xor bx, bx
    mov bl, [68BCh]
    and bl, 15
    lea di, [si+envelope1_offset]
    mov si, envelope_parameters
    mov cx, 4
.parameter:
    mov al, [envelope_cc+bx]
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
    popa
    mov al, es:[si+envelope1_offset+4]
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
    mov bl, [start_cc+bx]
    test bl, 80h
    jz .done
    mov bp, bx
    and bp, 127
    mov si, [68B8h]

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
    push bx
    push si
    xor bh, bh
    imul si, bx, voice_size / 2
    xor bx, bx
    mov bl, [voice_table+si+voice_channel]
    cmp bl, 15
    ja .done
    mov bl, [cutoff_cc+bx]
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
