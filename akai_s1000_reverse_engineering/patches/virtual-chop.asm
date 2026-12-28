bits 16
cpu 186
org 15c0h
    jmp short action
    dw prepare, start, pitch, guard
; One volatile selection by Akai name. Each voice receives independent
; packed bounds in its ordinary voice record. No edits to sample RAM.
count db 8
picked db 13,18,25,26,10,29,25,31,28,13,15,10
slicing db 0
first dd 0
last dd 0
text equ 2e2eh
action:
    push es
    pusha
    mov es,[048eh]
    xor bx,bx
    mov bl,[646ah]
    cmp bl,[62f8h]
    jae .off
    add bx,[62f6h]
    shl bx,1
    mov si,[bx+0a8f6h]
    cmp byte [es:si],3
    jne .off
    cmp word [es:si+88h],-1
    jne .stereo
    call matches
    jne .eight
    cmp byte [cs:count],8
    je .sixteen
    cmp byte [cs:count],16
    je .four
    cmp byte [cs:count],4
    je .two
    cmp byte [cs:count],2
    je .off
.eight:
    xor bx,bx
.copy:
    mov ax,[es:si+bx+3]
    mov [cs:picked+bx],ax
    add bx,2
    cmp bx,12
    jb .copy
    mov al,8
    mov dx,'08'
    mov cx,'43'
    jmp short .show
.sixteen:
    mov al,16
    mov dx,'16'
    mov cx,'51'
    jmp short .show
.two:
    mov al,2
    mov dx,'02'
    mov cx,'37'
    jmp short .show
.four:
    mov al,4
    mov dx,'04'
    mov cx,'39'
    jmp short .show
.stereo:
    mov dx,'ST'
    jmp short .disable
.off:
    mov dx,'--'
.disable:
    xor al,al
    mov cx,'--'
.show:
    test al,al
    jz .set
    push ax
    push dx
    push cx
    xor ah,ah
    mov bx,ax
    mov ax,[es:si+34]
    mov dx,[es:si+36]
    sub ax,[es:si+30]
    sbb dx,[es:si+32]
    jc .small
    add ax,1
    adc dx,0
    shr ax,12
    shl dx,4
    or ax,dx
    cmp ax,bx
    jae .valid
.small:
    pop cx
    pop dx
    pop ax
    cmp al,16
    je .four
    cmp al,8
    je .four
    cmp al,4
    je .two
    mov dx,'SZ'
    jmp .disable
.valid:
    pop cx
    pop dx
    pop ax
.set:
    mov [cs:count],al
    mov [text+5],dx
    mov [text+11],cx
    mov word [text+8],'36'
    mov byte [text+10],'-'
    test al,al
    jnz .done
    mov word [text+8],'OF'
    mov byte [text+10],'F'
    mov word [text+11],'  '
.done:
    popa
    pop es
    mov ax,0f9eh
    retf

matches:
    xor bx,bx
.next:
    mov ax,[es:si+bx+3]
    cmp ax,[cs:picked+bx]
    jne .ret
    add bx,2
    cmp bx,12
    jb .next
.ret:
    ret

prepare:
    pushf
    pusha
    mov byte [cs:slicing],0
    mov al,[68bdh]
    sub al,36
    cmp al,[cs:count]
    jae .normal
    cmp word [es:si+88h],-1
    jne .normal
    call matches
    jne .normal
%ifdef SLICE_EDIT
    cmp byte [cs:manual],0
    je .equal
    call marker_voice
    jc .normal
    jmp .activate
.equal:
%endif
    mov ax,[es:si+34]
    mov dx,[es:si+36]
    cmp dx,[es:si+28]
    ja .normal
    jb .valid
    cmp ax,[es:si+26]
    ja .normal
    je .span
.valid:
    add ax,1
    adc dx,0
.span:
    sub ax,[es:si+30]
    sbb dx,[es:si+32]
    jc .normal
    cmp dx,100h
    ja .normal
    mov bp,ax
    mov di,dx
    mov cl,1
    cmp byte [cs:count],2
    je .shift
    inc cl
    cmp byte [cs:count],4
    je .shift
    inc cl
    cmp byte [cs:count],8
    je .shift
    inc cl
.shift:
    call divide
    test dx,dx
    jnz .go
    cmp ax,4096
    jb .normal
.go:
    xor ax,ax
    xor dx,dx
    mov bl,[68bdh]
    sub bl,36
    jz .bounds
.mul:
    add ax,bp
    adc dx,di
    dec bl
    jnz .mul
.bounds:
    push ax
    push dx
    call divide
    add ax,[es:si+30]
    adc dx,[es:si+32]
    mov [cs:first],ax
    mov [cs:first+2],dx
    pop dx
    pop ax
    add ax,bp
    adc dx,di
    call divide
    add ax,[es:si+30]
    adc dx,[es:si+32]
    sub ax,1
    sbb dx,0
    mov [cs:last],ax
    mov [cs:last+2],dx
.activate:
%ifdef PHRASES
    call slice_mode
%else
    mov word [68c4h],3
%endif
    mov byte [cs:slicing],1
.normal:
    popa
    cmp byte [cs:slicing],0
    je .stock
    mov ax,[cs:last]
    mov dx,[cs:last+2]
    popf
    retf
.stock:
    mov ax,[es:si+22h]
    mov dx,[es:si+24h]
    popf
    retf

divide:
    push cx
    xor ch,ch
.next:
    shr dx,1
    rcr ax,1
    loop .next
    pop cx
    ret

start:
    cmp byte [cs:slicing],0
    je .cc
    mov ax,[cs:first]
    mov dx,[cs:first+2]
    retf
.cc:
    jmp 03a64h:CC_START
pitch:
    cmp byte [cs:slicing],0
    je .stock
    push si
    mov si,[68b8h]
    mov ah,[es:si+2]
    pop si
.stock:
    xor al,al
    add ax,[695ah]
    retf

; Last complete 64-frame page repeats under the stock one-shot fade.
; Hardware cannot fetch the following attack if the periodic task is late.
guard:
    pushf
    pusha
    cmp byte [cs:slicing],1
    jne .out
    mov ax,[cs:last]
    mov dx,[cs:last+2]
    add ax,[68c6h]
    adc dx,[68c8h]
    add ax,1
    adc dx,0
    sub ax,64
    sbb dx,0
    mov cx,dx
    shr cx,6
    and cl,3
    shl dx,10
    shr ax,6
    or ax,dx
    mov bp,ax
    mov dx,4080h
    or dl,bl
    xor ax,ax
    out dx,ax
    mov dx,40a0h
    or dh,cl
    or dl,bl
    mov ax,bp
    out dx,ax
    mov dx,4360h
    xor dh,cl
    or dl,bl
    not ax
    out dx,ax
.out:
    popa
    popf
    mov dx,5160h
    or dl,bl
    retf
%ifdef OUT8
%ifdef SLICE_EDIT
    times 300h-($-$$) db 0
%else
    times 2f0h-($-$$) db 0
%endif
    jmp near send8
    jmp near sine8
%include "send8.inc"
%ifdef SLICE_EDIT
    times (1a00h-15c0h)-($-$$) db 0
%include "slice-edit.inc"
%endif
%endif
