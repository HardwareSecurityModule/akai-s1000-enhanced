bits 16
cpu 186
org 0
    jmp near buttons
    jmp near restore
%ifdef REPEAT_RENDER
    ; The cursor uses the SLCE handler so its selection and map stay in sync.
    pop bp
    push cs
    call restore
    sar dl,7
    add dl,11
    call 3a00h:1a00h
    jmp buttons
%endif

%ifdef REPEAT_RENDER
; BP is scratch on entry to these stock calls. Preserve return flags.
%macro stock 1
    mov bp,%1-6be0h
    call invoke
%endmacro
invoke:
    push cs
    push word .back
    push word 8dcfh
    push word 0f69h
    push bp
    retf
.back:
    ret
%else
%macro stock 1
    push cs
    push word %%resume
    push word 8dcfh
    push word 0f69h
    push word %1-6be0h
    retf
%%resume:
%endmacro
%endif
; scratch after the loaded code, separate from GAIN/SLCE backup at 800h
saved equ 800h
src equ 700h
mode equ 702h
thru equ 703h
index equ 704h
limit equ 705h
armed equ 706h
phase equ 707h
need equ 708h
length32 equ 70ch
from equ 710h
dest equ 714h
pad equ 718h
header equ 71ah
label12 equ 71ch
suffix equ label12+10
mapid equ 728h
%include "render-page.inc"
; offsets of fields in the shared LCD page are fixed by render-page.inc
pick equ 762
status equ 773
what equ 789
ending equ 801
kib equ 815
go equ 890
choices db 'ONE ALL PROG'
%ifdef JUNGLE
    db 'JNGL'
%endif
restore:
    pusha
    mov si,saved
    call draw
    popa
    retf
draw:
    push es
    push ds
    pop es
    mov di,2e8h
    mov cx,0d6h
    cld
    cs rep movsb
    pop es
    ret
buttons:
    push es
    pusha
    cld
    cmp byte [2ebh],'R'
    je .key
    push cs
    pop es
    mov si,2e8h
    mov di,saved
    mov cx,0d6h
    rep movsb
    push ds
    push ds
    pop es
    push word 2f60h
    pop ds
    mov si,6d4h
    mov di,2e8h
    mov cx,0d6h
    rep movsb
    pop ds
%ifdef REPEAT_RENDER
    cmp dl,10
    jae .refresh
%endif
    mov word [cs:mode],1
    mov byte [cs:armed],0
    call source
    jc invalid
    mov al,[es:si+67]
    shr al,1
    mov [cs:thru],al
    jmp .refresh
.key:
    cmp dl,8
    je .exit
    cmp dl,4
    jne .action
.exit:
    mov si,saved
    call draw
    popa
    pop es
    cmp dl,4
    je .step
    xor dl,dl
.step:
    jmp 3a00h:1a00h
.action:
    cmp dl,7
    je .refresh
    cmp dl,3
    ja .endmode
    mov [cs:mode],dl
    jmp .refresh
.endmode:
%ifdef JUNGLE
    cmp dl,6
    jne .toggle
%ifdef JUNGLE_END
    ; Only change the mode. The adjacent byte holds the user's CUT/THRU choice.
    mov byte [cs:mode],4
%else
    mov word [cs:mode],4
%endif
    jmp .refresh
.toggle:
%ifndef JUNGLE_END
    cmp byte [cs:mode],4
    je .refresh
%endif
    xor byte [cs:thru],1
%else
    sub dl,5
    mov [cs:thru],dl
%endif
.refresh:
    xor ax,ax
    xchg al,[cs:armed]
    mov word [go],'GO'
    mov word [go+2],'  '
%ifdef REPEAT_RENDER
    push ax
    push ds
    pop es
    mov di,status
    mov ax,'  '
    mov cx,4
    rep stosw
    pop ax
%else
    mov word [status],'  '
    mov word [status+2],'  '
    mov word [status+4],'  '
    mov word [status+6],'  '
%endif
    cmp dl,7
    je .go
    xor al,al
.go:
    mov [cs:phase],al
    call source
    jc invalid
    mov [cs:src],si
    mov al,[es:si+83]
    inc al
    call digits
    mov [pick],ax
    mov al,[es:si+66]
    call digits
    mov [pick+3],ax
    mov word [ending],'CU'
    mov word [ending+2],'T '
    cmp byte [cs:thru],0
    je .label
    mov word [ending],'TH'
    mov word [ending+2],'RU'
.label:
    xor bx,bx
    mov bl,[cs:mode]
    shl bx,2
    mov ax,[cs:choices+bx-4]
    mov [what],ax
    mov ax,[cs:choices+bx-2]
    mov [what+2],ax
    mov ax,[es:si+70]
    cmp byte [cs:phase],0
    je .check
    cmp ax,[cs:mapid]
    jne invalid
