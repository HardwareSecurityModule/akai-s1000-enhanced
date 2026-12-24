; Pack four two-bit glide modes per byte to fit the 6.3 payload.
; BX is the program index. AH carries the mode in bits 7:6.
mode_index:
    mov cl, bl
    and cl, 3
    shl cl, 1
    shr bx, 2
    ret
load_mode:
    push bx
    push cx
    call mode_index
    mov ah, cs:[program_auto+bx]
    shl ah, cl
    and ah, 0c0h
    pop cx
    pop bx
    ret
save_mode:
    pusha
    call mode_index
    mov al, 0c0h
    shr al, cl
    shr ah, cl
    not al
    and cs:[program_auto+bx], al
    or cs:[program_auto+bx], ah
    popa
    ret

; Program byte 38h retains stock OFF=0, ON=1. Intermediate 1..99
; uses codes 2..100. Keep older firmware copies separate.
fx_decode:
    test al, al
    jz .done
    dec al
    jnz .done
    mov al, 100
.done:
    ret
fx_read:
    mov al, [es:si]
    cmp word [6294h], 1cb2h
    jne .stock
    mov bx, 1cb6h
    call fx_decode
.stock:
    retf
fx_write:
    cmp bx, 1cb6h
    jne .store
    test al, al
    jz .store
    cmp al, 100
    jb .intermediate
    xor al, al
.intermediate:
    inc al
.store:
    mov [es:si], al
    mov ax, 0
    retf

; Store code+1 to distinguish a received CC zero from no override.
fx_levels times 16 db 0
fx_note:
    push bx
    push cx
    push ax
    xor bx, bx
    mov bl, [68bch]
    and bl, 15
    mov al, cs:[fx_levels+bx]
    sub al, 1
    jnc .code
    mov al, [es:si+38h]
    call fx_decode
    mov cl, 7
    mul cl
    add ax, 50
    mov cl, 100
    div cl
.code:
    shl al, 5
    mov cl, al
    pop ax
    or ah, cl
    pop cx
    pop bx
    retf

; Apply on the current channel only, preserving the lower routing bits.
; Write directly, avoiding the stock full voice refresh and envelope edits.
fx_cc:
    cmp al, 15
    jbe .valid
    retf
.valid:
    pusha
    xor bx, bx
    mov bl, al
    mov ch, al
    mov al, dh
    shr al, 4
    inc al
    mov cs:[fx_levels+bx], al
    dec al
    shl al, 5
    mov cl, al
    mov si, voice_table
    mov dx, 5060h
.loop:
    cmp byte [si+voice_active], 0
    je .next
    cmp [si+voice_channel], ch
    jne .next
    mov ax, [si+84h]
    and ah, 1fh
    or ah, cl
    mov [si+84h], ax
    out dx, ax
.next:
    add si, voice_size
    add dl, 2
    cmp dl, 80h
    jb .loop
    popa
    retf
