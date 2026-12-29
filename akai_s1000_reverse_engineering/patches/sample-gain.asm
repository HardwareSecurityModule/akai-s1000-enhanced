bits 16
cpu 186
org 0
    jmp near dispatch
    jmp near wheel
; Page 0A01 shares the SLCE key/action descriptors. Swap just its text.
dispatch:
    cmp word [645ch],0601h
    jne .editor
    cmp dl,7
    je open
    call restore
    cmp dl,6
    jne .equal
    xor dl,dl
.slice:
    jmp 3a00h:1a00h
.equal:
    jmp 3a00h:1a06h
.editor:
%ifdef RENDER_CHOPS
    cmp byte [02ebh],'R'
    je .rend
    cmp byte [02ebh],'S'
    jne .normal
    cmp dl,4
    jne .slice
.rend:
    jmp 3f40h:0
.normal:
%endif
    cmp byte [02ebh],'G'
    jne .slice
    jmp buttons
restore:
%ifdef RENDER_CHOPS
    cmp byte [02ebh],'R'
    jne .gainpage
    call 3f40h:3
    ret
.gainpage:
%endif
    cmp byte [02ebh],'G'
    jne .done
    pusha
%ifdef RENDER_CHOPS
    push es
    push ds
    pop es
    push ds
    push word 3f40h
    pop ds
    mov si,800h
    mov di,2e8h
    mov cx,0d6h
    cld
    rep movsb
    pop ds
    pop es
%else
    mov si,saved
    call draw
%endif
    popa
.done:
    ret
draw:
    push es
    push ds
    pop es
    mov di,02e8h
    mov cx,0d6h
    cld
    cs rep movsb
    pop es
    ret
wheel:
    push bp
    mov bp,sp
    xor dx,dx
    xchg dx,[62c4h]
    mov word [bp+2],7955h-6be0h
%ifdef RENDER_CHOPS
    cmp byte [02ebh],'R'
%ifdef REPEAT_RENDER
    je renderwheel
%else
    je .idle
%endif
%endif
    test dh,dh
    jz .idle
    mov word [bp+2],0f9eh
    pop bp
    mov dl,9
    jmp buttons
.idle:
    pop bp
    retf
open:
%ifdef RENDER_CHOPS
    call restore
%endif
    push es
    pusha
    cmp byte [02ebh],'G'
    je .already
%ifdef RENDER_CHOPS
    push word 3f40h
    pop es
    mov si,02e8h
    mov di,800h
%else
    push cs
    pop es
    mov si,02e8h
    mov di,saved
%endif
    mov cx,0d6h
    cld
    rep movsb
.already:
    mov si,page
    call draw
    mov byte [645dh],10
    mov byte [cs:armed],0
    mov word [cs:gain],0
    call region
    jc invalid
    xor bx,bx
.name:
    mov al,[es:si+bx+3]
    cmp al,40
    jb .valid
    mov al,39
.valid:
    push bx
    mov bx,chars
    cs xlatb
    pop bx
    mov [02ebh+6+bx],al
    inc bx
    cmp bx,12
    jb .name
    mov [cs:slot],si
    mov ax,[646ah]
    mov [cs:index],al
    mov ax,[cs:addr]
    mov [cs:oldaddr],ax
    mov ax,[cs:addr+2]
    mov [cs:oldaddr+2],ax
    mov ax,[cs:frames]
    mov [cs:oldframes],ax
    mov ax,[cs:frames+2]
    mov [cs:oldframes+2],ax
    call scan
    mov [cs:peak],bx
    jmp measure
invalid:
    mov word [cs:peak],0
    mov word [status],'CH'
    mov word [status+2],'EC'
    mov word [status+4],'K '
    mov word [status+6],'! '
    jmp done
buttons:
    push es
    pusha
    xor al,al
    xchg al,[cs:armed]
%ifdef GO_CONFIRM
    mov word [confirm_key],'GO'
    mov word [confirm_key+2],'  '
