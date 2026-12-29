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
%ifdef OUT8
; Only a dedicated mono 8, stereo 0 layer uses the send. Leave all
; original program data intact. No voice drives the physical FX jack.
wet_gain times 32 db 0
pending_gain db 0
fx_note:
    mov byte cs:[pending_gain],0
%ifdef SWITCH8
    ; 3a64:1c9f aliases pair_stage at 3a00:22df.
    cmp byte cs:[1c9fh],2
    jne .check
    mov ah,17h
    mov byte cs:[pending_gain],1
    retf
.check:
    cmp byte [es:si+16h],0ffh
    jne .done
    cmp byte [es:si+17h],0
    je .done
    cmp byte [67feh],0
    je .done
    push bx
    xor bx,bx
    mov bl,[68bch]
    and bl,15
    mov bl,cs:[fx_levels+bx]
    cmp bl,1
    pop bx
    je .done
    ja .enable
    cmp byte [es:si+38h],0
    je .done
.enable:
    mov byte cs:[1c9fh],1
.done:
    retf
%else
%ifdef PAIRED
    call 2f60h:09b0h
    jc .done
%else
    cmp ah,17h
    jne .done
    cmp byte [es:si+17h],0
    jne .done
%endif
    push ax
    push bx
    push dx
    xor bx,bx
    mov bl,[68bch]
    and bl,15
    mov al,cs:[fx_levels+bx]
    test al,al
    jnz .level
    mov al,[es:si+38h]
    call fx_decode
    mov dl,127
    mul dl
    add ax,50
    mov dl,100
    div dl
    inc al
.level:
    mov cs:[pending_gain],al
    cmp al,1
    je .mute
    xor ah,ah
    sub ax,128
    add [695eh],ax
    pop dx
    pop bx
    pop ax
.done:
    retf
.mute:
    pop dx
    pop bx
    pop ax
    mov ah,7
    retf
%endif
fx_cc:
%ifdef SLICE_EDIT
    jmp 3a00h:18c0h
%else
    jmp 3a00h:18b0h
%endif
%else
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
%endif
