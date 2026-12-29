; Experimental 6.56. Reuse the stock note allocator on the current zone.
; Return through the existing RETF bridge in the stock segment.
%macro stock_call 1
    push cs
    push word %%resume
    push word 8dcfh
    push word 0f69h
    push word %1-6be0h
    retf
%%resume:
%endmacro
    times (2254h-15c0h)-($-chop_base) db 0
pair_zone:
    mov byte [cs:pair_stage],0
    stock_call 13b6ah
    cmp byte [cs:pair_stage],1
    jne .done
    pusha
    mov si,6c76h
    mov cx,16
    xor ax,ax
    mov ah,[68c1h]
.scan:
    cmp byte [si+0b8h],0
    je .free
    cmp [si+0fh],ah
    jne .next
    inc al
    jmp .next
.free:
    or ch,1
.next:
    add si,0d8h
    dec cl
    jnz .scan
    test ch,ch
    jz .skip
    cmp al,[67feh]
    ja .skip
    mov byte [cs:pair_stage],2
    stock_call 13b6ah
.skip:
    popa
.done:
    mov byte [cs:pair_stage],0
    stock_call 1444bh
    retf
    times (22cch-15c0h)-($-chop_base) db 0
pair_stereo:
    mov al,[es:si+17h]
    xlatb
    cmp byte [cs:pair_stage],2
    jne .done
    xor al,al
.done:
    retf
    times (22dfh-15c0h)-($-chop_base) db 0
pair_stage db 0