.check:
    mov [cs:mapid],ax
    push es
    push cs
    pop es
    pop ds
%ifndef REPEAT_RENDER
    push si
%endif
    add si,3
    mov di,label12
    mov cx,9
    rep movsb
    mov byte [es:di],10
%ifndef REPEAT_RENDER
    pop si
%endif
    push ds
    pop es
    push word 0
    pop ds
%ifdef REPEAT_RENDER
.retry:
%ifdef PROGRAM_ONE
    mov word [kib+20],'01'
%else
    mov al,[cs:label12+9]
    sub al,8
    call digits
    mov [kib+20],ax
%endif
%endif
    xor ax,ax
    mov [cs:need],ax
    mov [cs:need+2],ax
    mov ax,[633fh]
    mov [cs:dest],ax
    mov ax,[6341h]
    mov [cs:dest+2],ax
    call range
    mov al,[cs:limit]
    sub al,[cs:index]
    xor ah,ah
    mov bx,ax
    add ax,[62f8h]
    cmp ax,250
    ja full
    cmp byte [cs:mode],3
    jne .capacity
    cmp word [62f6h],128
    jae full
    shl bx,1
    inc bx
    mov word [cs:suffix],111ah
.capacity:
    stock 0a14bh
    cmp bp,bx
    jb full
    cmp byte [cs:mode],3
    jne .pre
    call collision
%ifdef REPEAT_RENDER
    jne .pre
.bump:
    inc byte [cs:label12+9]
    cmp byte [cs:label12+9],36
    jbe .retry
    jmp exists
%else
    je exists
%endif
.pre:
    call name_cut
%ifdef JUNGLE
    call check_names
%else
    call collision
%endif
%ifdef REPEAT_RENDER
    je .bump
%else
    je exists
%endif
    call bounds
    jc invalid
    add [cs:need],ax
    adc [cs:need+2],dx
    add [cs:dest],ax
    adc [cs:dest+2],dx
    call more
    jb .pre
    mov ax,[cs:need]
    mov dx,[cs:need+2]
    mov bx,ax
    mov cx,dx
    add ax,511
    adc dx,0
    shr ax,9
    shl dx,7
    or ax,dx
    mov di,kib+4
    mov bp,10
.show:
    xor dx,dx
    div bp
    add dl,'0'
    mov [di],dl
    dec di
    cmp di,kib
    jae .show
    mov ax,[6343h]
    mov dx,[6345h]
    sub ax,bx
    sbb dx,cx
    jc full
    cmp byte [cs:phase],0
    jne commit
    mov byte [cs:armed],1
    mov word [go],'YE'
    mov byte [go+2],'S'
    mov word [status],'MA'
    mov word [status+2],'KE'
    mov byte [status+4],'?'
    jmp done
full:
    mov ax,'FU'
    mov bx,'LL'
    jmp error
invalid:
    mov ax,'MA'
    mov bx,'P?'
    jmp error
exists:
    mov ax,'NA'
    mov bx,'ME'
error:
    mov [status],ax
    mov [status+2],bx
    mov byte [cs:armed],0
done:
    popa
    pop es
    mov ax,0f9eh
    retf
source:
    mov es,[048eh]
    xor bx,bx
    mov bl,[646ah]
    cmp bx,[62f8h]
    jae .bad
    add bx,[62f6h]
    shl bx,1
    mov si,[bx+0a8f6h]
    cmp byte [es:si],3
    jne .bad
    cmp word [es:si+136],-1
    jne .bad
    call 2f60h:786h
    ret
.bad:
    stc
    ret
digits:
    aam
    xchg al,ah
    add ax,3030h
    ret
range:
    mov si,[cs:src]
    mov al,[es:si+66]
    xor ah,ah
%ifdef JUNGLE
    mov bl,[cs:mode]
    dec bl
    dec bl
    cmp bl,1
    jbe .all
%else
    cmp byte [cs:mode],1
    jne .all
%endif
    mov ah,[es:si+83]
    mov al,ah
    inc al
.all:
    xchg al,ah
    mov [cs:index],ax
    ret
more:
    inc byte [cs:index]
    mov al,[cs:index]
    cmp al,[cs:limit]
    ret
name_cut:
    mov al,[cs:index]
    inc al
    aam
    xchg al,ah
    mov [cs:suffix],ax
    ret
collision:
    mov bx,0a8f6h
    mov cx,[62f6h]
    add cx,[62f8h]
.scan:
    mov di,[bx]
