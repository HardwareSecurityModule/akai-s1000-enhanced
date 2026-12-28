; Reuse stock level-delta code (14C82) on the wet voice only.
; FS/GS are unavailable on the V50. Keep the payload tables in ES.
send8:
    cmp al,15
    ja .return
    pusha
    push es
    mov bx,3a64h
    mov es,bx
    xor bx,bx
    mov bl,al
    mov bh,0
    inc dh
    mov [es:LEVELS+bx],dh
    mov bh,al
    xor bl,bl
    mov si,6c76h
.loop:
    cmp bh,[si+0ah]
    jne .next
    mov dl,[si+0b8h]
    test dl,dl
    jz .next
    mov di,bx
    and di,1fh
    mov al,[es:GAINS+di]
    test al,al
    jz .next
    mov ah,[si+85h]
    and ah,0efh
    cmp ah,7
    jne .next
    cmp dh,1
    je .route
    cmp al,1
    jne .adjust
    mov al,128
.adjust:
    mov [es:GAINS+di],dh
    sub al,dh
    jz .enable
    neg al
    cbw
    pusha
    push cs
    push word .resume
    push word 8dcfh
    push word 0f69h
    push word 14c82h-6be0h
    retf
.resume:
    popa
.enable:
    mov ah,17h
.route:
    push dx
    mov al,[si+84h]
    mov [si+85h],ah
    mov dx,5060h
    or dl,bl
    out dx,ax
    pop dx
.next:
    add si,0d8h
    add bl,2
    cmp bl,32
    jb .loop
    pop es
    popa
.return:
    retf

; Third factory program shares the built-in sine, program 01 channel 1.
sine8:
    cld
    push ds
    pop es
    mov si,13f9h
    mov di,88f6h
    mov cx,150
    rep movsw
    mov si,15bbh
    mov di,88f6h+150+34
    mov cx,6
    rep movsw
    mov si,88f6h
    mov bx,88f6h+150
    mov [si+1],bx
    mov word [si+16h],7
    mov byte [si+38h],0
    mov di,88f6h+3
    push si
    mov si,.name
    mov cx,6
    cs rep movsw
    pop si
    push word 09bf7h-06be0h
    push word 0f69h
    push word 0a22bh-06be0h
    retf
.name db 29,19,24,15,10,29,15,24,14,10,8,10
