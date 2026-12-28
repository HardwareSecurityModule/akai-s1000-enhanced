; Extend the factory-program initializer, leaving the generic templates intact.
; A408 originally called A22B (allocate) then jumped to 9BF7 (refresh).
square_test:
    add sp, 4                       ; discard hook return, keep factory caller
    push cs
    push word .second
    push word bridge_return         ; near return to RETF in the pitch bridge
    push word stock_cs
    push word 0a22bh-06be0h
    retf
.second:
    ; Rebuild the same two temporary records before allocating program 2.
    cld
    mov si, 13f9h
    mov di, 88f6h
    mov cx, 150
    rep movsw
    mov si, 88f6h
    mov bx, 88f6h+150
    mov [si+1], bx
%ifdef SQUARE_CH2
    mov word [si+15], 0100h         ; zero-based program 0 and channel 1
%else
    mov byte [si+15], 1
%endif
    push si
    mov si, 15c9h                   ; factory SQUARE name
    mov di, 88f6h+3
    mov cx, 6
    rep movsw
    mov di, 88f6h+3+7
    mov si, 13fch                   ; TEST
    movsw
    movsw
    mov si, 15c9h
    lea di, [bx+34]
    mov cx, 6
    rep movsw
    pop si
    mov byte [bx+7], 0
    mov byte [bx+11], 50
%ifdef SQUARE_SUSTAIN
    ; Packed ADSR pairs, low byte first.
    mov word [bx+12], 10+90*256
    mov word [bx+14], 40+45*256
    mov word [bx+20], 10+63*256
    mov word [bx+22], 40+30*256
%else
    mov word [bx+12], 5+70*256
    mov word [bx+14], 0+45*256
    mov word [bx+20], 5+60*256
    mov word [bx+22], 0+30*256
%endif
%ifdef SQUARE_LEGATO
    ; The first program and its keygroup occupy slots 0 and 1. Seed
    ; slot 2 only during factory creation, never on program selection.
    mov byte cs:[program_glide+2], 80h+default_time
%ifdef FX_SEND
    mov bx, 2
    mov ah, 0c0h
    call save_mode
    mov bx, 88f6h+150
%else
    mov byte cs:[program_auto+2], 0c0h
%endif
%endif
%ifdef OUT8
    push word 3a00h
%ifdef SLICE_EDIT
    push word 18c3h
%else
    push word 18b3h
%endif
    push word bridge_return
%else
    push word 09bf7h-06be0h
%endif
    push word stock_cs
    push word 0a22bh-06be0h
    retf