%ifndef PROGRAM_ONE
    cmp word [cs:suffix],111ah
    jne .byname
    cmp byte [es:di],1
    jne .byname
%ifdef REPEAT_RENDER
    mov al,[cs:label12+9]
    sub al,9
    cmp [es:di+15],al
%else
    cmp byte [es:di+15],1
%endif
    je .out
.byname:
%endif
    add di,3
    mov si,label12
    push cx
    mov cx,6
    cs repe cmpsw
    pop cx
    je .out
    add bx,2
    loop .scan
    or bx,bx
.out:
    ret
locations db 30,74,77,80,86,89,92,98,101,104,110,113,116,122,125,128
point:
    cmp cl,[es:si+66]
    jae .tail
    test byte [es:si+67],1
    jz .equal
    mov bx,locations
    mov al,cl
    cs xlatb
    xor ah,ah
    mov bx,ax
    mov ax,[es:si+bx]
    mov dl,[es:si+bx+2]
    xor dh,dh
    ret
.equal:
    call .tail
    sub ax,[es:si+30]
    sbb dx,[es:si+32]
    mov bx,ax
    mov bp,dx
    xor ax,ax
    xor dx,dx
    jcxz .add
.mul:
    add ax,bx
    adc dx,bp
    loop .mul
    mov bl,[es:si+66]
.div:
    shr dx,1
    rcr ax,1
    shr bl,1
    cmp bl,1
    ja .div
.add:
    add ax,[es:si+30]
    adc dx,[es:si+32]
    ret
.tail:
    mov ax,[es:si+34]
    mov dx,[es:si+36]
    add ax,1
    adc dx,0
    cmp dx,[es:si+28]
    jb .ok
    ja .cap
    cmp ax,[es:si+26]
    jbe .ok
.cap:
    mov ax,[es:si+26]
    mov dx,[es:si+28]
.ok:
    ret
bounds:
    mov si,[cs:src]
    xor cx,cx
    mov cl,[cs:index]
    call point
    push ax
    push dx
    add ax,[es:si+22]
    adc dx,[es:si+24]
    mov [cs:from],ax
    mov [cs:from+2],dx
    mov cl,[cs:index]
    inc cl
    cmp byte [cs:thru],0
    je .next
    mov cl,16
.next:
    call point
    pop cx
    pop bx
    sub ax,bx
    sbb dx,cx
    jc .bad
    mov [cs:length32],ax
    mov [cs:length32+2],dx
    test dx,dx
    jnz .align
    cmp ax,64
    jb .bad
.align:
    mov bx,[cs:dest]
    add bx,ax
    neg bx
    and bx,63
    mov [cs:pad],bx
    add ax,bx
    adc dx,0
    ret
.bad:
    stc
    ret
commit:
    mov cx,16
    mov si,6c76h
.voices:
    cmp byte [si+184],0
    jne .busy
    add si,216
    loop .voices
    mov word [status],'WO'
    mov word [status+2],'RK'
    mov word [status+4],'IN'
    mov word [status+6],'G '
    push es
    stock 7b7eh
    pop es
    mov ax,[633fh]
    mov [cs:dest],ax
    mov ax,[6341h]
    mov [cs:dest+2],ax
    call range
.copy:
    stock 0a162h
    jc full
    mov [cs:header],di
    call name_cut
    call bounds
    push ax
    push dx
    push ds
    push es
    pop ds
    mov cx,75
    rep movsw
    pop ds
    mov di,[cs:header]
%ifdef REPEAT_RENDER
    ; Keep the original pitch byte and fine tune on every standalone copy.
    mov al,[es:di+2]
    mov [cs:mapid],al  ; preflight is complete, reuse until the next refresh
%else
    mov al,[cs:index]
    add al,36
    mov [es:di+2],al
%endif
    mov word [es:di+16],1
    cmp byte [es:di+19],2
    je .gate
    mov byte [es:di+19],3
.gate:
    add di,3
    call name
    add di,7
    mov ax,[cs:dest]
    stosw
    mov ax,[cs:dest+2]
    stosw
    pop dx
    pop ax
    stosw
    xchg ax,dx
    stosw
    mov ax,[cs:pad]
    stosw
    xor ax,ax
    stosw
    xchg ax,dx
    stosw
    mov ax,[es:di-8]
    stosw
    xor ax,ax
    mov cx,48
    rep stosw
    call transfer
    call more
    jb .copy
    stock 0984dh
    cmp byte [cs:mode],3
    jne .finish
    call program
.finish:
%ifdef JUNGLE
    jmp completed
%else
    mov ax,[cs:src]
    stock 0a185h
    stock 09c0dh
    mov ax,'DO'
    mov bx,'NE'
    mov word [status+4],'  '
    mov word [status+6],'  '
    jmp error
