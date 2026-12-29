; DS=0, ES:SI selected header. All positions are 32-bit sample-relative
; frame offsets. cuts[count] is exclusive. No audio or loop writes.
    jmp near buttons
    jmp near wheels
    jmp near equal_action
row0 equ 02ebh
row1 equ row0+38
row2 equ row1+35
status equ row0+31
manual db 0
selected db 1
step dw 1
cuts times 17 dd 0
identity dw 0
size_saved dd 0
floor dd 0
ceiling dd 0
origin dd 0
tail dd 0
avg dw 0
cmd db 0
%ifdef PHRASES
thru db 0
slice_mode:
    mov word [68c4h],3
    cmp byte [es:si+19],2
    jne .done
    dec word [68c4h]
.done:
    ret

; Remove the following start and keep the exclusive end sentinel.
merge_next:
    xor bx,bx
    mov bl,[cs:selected]
    inc bl
    mov cl,[cs:count]
    sub cl,bl
    jbe .last
    xor ch,ch
    shl bx,2
    pushf
    cli
.shift:
    mov ax,[cs:cuts+bx+4]
    mov [cs:cuts+bx],ax
    mov ax,[cs:cuts+bx+6]
    mov [cs:cuts+bx+2],ax
    add bx,4
    loop .shift
    dec byte [cs:count]
    popf
    mov al,[cs:count]
    add al,35
    mov di,text+12
    call pair
    jmp success
.last:
    mov word [status],'LA'
    mov word [status+2],'ST'
    jmp display
%endif

equal_action:
%ifdef PHRASES
    mov byte [cs:thru],0
%endif
    cmp byte [cs:manual],0
    je .equal
    mov byte [cs:count],0
    mov byte [cs:manual],0
.equal:
    jmp action

; If trim, sample slot or allocation length changed, fall back to ordinary playback.
check_map:
    cmp si,[cs:identity]
    jne .bad
    mov ax,[es:si+26]
    mov dx,[es:si+28]
    cmp ax,[cs:size_saved]
    jne .bad
    cmp dx,[cs:size_saved+2]
    jne .bad
    mov ax,[es:si+30]
    mov dx,[es:si+32]
    cmp ax,[cs:cuts]
    jne .bad
    cmp dx,[cs:cuts+2]
    jne .bad
    call end_limit
    xor bx,bx
    mov bl,[cs:count]
    shl bx,2
    cmp ax,[cs:cuts+bx]
    jne .bad
    cmp dx,[cs:cuts+bx+2]
    jne .bad
    clc
    ret
.bad:
    stc
    ret
end_limit:
    mov ax,[es:si+34]
    mov dx,[es:si+36]
    cmp dx,[es:si+28]
    ja .cap
    jb .plus
    cmp ax,[es:si+26]
    jb .plus
.cap:
    mov ax,[es:si+26]
    mov dx,[es:si+28]
    ret
.plus:
    add ax,1
    adc dx,0
    ret

%ifdef PERSIST
; Resolve directly from this voice's header. Never replace a different
; sample's editor state while a MIDI note is being prepared.
saved_voice:
    cmp word [es:si+136],-1
    jne .bad
    mov cl,[68bdh]
    sub cl,36
    cmp cl,[es:si+66]
    jae .bad
    call extension_ok
    jc .bad
    call 2f60h:786h
    jc .bad
    test byte [es:si+67],1
    jz .ok
    call point
    mov [cs:first],ax
    mov [cs:first+2],dx
    sub ax,[es:si+30]
    sbb dx,[es:si+32]
    jc .bad
    inc cl
    call end_limit
    sub ax,1
    sbb dx,0
    jc .bad
    cmp cl,[es:si+66]
    jae .finish
%ifdef AUDITION
    call play_thru
%else
    test byte [es:si+67],2
%endif
    jnz .finish
    call point
    sub ax,1
    sbb dx,0
    jc .bad
.finish:
    mov [cs:last],ax
    mov [cs:last+2],dx
    sub ax,[cs:first]
    sbb dx,[cs:first+2]
    jc .bad
    call end_limit
    sub ax,1
    sbb dx,0
    sub ax,[cs:last]
    sbb dx,[cs:last+2]
    jc .bad
.ok:
    clc
    ret
.bad:
    stc
    ret
%else
marker_voice:
    call check_map
    jc .done
    xor bx,bx
    mov bl,[68bdh]
    sub bl,36
    shl bx,2
    mov ax,[cs:cuts+bx]
    mov dx,[cs:cuts+bx+2]
    mov [cs:first],ax
    mov [cs:first+2],dx
%ifdef PHRASES
    cmp byte [cs:thru],0
    je .cut
    mov bl,[cs:count]
    dec bl
    shl bx,2