%else
    mov word [confirm_key],'NO'
    mov word [confirm_key+2],'RM'
%endif
    cmp dl,8
    jne .change
    call restore
    mov byte [645dh],6
    jmp done
.change:
    cmp word [cs:peak],0
    je done
    mov word [status+4],'  '
    mov word [status+6],'  '
    test al,al
    jz .unarmed
    cmp dl,confirm_button
    je commit
    jmp render
.unarmed:
    cmp dl,7
    je apply
    cmp dl,1
    jne .manual
    mov ax,-5
    sub ax,[cs:level]
    jmp .set
.manual:
    cmp dl,9
    jne .keys
    mov al,dh
    cbw
    jmp .add
.keys:
    cmp dl,6
    jne .step
    xor ax,ax
    jmp .set
.step:
    xor bx,bx
    mov bl,dl
    shl bx,1
    mov ax,[cs:steps+bx-4]
.add:
    add ax,[cs:gain]
.set:
    cmp ax,-903
    jl render
    cmp ax,903
    jg render
    mov [cs:gain],ax
    jmp render
apply:
    cmp word [cs:gain],0
    je render
    cmp word [cs:target],0
    je render
    mov byte [cs:armed],1
    mov word [status],'AP'
    mov word [status+2],'PL'
    mov word [status+4],'Y?'
    mov word [confirm_key],'YE'
    mov word [confirm_key+2],'S '
    jmp done
commit:
    call region
    jc changed
    cmp si,[cs:slot]
    jne changed
    mov al,[646ah]
    cmp al,[cs:index]
    jne changed
    mov bx,0
.compare:
    mov ax,[cs:addr+bx]
    cmp ax,[cs:oldaddr+bx]
    jne changed
    add bx,2
    cmp bx,8
    jb .compare
    mov si,6c76h
    mov cx,16
.voices:
    cmp byte [si+184],0
    jne busy
    add si,216
    loop .voices
%ifdef GAIN_WORKING
    ; Paint before the blocking peak recheck and PCM pass. Return via
    ; the existing RETF in the stock pitch bridge, as in square-test.inc.
    mov word [status],'WO'
    mov word [status+2],'RK'
    mov word [status+4],'IN'
    mov word [status+6],'G '
    mov word [confirm_key],'WA'
    mov word [confirm_key+2],'IT'
    push es
    pusha
    push cs
    push word .painted
    push word 08dcfh
    push word 0f69h
    push word 0f9eh
    retf
.painted:
    popa
    pop es
%endif
    call scan
    cmp bx,[cs:peak]
    jne changed
    call scale
%ifdef GAIN_WORKING
    mov word [confirm_key],'GO'
    mov word [confirm_key+2],'  '
%endif
    mov ax,[cs:target]
    mov [cs:peak],ax
    mov word [cs:gain],0
    call refresh
    mov word [status],'DO'
    mov word [status+2],'NE'
    mov word [status+4],'  '
    jmp done
busy:
    mov word [status],'BU'
    mov word [status+2],'SY'
    jmp done
changed:
%ifdef GAIN_WORKING
    mov word [confirm_key],'GO'
    mov word [confirm_key+2],'  '
    mov word [status+6],'  '
%endif
    mov word [cs:peak],0
    mov word [status],'RE'
    mov word [status+2],'OP'
    mov word [status+4],'EN'
    jmp done

; Mono, inclusive trim inside the source allocation. Bound the work
; to the same half-million-frame limit as the transient detector.
region:
    xor bx,bx
    mov bl,[646ah]
    cmp bx,[62f8h]
    jae .bad
    add bx,[62f6h]
    cmp bx,434
    jae .bad
    shl bx,1
    mov si,[0a8f6h+bx]
    mov es,[048eh]
    cmp si,0fe4ch
    jae .bad
    cmp byte [es:si],3
    jne .bad
    cmp word [es:si+136],-1
    jne .bad
    mov ax,[es:si+34]
    mov dx,[es:si+36]
    cmp dx,[es:si+28]
    ja .bad
    jb .valid
    cmp ax,[es:si+26]
    jae .bad