%endif
.busy:
    mov ax,'BU'
    mov bx,'SY'
    jmp error
name:
    mov si,label12
    mov cx,6
    cs rep movsw
    ret
address:
    mov dx,40e0h
    mov ax,[cs:bx]
    out dx,ax
    mov dx,40e8h
    mov ax,[cs:bx+2]
    out dx,ax
    mov dx,40f0h
    ret
advance:
    add [cs:bx],cx
    adc word [cs:bx+2],0
    ret
transfer:
    push es
    push ds
    pop es
    mov bx,dest
    mov cx,[cs:pad]
    jcxz .chunk
    mov di,88f6h
    mov bx,from
    call address
    in ax,dx
    push cx
    rep stosw
    pop cx
    mov bx,dest
    call address
    call advance
    mov si,88f6h
    rep outsw
.chunk:
    mov cx,256
    cmp word [cs:length32+2],0
    jne .read
    cmp cx,[cs:length32]
    jb .read
    mov cx,[cs:length32]
.read:
    jcxz .end
    mov bx,from
    call address
    call advance
    mov di,88f6h
    push cx
    rep insw
    pop cx
    mov bx,dest
    call address
    call advance
    sub [cs:length32],cx
    sbb word [cs:length32+2],0
    mov si,88f6h
    rep outsw
    jmp .chunk
.end:
    pop es
    ret
program:
    mov es,[048eh]
    mov cx,[62f6h]
    mov bx,0a8f6h
    xor ax,ax
    jcxz .template
.find:
    mov si,[bx]
    mov di,[es:si+1]
    mov dx,[es:di+56]
    cmp dx,[cs:src]
    je .tune
    add bx,2
    loop .find
    jmp .template
.tune:
    mov ax,[es:si+65]
.template:
    push ax
    push ds
    pop es
    mov di,88f6h
    mov si,13f9h
    mov cx,75
    rep movsw
    pop word [88f6h+65]
    mov word [88f7h],88f6h+150
%ifdef PROGRAM_ONE
    mov word [88f6h+15],0200h ; zero-based P01, channel 3
%elifdef REPEAT_RENDER
    mov al,[cs:label12+9]
    sub al,9
    mov ah,2
    mov [88f6h+15],ax
%else
    mov word [88f6h+15],0201h
%endif
    mov al,[cs:limit]
    mov [88f6h+42],al
    mov word [cs:suffix],111ah
    mov di,88f6h+3
    call name
    mov byte [cs:index],0
    mov bx,88f6h+150
.kg:
    mov di,bx
    mov si,13f9h+150
    mov cx,75
    rep movsw
    mov [bx+1],di
    mov al,[cs:index]
    add al,36
    mov ah,al
    mov [bx+3],ax
%ifdef REPEAT_RENDER
    ; KG +5 is signed 8.8 tuning. Cancel key minus original pitch.
    mov ah,[cs:mapid]
    sub ah,al
    mov [bx+6],ah
%endif
    call name_cut
    lea di,[bx+34]
    call name
    add bx,150
    call more
    jb .kg
    mov word [bx-149],0
    mov si,88f6h
    stock 0a22bh
    ret
    times 6c0h-($-$$) db 0
%ifdef JUNGLE
    ; The boot loader relocates this part from the initial MIDI ring.
    times 900h-($-$$) db 0
check_names:
    call collision
    je .return
    cmp byte [cs:mode],4
    jne .return
    push word [cs:label12]
    push word [cs:label12+2]
    call target
    call collision
    pop word [cs:label12+2]
    pop word [cs:label12]
.return:
    ret
target:
    mov ax,1814h ; JN
    cmp ax,[cs:label12]
    jne .ok
    mov ah,11h ; JG
.ok:
    mov [cs:label12],ax
    mov word [cs:label12+2],1611h ; GL
    ret
completed:
    mov ax,[cs:src]
    cmp byte [cs:mode],4
    jne .select
    mov ax,[cs:header]
.select:
    stock 0a185h
    stock 09c0dh
    cmp byte [cs:mode],4
    je .time
    mov ax,'DO'
    mov bx,'NE'
    mov word [status+4],'  '
    mov word [status+6],'  '
    jmp error
.time:
    mov si,saved
    call draw
    mov dl,7
    stock 07abbh
    stock 0c686h
    mov word [6361h],320
    mov word [6363h],200
    mov byte [6365h],0
    mov word [636bh],0909h
    call target
    push ds
    pop es
    mov di,6be3h
    cld
    call name
    stock 07b9fh
    jmp done
    times 9d0h-($-$$) db 0
%endif