.cut:
%endif
    mov ax,[cs:cuts+bx+4]
    mov dx,[cs:cuts+bx+6]
    sub ax,1
    sbb dx,0
    mov [cs:last],ax
    mov [cs:last+2],dx
.done:
    ret

%endif
wheels:
    push bp
    mov bp,sp
    xor dx,dx
    xchg dx,[62c4h]
    mov word [bp+2],7955h-6be0h
    test dx,dx
    jz .idle
    mov word [bp+2],0f9eh
    pop bp
    test dl,dl
    jz .move
%ifdef PHRASES
    js .prev
    mov dl,11
    jmp buttons
.prev:
    mov dl,10
%else
    js .prev
    mov dl,3
    jmp buttons
.prev:
    mov dl,2
%endif
    jmp buttons
.move:
    mov dl,9
    jmp buttons
.idle:
    pop bp
    retf

active_map:
    cmp byte [cs:manual],1
    jne .no
    call matches
    jne .no
    jmp check_map
.no:
    stc
    ret
current_cut:
    xor bx,bx
    mov bl,[cs:selected]
    shl bx,2
    mov ax,[cs:cuts+bx]
    mov dx,[cs:cuts+bx+2]
    ret
pair:
    xor ah,ah
    xor dx,dx
    mov cx,2
    jmp digits
digits8:
    mov cx,8
digits:
    mov bx,10
.loop:
    push ax
    mov ax,dx
    xor dx,dx
    div bx
    mov bp,ax
    pop ax
    div bx
    add dl,'0'
    mov [di],dl
    dec di
    mov dx,bp
    loop .loop
    ret

; AUTO finds rises in 8-frame absolute amplitude over a running
; background. Probe once per 128 frames. Never read beyond the trim.
detect:
    cmp dx,8
    jae too_long
    test dx,dx
    jnz .go
    cmp ax,8192
    jb too_short
.go:
%ifdef PHRASES
    mov byte [cs:thru],0
%endif
    mov byte [cs:count],0
    mov byte [cs:manual],0
    mov [cs:identity],si
    mov ax,[es:si+26]
    mov dx,[es:si+28]
    mov [cs:size_saved],ax
    mov [cs:size_saved+2],dx
    xor bx,bx
.name:
    mov ax,[es:si+bx+3]
    mov [cs:picked+bx],ax
    add bx,2
    cmp bx,12
    jb .name
    xor di,di
    mov [cs:avg],di
    mov ax,[es:si+30]
    mov dx,[es:si+32]
.mark:
    mov [cs:cuts+di],ax
    mov [cs:cuts+di+2],dx
    add di,4
    cmp di,64
    je .finish
.scan:
    mov bx,[cs:tail]
    mov cx,[cs:tail+2]
    sub bx,ax
    sbb cx,dx
    test cx,cx
    jnz .read
    cmp bx,4096
    jb .finish
.read:
    push ax
    push dx
    pushf
    cli
    call address
    xor bx,bx
    mov cx,8
.sum:
    in ax,dx
    mov al,ah
    cbw
    test ax,ax
    jns .pos
    neg ax
.pos:
    add bx,ax
    loop .sum
    popf
    mov cx,[cs:avg]
    mov bp,cx
    shl bp,3
    sub bp,cx
    add bp,bx
    shr bp,3
    mov [cs:avg],bp
    shl cx,1
    add cx,30
    pop dx
    pop ax
    cmp bx,cx
    jbe .advance
    mov bx,ax
    mov cx,dx
    sub bx,[cs:cuts+di-4]
    sbb cx,[cs:cuts+di-2]
    test cx,cx
    jnz .lead
    cmp bx,4096+320
    jb .advance
.lead:
    ; Keep the leading edge before the detector window. Do not shift the
    ; analysis grid when refining a detected boundary.
    push ax
    push dx
    sub ax,320
    sbb dx,0
    mov [cs:cuts+di],ax
    mov [cs:cuts+di+2],dx
    pop dx
    pop ax
    add di,4
    cmp di,64
    je .finish
.advance:
    add ax,128
    adc dx,0
    jmp .scan
.finish:
    mov ax,[cs:tail]
    mov dx,[cs:tail+2]
    mov [cs:cuts+di],ax
    mov [cs:cuts+di+2],dx
    ; Refine each hit near the pre-roll position before publishing.
    push di
    mov bp,di
    mov di,4
.refine:
    cmp di,bp
    jae .refined
    call bounds
    mov ax,[cs:cuts+di]
    mov dx,[cs:cuts+di+2]
    mov cx,97
.seek:
    call crossing
    jc .found
    add ax,1
    adc dx,0
    loop .seek
    jmp .skip
.found:
    mov [cs:cuts+di],ax
    mov [cs:cuts+di+2],dx
.skip:
    add di,4
    jmp .refine
