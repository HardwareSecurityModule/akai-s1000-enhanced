; 6.41 test. Reuse stock level-delta code (14C82) on the wet voice only.
; FS/GS are unavailable on the V50. Keep the payload tables in ES.
send8:
%ifdef VARIABLE8
    ; CS=3a00, MIDI data at 3a64. DI is twice the voice number.
    cmp al,15
    ja .return
    pusha
    xor bx,bx
    mov bl,al
    inc dh
    mov [cs:640h+LEVELS+bx],dh
    xor di,di
    mov si,6c76h
.loop:
    cmp bl,[si+0ah]
    jne .next
    mov dl,[si+0b8h]
    test dl,dl
    jz .next
    mov al,[cs:640h+GAINS+di]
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
    mov [cs:640h+GAINS+di],dh
    sub al,dh
    jz .enable
    neg al
    cbw
    pusha
    mov bx,di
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
    add dx,di
    out dx,ax
    pop dx
.next:
    add si,0d8h
    inc di
    inc di
    cmp di,32
    jb .loop
    popa
.return:
    retf
%else
    cmp al,15
    ja .return
    pusha
%ifdef SEND_TRACE
    call trace_send
%endif
    push es
    mov bx,3a64h
    mov es,bx
    xor bx,bx
    mov bl,al
    mov bh,0
%ifdef SWITCH8
    ; CC91 0..63 off, 64..127 on. Never modify amplitude or envelopes.
    shr dh,6
%endif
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
%ifndef SWITCH8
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
%endif
    mov ah,17h
.route:
%ifdef SEND_TRACE
    mov byte [35b9h+7],'Y'
%endif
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

%endif
; Third factory program shares the built-in sine, program 01 channel 1.
sine8:
%ifdef VARIABLE8
    retf
    times 1946h-15c0h-($-chop_base) db 0
    ; 3a00:1946 aliases 3a64:1306. Keep controllers clear of the IVT.
    times 96 db 0
%elifdef SWITCH8
    retf
    times 1940h-15c0h-($-chop_base) db 0
    ; 3a00:1940 = 3a64:1300, private MIDI tables in the unused factory routine.
    times 96 db 0
%else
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
%endif