.valid:
    sub ax,[es:si+30]
    sbb dx,[es:si+32]
    jc .bad
    add ax,1
    adc dx,0
    cmp dx,8
    jae .bad
    mov [cs:frames],ax
    mov [cs:frames+2],dx
    mov ax,[es:si+22]
    mov dx,[es:si+24]
    add ax,[es:si+30]
    adc dx,[es:si+32]
    jc .bad
    mov [cs:addr],ax
    mov [cs:addr+2],dx
    add ax,[cs:frames]
    adc dx,[cs:frames+2]
    jc .bad
    cmp dx,[6341h]
    ja .bad
    jb .ok
    cmp ax,[633fh]
    ja .bad
.ok:
    clc
    ret
.bad:
    stc
    ret
begin:
    mov si,[cs:addr]
    mov di,[cs:addr+2]
    mov cx,[cs:frames]
    mov bp,[cs:frames+2]
    ret
seek:
    mov dx,40e0h
    mov ax,si
    out dx,ax
    mov dx,40e8h
    mov ax,di
    out dx,ax
    mov dx,40f0h
    ret
advance:
    add si,1
    adc di,0
    sub cx,1
    sbb bp,0
    mov ax,cx
    or ax,bp
    ret
scan:
    call begin
    xor bx,bx
.next:
    pushf
    cli
    call seek
    in ax,dx
    popf
    test ax,ax
    jns .positive
    neg ax
.positive:
    cmp ax,bx
    jbe .skip
    mov bx,ax
.skip:
    call advance
    jnz .next
    ret
scale:
    call begin
.next:
    pushf
    cli
    call seek
    in ax,dx
    popf
    mov bx,ax
    test ax,ax
    jns .mag
    neg ax
.mag:
    ; abs(-32768) fits unsigned. Round to nearest, then restore sign.
    mul word [cs:target]
    push bx
    mov bx,[cs:peak]
    shr bx,1
    add ax,bx
    adc dx,0
    pop bx
    div word [cs:peak]
    test bx,bx
    jns .write
    neg ax
.write:
    mov bx,ax
    pushf
    cli
    call seek
    mov ax,bx
    out dx,ax
    popf
    call advance
    jnz .next
    ret

; Normalised binary mantissa AX and right shift CL. Multiply by
; 10^(-0.1/20) rounded to Q16. 0 dBFS is 32768.
decrement:
    mov dx,64786
    mul dx
    add ax,8000h
    adc dx,0
    mov ax,dx
    test ax,ax
    js .done
    shl ax,1
    inc cl
.done:
    ret
linear:
    push cx
    shr ax,cl
    adc ax,0
    pop cx
    ret
measure:
    test bx,bx
    jnz .valid
    mov word [status],'SI'
    mov word [status+2],'LE'
    mov word [status+4],'NT'
    jmp done
.valid:
    call refresh
    jmp done
refresh:
    mov ax,32768
    xor cx,cx
    xor bp,bp
    mov bx,[cs:peak]
    ; Compare half-step thresholds with peak at the same binary scale.
    cmp bx,32768
    je .found
    mov di,0
.norm:
    test bx,bx
    js .ready
    shl bx,1
    inc di
    jmp .norm
.ready:
    mov ax,65160
    inc cx
.loop:
    cmp cx,di
    ja .found
    jb .more
    cmp ax,bx
    jbe .found
.more:
    dec bp
    call decrement
    jmp .loop
.found:
    mov [cs:level],bp
    mov ax,bp
    mov di,peakfield
    call decimal
    call update
    ret
render:
    call update
done:
    popa
    pop es
    mov ax,0f9eh
    retf