.refined:
    pop di
    shr di,2
    mov ax,di
    pushf
    cli
    mov [cs:count],al
    mov byte [cs:selected],0
    cmp al,1
    je .one
    inc byte [cs:selected]
.one:
    mov byte [cs:manual],1
    popf
    mov word [text+5],'SL'
    add al,35
    mov di,text+12
    call pair
    mov word [text+8],'36'
    mov byte [text+10],'-'
    jmp success
too_long:
    mov word [status],'LO'
    mov word [status+2],'NG'
    jmp display
too_short:
    mov word [status],'SZ'
    jmp display

address:
    add ax,[es:si+22]
    adc dx,[es:si+24]
    push dx
    mov dx,40e0h
    out dx,ax
    pop ax
    mov dx,40e8h
    out dx,ax
    mov dx,40f0h
    ret

bounds:
    mov bx,[cs:cuts+di-4]
    mov cx,[cs:cuts+di-2]
    add bx,4096
    adc cx,0
    mov [cs:floor],bx
    mov [cs:floor+2],cx
    mov bx,[cs:cuts+di+4]
    mov cx,[cs:cuts+di+6]
    sub bx,4096
    sbb cx,0
    mov [cs:ceiling],bx
    mov [cs:ceiling+2],cx
    ret
adjust:
    call current_cut
    test bx,bx
    jz limit
    mov di,bx
    call bounds
    cmp byte [cs:cmd],5
    je search
    push ax
    push dx
    mov ax,bp
    mov al,ah
    cbw
    imul word [cs:step]
    pop cx
    pop bx
    add ax,bx
    adc dx,cx
    call within
    jc limit
    jmp assign
limit:
    mov word [status],'LI'
    mov word [status+2],'MT'
    jmp display

trim:
    mov di,30
    xor bx,bx
    xor cx,cx
    mov ax,[cs:tail]
    mov dx,[cs:tail+2]
    cmp byte [cs:cmd],6
    je .bounds
    mov di,34
    mov bx,[es:si+30]
    mov cx,[es:si+32]
    add bx,1
    adc cx,0
    mov ax,[es:si+26]
    mov dx,[es:si+28]
    add ax,1
    adc dx,0
.bounds:
    mov [cs:floor],bx
    mov [cs:floor+2],cx
    sub ax,2
    sbb dx,0
    mov [cs:ceiling],ax
    mov [cs:ceiling+2],dx
    mov bx,di
    mov ax,[es:si+bx]
    mov dx,[es:si+bx+2]
search:
    mov [cs:origin],ax
    mov [cs:origin+2],dx
    xor bp,bp
.loop:
    mov ax,[cs:origin]
    mov dx,[cs:origin+2]
    sub ax,bp
    sbb dx,0
    call crossing
    jc assign
    mov ax,[cs:origin]
    mov dx,[cs:origin+2]
    add ax,bp
    adc dx,0
    call crossing
    jc assign
    inc bp
    cmp bp,256
    jbe .loop
    mov word [status],'--'
    jmp display
assign:
    cmp byte [cs:cmd],6
    jb .cut
    cmp byte [cs:cmd],7
    ja .cut
    ; Keep the internal cuts when a trim snap still leaves room on
    ; each side. Reject changes that would invalidate the map.
    push ax
    push dx
    call active_map
    pop dx
    pop ax
    jc .header
    cmp di,30
    jne .end
    mov bx,[cs:cuts+4]
    mov cx,[cs:cuts+6]
    sub bx,ax
    sbb cx,dx
    jc .reject
    jnz .start_ok
    cmp bx,4096
    jb .reject
.start_ok:
    mov [cs:cuts],ax
    mov [cs:cuts+2],dx
    jmp .header
.end:
    xor bx,bx
    mov bl,[cs:count]
    shl bx,2
    mov cx,ax
    mov bp,dx
    sub cx,[cs:cuts+bx-4]
    sbb bp,[cs:cuts+bx-2]
    jc .reject
    jnz .end_ok
    cmp cx,4095
    jb .reject
.end_ok:
    mov cx,ax
    mov bp,dx
    add cx,1
    adc bp,0
    mov [cs:cuts+bx],cx
    mov [cs:cuts+bx+2],bp
.header:
    mov bx,di
    pushf
    cli
    mov [es:si+bx],ax
    mov [es:si+bx+2],dx
    popf
    jmp success
.reject:
    jmp limit
.cut:
    pushf
    cli
    mov [cs:cuts+di],ax
    mov [cs:cuts+di+2],dx
    popf
success:
    mov word [status],'OK'
    jmp display
within:
    cmp dx,[cs:floor+2]
    jb .no
    ja .upper
    cmp ax,[cs:floor]
    jb .no
.upper:
    cmp dx,[cs:ceiling+2]
    ja .no
    jb .yes
    cmp ax,[cs:ceiling]
    ja .no
.yes:
    clc
    ret
