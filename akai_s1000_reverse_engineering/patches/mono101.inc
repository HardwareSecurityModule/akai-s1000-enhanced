; At 138D0 the stock program/channel/range checks have passed.
; Override only the allocator's temporary polyphony (zero based).
mono_program:
    mov al, [es:si+11h]
    mov [67feh], al
    pusha
    mov ax, si
    call program_index
    jc .stock
    cmp PANEL_MODE, 0
    jns .stock
    mov byte [67feh], 0
    xor ax, ax
    mov al, ch
    cmp al, 15
    ja .stock
    mov di, ax
%ifdef SLICE_EDIT
    cmp byte cs:[held_count+di], 2
%else
    cmp byte [held_count+di], 2
%endif
    jb .stock
    mov dh, [68bdh]
    mov si, voice_table
    xor bp, bp
.scan:
    mov ax, [68b2h]
    cmp [si], ax
    jne .next
    cmp [si+voice_channel], ch
    jne .next
    call mono_active
    jc .next
    ; A release tail, pedal or unrelated split must not start a phrase.
    push si
    push bx
    mov ah, [si+0bh]
    mov bx, di
    call held_list
.find:
%ifdef SLICE_EDIT
    cmp ah, cs:[si]
%else
    cmp ah, [si]
%endif
    je .held
    inc si
    loop .find
    pop bx
    pop si
    jmp short .next
.held:
    pop bx
    pop si
    call retune
    popa
    push bp
    mov bp, sp
    add word [bp+2], 138fdh-138d5h   ; continue with next program
    pop bp
    retf
.next:
    add si, voice_size
    add bp, 2
    cmp bp, 32
    jb .scan
.stock:
    popa
    retf

mono_active:
    mov al, [si+voice_active]
    dec al
    cmp al, 3
    jae .inactive
    test byte [si+0cbh], 1
    jnz .inactive
    ret
.inactive:
    stc
    ret

; Change key ownership before the stock note-off scan. Other programs
; on the same channel still receive their normal release.
mono_return:
    call held_list
    jcxz .done
    push es
    mov es, [048eh]
    mov di, bx
    mov ah, dl
    mov al, bl
    mov dx, ax
    xor bp, bp
.scan:
    imul si, bp, voice_size/2
    add si, voice_table
    cmp [si+voice_channel], dx
    jne .next
    call mono_active
    jc .next
    push dx
    mov ax, [si]
    call program_index
    pop dx
    jc .next
    cmp PANEL_MODE, 0
    jns .next
    push bx
    push si
    mov ax, [si]
    mov bx, di
    call held_list
    mov bx, ax                   ; header offset
    add si, cx
.key:
    dec si
%ifdef SLICE_EDIT
    mov al, cs:[si]
%else
    mov al, [si]
%endif
    cmp al, [es:bx+13h]
    jb .skip
    cmp al, [es:bx+14h]
    jbe .found
.skip:
    loop .key
    pop si
    pop bx
    jmp short .next
.found:
    pop si
    pop bx
    push dx
    mov dh, al
    call retune
    pop dx
.next:
    add bp, 2
    cmp bp, 32
    jb .scan
    pop es
.done:
    ret

; SI voice, BP doubled voice index, BX program slot, DI channel, DH key.
; Move the base by whole semitones, compensating the instantaneous
; offset so an interrupted slide continues from its current pitch.
retune:
    mov ah, dh
    sub ah, [si+0bh]
    mov [si+0bh], dh
    xor al, al
    ; Keep transposed samples inside the glide engine's Q8.8 range.
    mov cx, [si+0a8h]
    add ax, cx
    jo .high
    jns .valid
    xor ax, ax
    jmp short .valid
.high:
    mov ax, 7fffh
.valid:
    mov [si+0a8h], ax
    sub ax, cx
    sub cs:[offset+bp], ax
    mov ax, cs:[offset+bp]
    mov cs:[start+bp], ax
    mov al, cs:[enabled+di]
    and al, 0c0h
    cmp al, 80h
    mov ax, 1
    je .duration
    mov al, cs:[time+di]
    test al, al
    js .time
    mov al, cs:[program_glide+bx]
.time:
    and ax, 7fh
    shl ax, 4
    add ax, 4
.duration:
    mov cs:[total+bp], ax
    mov cs:[remaining+bp], ax
    ret
