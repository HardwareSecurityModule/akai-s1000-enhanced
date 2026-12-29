bits 16
cpu 186
%ifdef AUDITION
; Immediately after the disabled diagnostic entry, before the chop code.
org 1587h
audition:
    pushf
    cmp word [645ch],0a01h
    jne .normal
    cmp word [02ebh],'SL'
    jne .normal
    call panel_voice
    jne .normal
    push bx
    mov bl,[es:si+83]
    add bl,36
    xchg bl,[68bdh]
    push cs
    call prepare
    mov [68bdh],bl
    pop bx
    popf
    retf
.normal:
    popf
    jmp prepare
    times 39h-($-$$) db 0
chop_base:
%else
org 15c0h
chop_base:
%endif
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
%ifdef PERSIST
    jae .done
%else
    jae .off
%endif
    add bx,[62f6h]
    shl bx,1
    mov si,[bx+0a8f6h]
    cmp byte [es:si],3
%ifdef PERSIST
    jne .done
%else
    jne .off
%endif
    cmp word [es:si+88h],-1
    jne .stereo
%ifdef PERSIST
    call map_recall
    jnc .available
    mov word [text+5],'LP'
    jmp .done
.available:
    cmp byte [cs:manual],0
    jne .eight
%else
    call matches
    jne .eight
%endif
    cmp byte [cs:count],8
    je .sixteen
    cmp byte [cs:count],16
    je .four
    cmp byte [cs:count],4
    je .two
    cmp byte [cs:count],2
    je .off
.eight:
%ifndef PERSIST
    xor bx,bx
.copy:
    mov ax,[es:si+bx+3]
    mov [cs:picked+bx],ax
    add bx,2
    cmp bx,12
    jb .copy
%endif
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
%ifdef PERSIST
    mov byte [cs:manual],0
    mov byte [cs:thru],0
    cmp dx,'ST'
    je .label
    cmp dx,'SZ'
    je .label
    call 2f60h:783h
.label:
%endif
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
%ifdef PERSIST
    cmp word [es:si+62],'SC'
    jne .normal
    call saved_voice
    jc .normal
    test byte [es:si+67],1
    jnz .activate
%else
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
%ifdef PERSIST
    mov bl,[es:si+66]
    cmp bl,2
    je .shift
    inc cl
    cmp bl,4
    je .shift
    inc cl
    cmp bl,8
%else
    cmp byte [cs:count],2
    je .shift
    inc cl
    cmp byte [cs:count],4
    je .shift
    inc cl
    cmp byte [cs:count],8
%endif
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
%ifdef SLICE_TRACE
    call trace_voice
%endif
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
%ifdef SLICE_TRACE
    call trace_start
%endif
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
%ifdef AUDITION
panel_voice:
    cmp word [68b2h],0fe4ch
    ret
%endif
    times 300h-($-chop_base) db 0
%else
    times 2f0h-($-$$) db 0
%endif
    jmp near send8
    jmp near sine8
%include "send8.inc"
%ifdef PERSIST
map_recall:
    call extension_ok
    jnc .ready
    mov byte [cs:count],0
    mov byte [cs:manual],0
    ret
.ready:
    call 2f60h:780h
    ret
extension_ok:
    push es
    push word 2f60h
    pop es
    cmp word [es:9feh],6547h
    pop es
    je .ready
    stc
    ret
.ready:
    clc
    ret
; Interior start offsets (three 24-bit frame positions per inactive loop).
locations db 30,74,77,80,86,89,92,98,101,104,110,113,116,122,125,128
point:
    xor bx,bx
    mov bl,cl
    mov bl,[cs:locations+bx]
    mov ax,[es:si+bx]
    mov dl,[es:si+bx+2]
    xor dh,dh
    ret
%endif
%ifdef SLICE_EDIT
%ifdef AUDITION
; An editor preview always ends at the next cut, including THRU maps.
play_thru:
    test byte [es:si+67],2
    jz .done
    call panel_voice
.done:
    ret
%endif
    times (1a00h-15c0h)-($-chop_base) db 0
%include "slice-edit.inc"
%ifdef PAIRED
%include "paired-send.inc"
%endif
%ifdef SEND_TRACE
; Diagnostic only. Replace the eight-character OUT send label with
; channel, CC91 value and whether a held send voice was routed.
trace_send:
    pusha
    inc al
    aam
    xchg al,ah
    add ax,3030h
    mov [35b9h],ax
    mov byte [35bbh],'/'
    mov al,dh
    xor ah,ah
    mov bl,100
    div bl
    add al,'0'
    mov [35bch],al
    mov al,ah
    aam
    xchg al,ah
    add ax,3030h
    mov [35bdh],ax
    mov word [35bfh],' -'
    popa
    ret
%endif
%endif
%endif
