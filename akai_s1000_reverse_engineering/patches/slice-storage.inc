; S1000 private 6.53. Only use EMPTY loop records 3..8. Duration
; words at 72+12*n always stay zero. PCM and loop count are untouched.
; ES:SI sample. DS switched to the editor's segment only in the two
; panel entry points. Echo state by label offsets checked in virtual-chop.
    times 780h-($-$$) db 0
    jmp near recall
    jmp near store
    jmp near verify
ncut equ 15cah
sname equ 15cbh
custom equ 1a09h
cursor equ 1a0ah
quantum equ 1a0bh
marks equ 1a0dh
slot_id equ 1a51h
alloc equ 1a53h
through equ 1a6ah

; Rolling check includes allocation length, trim, settings and all
; marker bytes. No heap pointer or sample name (relocation/rename).
digest:
    xor ax,ax
    mov bx,26
.loop:
    rol ax,3
    xor ax,[es:si+bx]
    add bx,2
    cmp bx,38
    jne .skip
    mov bx,62
.skip:
    cmp bx,70
    jne .test
    mov bx,72
.test:
    cmp bx,134
    jb .loop
    ret
verify:
    pusha
    call valid
    popa
    retf
valid:
    cmp word [es:si+62],'SC'
    jne .bad
    cmp word [es:si+64],'01'
    jne .bad
    cmp byte [es:si+16],2
    ja .bad
    mov bx,72
.duration:
    cmp word [es:si+bx],0
    jne .bad
    add bx,12
    cmp bx,134
    jb .duration
    mov al,[es:si+66]
    dec al
    cmp al,15
    ja .bad
    cmp al,[es:si+83]
    jb .bad
    mov al,[es:si+67]
    cmp al,3
    ja .bad
    test al,1
    jnz .sum
    test al,al
    jnz .bad
    mov al,[es:si+66]
    cmp al,2
    jb .bad
    mov ah,al
    dec ah
    test al,ah
    jnz .bad
.sum:
    call digest
    cmp ax,[es:si+70]
    jne .bad
    clc
    ret
.bad:
    stc
    ret

recall:
    pusha
    push ds
    push word 3a00h
    pop ds
    xor ax,ax
    mov [custom],al
    mov [through],al
    mov [ncut],al
    mov [cursor],al
    mov word [quantum],1
    cmp byte [es:si+16],2
    ja .locked
    call valid
    jnc .decode
    mov bx,62
.empty:
    cmp word [es:si+bx],0
    jne .locked
    add bx,2
    cmp bx,134
    jb .empty
    clc
    jmp .out
.locked:
    stc
    jmp .out
.decode:
    mov bx,10
.name:
    mov ax,[es:si+bx+3]
    mov [sname+bx],ax
    sub bx,2
    jnc .name
    mov [slot_id],si
    mov ax,[es:si+26]
    mov [alloc],ax
    mov ax,[es:si+28]
    mov [alloc+2],ax
    mov al,[es:si+66]
    mov [ncut],al
    mov al,[es:si+67]
    shr al,1
    mov [through],al
    jnc .ok
    mov byte [custom],1
    mov al,[es:si+83]
    mov [cursor],al
    mov ax,[es:si+68]
    mov [quantum],ax
    mov ax,[es:si+30]
    mov [marks],ax
    mov ax,[es:si+32]
    mov [marks+2],ax
    xor di,di
    mov bx,74
.next:
    add di,4
    mov ax,di
    shr ax,2
    cmp al,[ncut]
    je .end
    mov ax,[es:si+bx]
    mov [marks+di],ax
    mov al,[es:si+bx+2]
    xor ah,ah
    mov [marks+di+2],ax
    call bump
    jmp .next
.end:
    mov ax,[es:si+34]
    mov dx,[es:si+36]
    cmp dx,[es:si+28]
    jb .plus
    ja .cap
    cmp ax,[es:si+26]
    jb .plus
.cap:
    mov ax,[es:si+26]
    mov dx,[es:si+28]
    jmp .save
.plus:
    add ax,1
    adc dx,0
.save:
    mov [marks+di],ax
    mov [marks+di+2],dx
.ok:
    clc
.out:
    pop ds
    popa
    retf

bump:
    add bx,3
    cmp bl,83
    je .pad
    cmp bl,95
    je .pad
    cmp bl,107
    je .pad
    cmp bl,119
    jne .ret
.pad:
    add bx,3
.ret:
    ret
store:
    pusha
    push ds
    push word 3a00h
    pop ds
    ; Invalidate first, publish tag last. Called only after successful recall.
    xor ax,ax
    mov bx,62
.clear:
    mov [es:si+bx],ax
    add bx,2
    cmp bx,134
    jb .clear
    mov al,[ncut]
    test al,al
    jz .done
    mov [es:si+66],al
    mov word [es:si+64],'01'
    cmp byte [custom],0
    je .publish
    mov al,[through]
    shl al,1
    inc al
    mov [es:si+67],al
    mov ax,[quantum]
    mov [es:si+68],ax
    mov al,[cursor]
    mov [es:si+83],al
    xor cx,cx
    mov cl,[ncut]
    dec cx
    jz .publish
    mov di,4
    mov bx,74
.next:
    mov ax,[marks+di]
    mov [es:si+bx],ax
    mov al,[marks+di+2]
    mov [es:si+bx+2],al
    add di,4
    call bump
    loop .next
.publish:
    mov word [es:si+62],'SC'
    call digest
    mov [es:si+70],ax
.done:
    pop ds
    popa
    retf