update:
    mov word [status],'RE'
    mov word [status+2],'AD'
    mov word [status+4],'Y '
    mov word [status+6],'  '
    mov ax,[cs:gain]
    mov di,gainfield
    call decimal
    mov ax,[cs:gain]
    add ax,[cs:level]
    mov di,newfield
    call decimal
    xor ax,ax
    mov [cs:target],ax
    mov bp,[cs:gain]
    add bp,[cs:level]
    jg .clip
    cmp bp,-903
    jl .low
    cmp bp,-5
    jne .normal
    mov ax,30935
    jmp .ok
.normal:
    xor cx,cx
    mov ax,32768
    test bp,bp
    jz .full
.loop:
    call decrement
    inc bp
    jnz .loop
    call linear
    jmp .ok
.full:
    dec ax
.ok:
    mov [cs:target],ax
    ret
.clip:
    mov word [status],'CL'
    mov word [status+2],'IP'
    jmp .block
.low:
    mov word [status],'LO'
    mov word [status+2],'W '
.block:
    mov word [status+4],'  '
    ret
decimal:
    mov byte [di],'+'
    test ax,ax
    jns .pos
    mov byte [di],'-'
    neg ax
.pos:
    mov bx,10
    xor dx,dx
    div bx
    add dl,'0'
    mov [di+4],dl
    cmp ax,99
    jbe .two
    mov word [di+1],'++'
    ret
.two:
    aam
    xchg al,ah
    add ax,3030h
    mov [di+1],ax
    ret
chars db '0123456789 ABCDEFGHIJKLMNOPQRSTUVWXYZ#-.'
steps dw 30,-30,60,-60
armed db 0
index db 0
slot dw 0
peak dw 0
target dw 0
level dw 0
gain dw 0
addr dd 0
frames dd 0
oldaddr dd 0
oldframes dd 0
page:
    db 8ah,0,0,'GAIN                '
status equ 02e8h+($-page)
    db '        '
    db 8ah,0,11,'Peak   '
peakfield equ 02e8h+($-page)
    db '---.- dBFS    Gain '
gainfield equ 02e8h+($-page)
    db '+00.0 dB'
    db 8ah,0,21,'New    '
newfield equ 02e8h+($-page)
    db '---.- dBFS    DATA 0.1 dB'
    db 8ah,0,32,'Mono trim   NORM to -0.5 dBFS'
%ifdef REPEAT_RENDER
    db 8ah,0,42,'Shared RAM! No undo. BACK exit'
%else
    db 8ah,0,42,'Shared RAM! No undo. BACK exits'
%endif
    db 8ah,3,56
%ifdef GO_CONFIRM
confirm_button equ 7
%else
confirm_button equ 1
%endif
confirm_key equ 02e8h+($-page)+5*(confirm_button-1)
    db 'NORM +3dB -3dB +6dB -6dB RSET GO   BACK',255
%ifndef REPEAT_RENDER
    times 0d6h-($-page) db 0
%endif
%ifdef RENDER_CHOPS
    times 6d4h-($-$$) db 0
%include "render-page.inc"
    render_page
%ifdef REPEAT_RENDER
renderwheel:
    test dl,dl
    jz .idle
    mov word [bp+2],0f9eh
    jmp 3f40h:6
.idle:
    pop bp
    retf
%endif
%else
saved times 0d6h db 0
%endif
%ifdef PERSIST
%include "slice-storage.inc"
%endif
%ifdef PAIRED
    times 09b0h-($-$$) db 0
; 2f60:ccdf aliases 3a00:22df. Carry clear selects the wet path.
    cmp byte [cs:0ccdfh],2
    jne .check_pair
    mov ah,17h
    clc
    retf
.check_pair:
    cmp byte [es:si+16h],0ffh
    jne .legacy
    cmp byte [es:si+17h],0
    je .dry
    cmp byte [es:si+38h],0
    je .dry
    cmp byte [67feh],0
    je .dry
    mov byte [cs:0ccdfh],1
.dry:
    stc
    retf
.legacy:
    cmp ah,17h
    jne .dry
    cmp byte [es:si+17h],0
    jne .dry
    clc
    retf
%endif
    times 09feh-($-$$) db 0
    dw 6547h
