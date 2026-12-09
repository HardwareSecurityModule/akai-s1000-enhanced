bits 16
cpu 186
org 0

dw receive_cc, select_sample, quantize_copy_chunk, begin_depths, finish_depths

depth equ 004Ah
batch_state equ 005Ch
batch_source equ 005Dh
batch_suffix equ 005Eh
sample_name equ 3
sample_partner equ 88h
zone_sample equ 68B8h

receive_cc:
    push bp
    mov bp, sp
    cmp dl, 106
    jne .stock
    push bx
    push dx
    xor bx, bx
    mov bl, al
    shr dh, 5
    mov [depth+bx], dh
    pop dx
    pop bx
    jmp short .return
.stock:
    cmp dl, 7Ah
    jae .return
    add word [bp+2], 0DDA0h - 0DD8Bh
.return:
    pop bp
    retf

; The stock caller has resolved the zone's sample pointer in AX and ES
; points to the sample headers. Update only the pointer for this note.
select_sample:
    mov [zone_sample], ax
    pushf
    pusha
    mov di, ax
    xor bx, bx
    mov bl, [68BCh]
    cmp bl, 15
    ja .return
    mov bl, [depth+bx]
    test bl, bl
    jz .return
    cmp word es:[di+sample_partner], -1
    jne .return
    call clean_suffix
    jc .return
    mov bp, di
    sub bp, ax
    mov di, ax
    shl bx, 1
    mov dx, cs:[suffixes+bx]
    mov cx, [62F8h]                    ; Count of loaded sample headers
    jcxz .return
    mov bx, [62F6h]                    ; Skip program pointers
    shl bx, 1
    add bx, 0A8F6h
.search:
    mov si, [bx]
    add bx, 2
    cmp word es:[bp+si], dx
    jne .next
    cmp word es:[si+sample_partner], -1
    jne .next
    push cx
    push si
    push di
    push ds
    push es
    pop ds
    cld
    add si, sample_name
    add di, sample_name
    mov cx, bp
    sub cx, sample_name
    repe cmpsb                       ; Match the name up to the depth digits
    jne .unwind
    add si, 2
    add di, 2
    mov cx, 13
    sub cx, bp
    jcxz .metadata
    repe cmpsb                       ; Match the remaining name padding
    jne .unwind
.metadata:
    add si, 11
    add di, 11
    mov cx, 6
    repe cmpsw                       ; Length, trim start and trim end
.unwind:
    pop ds
    pop di
    pop si
    pop cx
    jne .next
    mov [zone_sample], si
    jmp short .return
.next:
    loop .search
.return:
    popa
    popf
    mov bl, dh                       ; Replay displaced stock instruction
    retf

suffixes dw 0601h, 0001h, 0A08h, 0A06h
masks dw 0FFFFh, 0FFC0h, 0FF00h, 0FC00h
hold_masks dw 1, 3, 7

; Find "-16" at the end of a padded Akai name. Return ES:DI at the "1".
clean_suffix:
    add di, 14
    mov cx, 9
.trim:
    cmp byte es:[di], 10
    jne .digits
    dec di
    loop .trim
    jmp short .invalid
.digits:
    dec di
    cmp word es:[di], 0601h
    jne .invalid
    cmp byte es:[di-1], 27h
    jne .invalid
    clc
    ret
.invalid:
    stc
    ret

; Process the stock CPU transfer buffer immediately before the destination
; write. The near return addresses identify the front-panel COPY call chain
; in the disk-loaded OS. Other callers of the transfer routine stay stock.
quantize_copy_chunk:
    push bp
    mov bp, sp
    cmp word [bp+6], 5300h           ; Return from BF0Bh to BEE0h
    jne .return
    cmp word [bp+10], 52C6h          ; Return from BEA7h to BEA6h
    jne .return
    cmp word [bp+12], 363Dh          ; Return from BE69h to A21Dh
    jne .return
    cmp byte [batch_state], 1
    jb .return
    cmp byte [batch_state], 3
    ja .return
    jcxz .return
    pusha
    xor bx, bx
    mov bl, [batch_state]
    shl bx, 1
    mov di, cs:[masks+bx]
    mov bx, cs:[hold_masks+bx-2]
    ; Stock COPY transfers 2048-word chunks. Each hold length divides 2048,
    ; so only the final chunk can end partway through a hold.
    xor dx, dx
.word:
    test dx, bx
    jnz .held
    mov ax, [si]
    and ax, di
.held:
    mov [si], ax
    inc dx
    add si, 2
    loop .word
    popa
.return:
    pop bp
    cmp word [653Ch], 100h           ; Replay stock gain check and flags
    retf

; The ED.2 BIT action uses the ordinary COPY allocator three times.
; Restart the copy using the original sample index after each successful copy.
begin_depths:
    push bp
    mov bp, sp
    pusha
    push es
    xor al, al
    xchg al, [batch_state]
    cmp al, 0FFh
    jne .return
    mov es, [048Eh]
    xor ax, ax
    mov al, [646Ah]
    mov [batch_source], al
    add ax, [62F6h]
    shl ax, 1
    mov bx, ax
    mov si, [bx+0A8F6h]
    cmp word es:[si+sample_partner], -1
    jne .cancel
    mov di, si
    call clean_suffix
    jc .cancel
    sub di, si
    add di, 6BE3h - sample_name
    mov [batch_suffix], di
    push ds
    push es
    pop ds
    xor ax, ax
    mov es, ax
    add si, sample_name
    mov di, 6BE3h
    mov cx, 12
    rep movsb
    pop ds
    mov di, [batch_suffix]
    mov word [di], 0001h
    mov byte [batch_state], 1
    jmp short .return
.cancel:
    mov word [bp+2], 364Ah          ; Return from the stock COPY action
.return:
    pop es
    popa
    pop bp
    cmp byte [62F8h], 0FAh
    retf

; The builder places this tail in a separate block of vacant vectors.
; Keep all branches local and access only DS data here.
finish_depths:
    mov al, [batch_state]
    test al, al
    jz .finish
    inc al
    cmp al, 4
    jae .finish
    mov [batch_state], al
    cmp al, 2
    mov ax, 0A08h
    je .suffix
    mov al, 6
.suffix:
    mov bx, [batch_suffix]
    mov [bx], ax
    mov al, [batch_source]
    mov [646Ah], al
    pop ax                          ; Drop the far return IP, keep its CS
    push word 35DBh                 ; Repeat at the stock capacity branch
    cmp byte [62F8h], 0FAh
    retf
.finish:
    mov byte [batch_state], 0
    add sp, 4
    push word 364Ah                 ; Stock COPY return
    push word 0FBFh                 ; Stock display update
    push word 0F69h                 ; Stock runtime code segment
    push word 302Dh                 ; Stock sample selection update
    retf
