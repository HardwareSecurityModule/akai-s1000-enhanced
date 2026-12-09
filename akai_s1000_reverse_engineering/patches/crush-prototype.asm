bits 16
cpu 186
org 0

depth equ 004Ah
rate equ 004Bh
voice_table equ 06C76h
voice_size equ 0D8h

receive_cc:
    push bp
    mov bp, sp
    cmp dl, 106
    jb .stock
    cmp dl, 107
    ja .stock
    pusha
    push es
    mov bl, al
    mov es, [048Eh]              ; Sample header segment
    mov si, voice_table
    mov cx, 16
.voice:
    cmp byte [si+0B8h], 0
    je .next
    cmp [si+0Ah], bl
    jne .next
    mov di, [si+6]               ; Voice's sample header pointer
    ; Match an entire Akai-encoded CRUSH name. Accept exactly 256 mono frames.
    cmp byte es:[di], 3
    jne .next
    cmp word es:[di+3], 1C0Dh    ; CR
    jne .next
    cmp word es:[di+5], 1D1Fh    ; US
    jne .next
    cmp word es:[di+7], 0A12h    ; H and a space
    jne .next
    cmp word es:[di+9], 0A0Ah
    jne .next
    cmp word es:[di+11], 0A0Ah
    jne .next
    cmp word es:[di+13], 0A0Ah
    jne .next
    cmp word es:[di+1Ah], 256
    jne .next
    cmp word es:[di+1Ch], 0
    jne .next
    cmp word es:[di+88h], -1     ; No stereo partner
    je .matched
.next:
    add si, voice_size
    loop .voice
    jmp short .done
.matched:
    mov al, dh
    shr al, 4
    cmp dl, 106
    jne .rate
    mov [depth], al
    jmp short .render
.rate:
    mov [rate], al
.render:
    pushf
    cli                        ; Keep the shared waveform address port stable
    mov dx, 40E0h
    mov ax, es:[di+16h]
    out dx, ax
    mov dx, 40E8h
    mov ax, es:[di+18h]
    out dx, ax
    mov cl, [depth]
    shl cl, 1
    mov bp, -1
    shl bp, cl                 ; 16, 14, …, 2 effective bits
    mov cl, [rate]
    mov bx, -1
    shl bx, cl                 ; Hold 1, 2, …, 128 source frames
    xor si, si
    mov cx, 256
    mov dx, 40F0h
.frame:
    mov ax, si
    and ax, bx
    test al, 80h
    jz .ascending
    not al
.ascending:
    imul ax, ax, 509            ; Use low bits even at the gentlest depth settings
    sub ax, 7E41h
    and ax, bp
    out dx, ax
    inc si
    loop .frame
    popf
.done:
    pop es
    popa
    jmp short .return
.stock:
    cmp dl, 7Ah
    jae .return
    add word [bp+2], 0DDA0h - 0DD8Bh
.return:
    pop bp
    retf