.no:
    stc
    ret
crossing:
    call within
    jc .no
    pusha
    mov bx,ax
    or bx,dx
    jz .first
    sub ax,1
    sbb dx,0
    pushf
    cli
    call address
    in ax,dx
    mov bx,ax
    in ax,dx
    popf
    test ax,ax
    jz .yes
    test bx,bx
    jz .miss
    xor bx,ax
    js .yes
    jmp .miss
.first:
    pushf
    cli
    call address
    in ax,dx
    popf
    test ax,ax
    jz .yes
.miss:
    popa
.no:
    clc
    ret
.yes:
    popa
    stc
    ret
buttons:
    push es
    pusha
%ifdef SLICE_TRACE
    call trace_show
%endif
    mov [cs:cmd],dl
    mov word [status],'  '
    mov word [status+2],'  '
    cmp dl,8
    jne .open
    mov byte [645dh],6
    jmp redraw
.open:
    mov byte [645dh],10
    mov es,[048eh]
    xor bx,bx
    mov bl,[646ah]
    cmp bx,[62f8h]
    jae invalid
    add bx,[62f6h]
    shl bx,1
    mov si,[0a8f6h+bx]
    cmp byte [es:si],3
    jne invalid
    cmp word [es:si+136],-1
    jne stereo
    mov bp,dx
%ifdef PERSIST
    call map_recall
    jnc .usable
    cmp dl,6
    je .usable
    cmp dl,7
    je .usable
    mov word [status],'LO'
    mov word [status+2],'OP'
    jmp blank
.usable:
%endif
    call end_limit
    mov [cs:tail],ax
    mov [cs:tail+2],dx
    sub ax,[es:si+30]
    sbb dx,[es:si+32]
    jc invalid
    test dx,dx
    jnz .valid
    cmp ax,2
    jb invalid
.valid:
    mov al,[cs:cmd]
    cmp al,1
    je detect
    cmp al,6
    je trim
    cmp al,7
    je trim
    cmp al,4
    jne .map
    shl word [cs:step],3
    cmp word [cs:step],512
    jbe .map
    mov word [cs:step],1
.map:
    call active_map
    jc need_auto
%ifdef PHRASES
    cmp byte [cs:cmd],2
    je merge_next
    cmp byte [cs:cmd],3
    jne .select
    xor byte [cs:thru],1
    jmp display
.select:
    cmp byte [cs:cmd],10
%else
    cmp byte [cs:cmd],2
%endif
    jne .next
    cmp byte [cs:selected],0
    je display
    dec byte [cs:selected]
    jmp display
.next:
%ifdef PHRASES
    cmp byte [cs:cmd],11
%else
    cmp byte [cs:cmd],3
%endif
    jne .adjust
    mov al,[cs:selected]
    inc al
    cmp al,[cs:count]
    jae display
    mov [cs:selected],al
    jmp display
.adjust:
    cmp byte [cs:cmd],5
    je adjust
    cmp byte [cs:cmd],9
    je adjust
    jmp display
invalid:
    mov word [status],'NA'
    jmp blank
stereo:
    mov word [status],'ST'
    jmp blank
need_auto:
    mov word [status],'AU'
    mov word [status+2],'TO'
display:
%ifdef PERSIST
    cmp byte [cs:count],0
    je .nostore
    cmp byte [cs:cmd],0
    je .nostore
    call 2f60h:783h
.nostore:
%endif
    mov ax,[es:si+30]
    mov dx,[es:si+32]
    mov di,row2+13
    call digits8
    mov ax,[es:si+34]
    mov dx,[es:si+36]
    mov di,row2+30
    call digits8
    mov ax,[cs:step]
    xor dx,dx
    mov cx,4
    mov di,row1+31
    call digits
    call active_map
    jc blank
    mov al,[cs:selected]
    inc al
    mov di,row0+9
    call pair
    mov al,[cs:count]
    mov di,row0+12
    call pair
    mov al,[cs:selected]
    add al,36
    mov di,row0+23
    call pair
    call current_cut
    mov di,row1+13
    call digits8
    jmp redraw
blank:
    mov word [row0+8],'--'
    mov word [row0+11],'--'
    mov word [row0+22],'--'
    mov di,row1+6
    mov cx,4
.dash:
    mov word [di],'--'
    add di,2
    loop .dash
redraw:
%ifdef PHRASES
    mov ax,'CU'
    mov dx,'T '
    cmp byte [row0+8],'-'
    je .mode
    cmp byte [cs:thru],0
    je .mode
    mov ax,'TH'
    mov dx,'RU'
.mode:
    mov [row2+34+35+5],ax
    mov [row2+34+35+7],dx
%endif
    popa
    pop es
    mov ax,0f9eh
    retf
%ifdef SLICE_TRACE
%include "slice-trace.inc"
%endif
