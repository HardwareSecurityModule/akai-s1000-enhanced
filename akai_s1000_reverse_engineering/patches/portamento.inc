; S1000 6.20. Per-channel note history and per-voice pitch offsets.
stock_cs equ 0F69h
stock_pitch_write equ 0DFF0h
bridge equ 08DCCh
bridge_return equ bridge+3

%ifdef MONO_101
%ifdef SLICE_EDIT
    %define KEYS cs
%else
    %define KEYS ds
%endif
    key_limit equ 16
    default_time equ 10
%else
    %define KEYS cs
    key_limit equ 32
    default_time equ 16
%endif

%ifdef FX_SEND
%include "fx-send.inc"
%define PANEL_MODE ah
%else
%define PANEL_MODE byte cs:[program_auto+bx]
%endif
glide_cc:
%ifdef FX_SEND
    cmp dl, 91
    je fx_cc
%endif
%ifdef AUTO_GLIDE
%ifndef ENV2_ADSR
    cmp dl, 68
    je .legato
%endif
    cmp dl, 123
    je .clear
    cmp dl, 120
    jne .normal
.clear:
    push bx
    mov bl, al
    xor bh, bh
    mov byte KEYS:[held_count+bx], 0
    pop bx
    jmp receive_cc
%endif
%ifdef ENV2_ADSR
.normal:
    jmp receive_cc
%else
%ifdef AUTO_GLIDE
.legato:
    push bx
    push dx
    mov bl, al
    xor bh, bh
    or dh, 80h
    mov cs:[legato+bx], dh
    pop dx
    pop bx
    retf
.normal:
%endif
    cmp dl, 5
    je .time
    cmp dl, 65
    je .switch
    jmp receive_cc
.time:
    push bx
    push dx
    xor bx, bx
    mov bl, al
    or dh, 80h
    mov cs:[time+bx], dh
    pop dx
    pop bx
    retf
.switch:
    push bx
    push dx
    xor bx, bx
    mov bl, al
    or dh, 80h
    mov cs:[enabled+bx], dh
    pop dx
    pop bx
    retf
%endif

note_on:
    pusha
    mov word cs:[note_offset], 0
%ifdef AUTO_GLIDE
    mov word cs:[overlap_offset], 0
%endif
    test dh, dh
    jz .done
    cmp al, 15
    ja .done
    xor bx, bx
    mov bl, al
%ifdef AUTO_GLIDE
    ; Save the interval to the newest key that is still down. Repeated
    ; note-ons replace one key, matching the stock release-by-key behavior.
    call held_list
    jcxz .append
    mov bp, cx
    mov ah, KEYS:[si+bp-1]
    sub ah, dl
    xor al, al
    mov cs:[overlap_offset], ax
    call remove_key
    call held_list
    cmp cx, key_limit
    jb .append
    call drop_first
    call held_list
.append:
    mov bp, cx
    mov KEYS:[si+bp], dl
    inc byte KEYS:[held_count+bx]
%endif
    mov al, dl
    inc al
    xchg al, cs:[last_note+bx]
    test al, al
    jz .done
    dec al
    sub al, dl
    mov ah, al
    xor al, al
    mov cs:[note_offset], ax
.done:
    popa
    mov byte [6808h], 0
    retf

initialize_voice:
    pusha
    xor bh, bh
%ifdef OUT8
    mov al,cs:[pending_gain]
    mov cs:[wet_gain+bx],al
%endif
    mov word cs:[offset+bx], 0
%ifndef AUTO_GLIDE
    mov ax, cs:[note_offset]
    test ax, ax
    jz .done
%endif
    mov bp, bx
    mov ax, [di-0D8h]
    call program_index
    jc .done
    mov cl, cs:[program_glide+bx]
%ifdef AUTO_GLIDE
%ifdef FX_SEND
    mov ch, ah
%else
    mov ch, cs:[program_auto+bx]
%endif
%ifdef MONO_101
    test ch, ch
    js .done                 ; first note starts at its own pitch
%endif
%endif
    xor bx, bx
    mov bl, [di-0CEh]
    cmp bl, 15
    ja .done
    mov ah, cs:[enabled+bx]
    test ah, ah
    jns .program_switch
    test ah, 40h
    jz .done
    jmp short .time
.program_switch:
    test cl, cl
    jns .done
.time:
%ifdef AUTO_GLIDE
    mov ax, cs:[note_offset]
    mov dl, cs:[legato+bx]
    test dl, dl
    jns .panel_mode
    mov ch, dl
.panel_mode:
    test ch, 40h
    jz .interval
    mov ax, cs:[overlap_offset]
.interval:
    test ax, ax
    jz .done
    mov cs:[start+bp], ax
%endif
    mov al, cs:[time+bx]
    test al, al
    js .midi_time
    mov al, cl
.midi_time:
    and ax, 7Fh
    shl ax, 4
    add ax, 4
    mov bx, bp
    mov cs:[total+bx], ax
    mov cs:[remaining+bx], ax
%ifdef AUTO_GLIDE
    mov ax, cs:[start+bx]
%else
    mov ax, cs:[note_offset]
%endif
    mov cs:[offset+bx], ax
    mov cs:[start+bx], ax
    mov ax, [695Ah]
    call add_offset
    call stock_cs:bridge
    add ax, [si-38h]            ; modulation word in the copied voice template
    mov [6980h], ax
    mov [6812h], cl
.done:
    popa
    inc word [6986h]
    sub ax, ax
    retf

; All stock pitch changes keep the current glide offset applied.
pitch:
    push bx
    xor bh, bh
    call add_offset
    pop bx
    call stock_cs:bridge
    add ax, [si+0A0h]
    retf

add_offset:
    mov dx, cs:[offset+bx]
    test dx, dx
    jz .done
    add ax, dx
    test ax, ax
    jns .done
    test dx, dx
    js .bottom
    mov ax, 7FFFh
    ret
.bottom:
    xor ax, ax
.done:
    ret

advance:
    pusha
    xor bh, bh
    mov ax, cs:[offset+bx]
    test ax, ax
    jz .done
    cmp byte [si+0B8h], 0
    je .clear
    xor ax, ax
    mov al, [6993h]
    sub cs:[remaining+bx], ax
    jbe .clear
    mov ax, cs:[start+bx]
    imul word cs:[remaining+bx]
    idiv word cs:[total+bx]
    jmp short .apply
.clear:
    xor ax, ax
.apply:
    mov cs:[offset+bx], ax
    mov ax, [si+0A8h]
    push cs
    push word .done
    push word bridge_return
    push word stock_cs
    push word stock_pitch_write
    retf
.done:
    popa
    retf

note_offset dw 0
enabled times 16 db 0
time times 16 db 0
last_note times 16 db 0
offset times 16 dw 0
start times 16 dw 0
%ifdef ENV2_ADSR
; advance skips zero offsets. initialize_voice writes both before use.
total equ 5480h
remaining equ 54a0h
env2_bank times 64 db 0
%else
total times 16 dw 0
remaining times 16 dw 0
%endif
program_size dw 150
program_glide times 434 db default_time
%ifdef AUTO_GLIDE
%ifdef FX_SEND
program_auto times 109 db 0
%else
program_auto times 434 db 0
%endif
legato times 16 db 0
overlap_offset dw 0
%ifdef MONO_101
%ifdef SLICE_EDIT
held equ 1ca0h
%else
held equ 02e0h
%endif
held_count equ held+16*key_limit
%include "mono101.inc"
%else
held_count times 16 db 0
held times 16*32 db 0
%endif

; Stock MIDI note-off and note-on with velocity zero converge at 14E38,
; before pedal and release processing. AL=channel, DL=key.
glide_note_off:
    pusha
    cmp al, 15
    ja .done
    xor bx, bx
    mov bl, al
    call held_list
    call remove_key
%ifdef MONO_101
    call mono_return
%endif
.done:
    popa
    mov ah, dl
    mov bp, ax
    mov bh, dh
    retf

held_list:
    imul si, bx, key_limit
    add si, held
    xor cx, cx
    mov cl, KEYS:[held_count+bx]
    ret

remove_key:
    jcxz .done
.scan:
    cmp KEYS:[si], dl
    je drop_first
    inc si
    loop .scan
.done:
    ret
drop_first:
    dec byte KEYS:[held_count+bx]
    dec cx
    jz .done
.shift:
    mov al, KEYS:[si+1]
    mov KEYS:[si], al
    inc si
    loop .shift
.done:
    ret
%endif

; The stock directory rebuild runs with ES pointing at the header bank.
; Discard settings for deleted program slots before they can be reused.
purge_glide:
%ifdef SAVE_GLIDE
    call rebuild_glide
%else
    pusha
    xor si, si
    mov di, program_glide
    mov cx, 434
.slot:
    cmp byte es:[si], 1
    je .next
    mov byte cs:[di], default_time
%ifdef AUTO_GLIDE
%ifdef FX_SEND
    mov bx, di
    sub bx, program_glide
    xor ah, ah
    call save_mode
%else
    mov byte cs:[di+program_auto-program_glide], 0
%endif
%endif
.next:
    add si, 150
    inc di
    loop .slot
    popa
%endif
    mov di, 0A8F6h
    mov si, 0
    retf

; Page pointers and title live in the vacant 0200h area, outside the MIDI ring.
glide_page equ 0200h
glide_screen equ 0C02h
glide_text equ 0208h

resolve_glide:
%ifdef SLICE_EDIT
    cmp word [645ch],0a01h
    jne .checkglide
    mov bx,2e0h
    jmp .lookup
.checkglide:
%endif
    cmp word [645Ch], glide_screen
    jne .stock
.custom:
    mov bx, glide_page
.lookup:
    cmp ax, 1FBAh
    je .resolved
    add bx, 2
    cmp ax, 1FC8h
    je .resolved
    add bx, 2
    cmp ax, 1FD6h
    je .resolved
    add bx, 2
.resolved:
    mov bx, [bx]
    mov ax, 24
    retf
.stock:
    mov bl, [645Ch]
    xor bh, bh
    shl bx, 1
    add bx, ax
    mov bx, [bx]
    xor ax, ax
    mov al, [645Dh]
    shl ax, 1
    add bx, ax
    mov bx, [bx]
    retf

glide_action:
%ifdef GAIN
    cmp word [645ch],0a01h
    je .dispatch
    cmp word [645ch],0601h
    jne .glide
.dispatch:
    push es
    push word 2f60h
    pop es
    cmp word [es:9feh],6547h
    pop es
    jne .fallback
    jmp 2f60h:0
.fallback:
    cmp word [645ch],0601h
    jne .slice
    cmp dl,7
    jne .fallback2
    mov ax,0f9eh
    retf
.fallback2:
%endif
%ifdef SLICE_EDIT
    cmp word [645ch],0a01h
    je .slice
    cmp word [645ch],0601h
    jne .glide
    cmp dl,6
    jne .equal
    xor dl,dl
.slice:
    jmp 3a00h:1a00h
.equal:
    jmp 3a00h:1a06h
%else
%ifdef PING_ACTION
    cmp word [645ch], 0601h
    jne .glide
    jmp 03a00h:015c0h
%endif
%endif
.glide:
    cmp word [645Ch], glide_screen
    je glide_edit
    jmp glide_open

current_program:
    xor bx, bx
    mov bl, [6466h]
    cmp bx, [62F6h]
    jae program_index.invalid
    shl bx, 1
    mov ax, [0A8F6h+bx]
program_index:
    xor dx, dx
    div word cs:[program_size]
    cmp ax, 434
    jae .invalid
    mov bx, ax
%ifdef FX_SEND
    call load_mode
%endif
    clc
    ret
.invalid:
    stc
    ret

%ifdef GLIDE_WHEELS
%ifdef SH101_LABEL
glide_width equ 5
%else
glide_width equ 4
%endif
glide_mode equ glide_text+38-glide_width
glide_digits equ glide_text+56-glide_width
selected_time db 1
glide_help db 'No glide        ','Every note      ','Overlapping keys'
%ifdef MONO_101
    db 'Mono legato     '
%endif

; The stock wheel IRQs accumulate signed deltas in consecutive bytes.
; Only intercept the GLID page. Return to the normal screen redraw path.
glide_wheels:
%ifdef SLICE_EDIT
    cmp word [645ch],0a01h
    jne .glide
%ifdef GAIN
%ifdef RENDER_CHOPS
    cmp byte [02ebh],'S'
    je .slicewheel
%else
    cmp byte [02ebh],'G'
    jne .slicewheel
%endif
    jmp 2f60h:3
.slicewheel:
%endif
    jmp 3a00h:1a03h
.glide:
%endif
    cmp word [645Ch], glide_screen
    je .edit
    mov dl, [62C4h]
    or dl, dl
    retf
.edit:
    push bp
    mov bp, sp
    xor dx, dx
    xchg dx, [62C4h]
    mov word [bp+2], 7955h-6BE0h
    test dx, dx
    jz .idle
    mov word [bp+2], 0F9Eh
    pop bp
    test dl, dl
    jz .data
    mov byte cs:[selected_time], 0
    js .data
    inc byte cs:[selected_time]
.data:
    push dx
    call current_program
    pop dx
    jc glide_show
    test dh, dh
    jz glide_show
    mov al, cs:[program_glide+bx]
    cmp byte cs:[selected_time], 0
    jne adjust_time
    ; MODE moves in either direction and stops at the endpoints.
    test dh, dh
    js .back
%ifdef MONO_101
    test PANEL_MODE, 80h
%else
    test PANEL_MODE, 40h
%endif
    jnz glide_show
    jmp glide_edit.toggle
.back:
    test al, 80h
    jz glide_show
    cmp PANEL_MODE, 0
    je glide_edit.switch
%ifdef MONO_101
    jns .manual
    mov PANEL_MODE, 40h
%ifdef FX_SEND
    call save_mode
%ifdef SAVE_GLIDE
    call persist_glide
%endif
%endif
    jmp glide_show
.manual:
%endif
    mov PANEL_MODE, 0
%ifdef FX_SEND
    call save_mode
%ifdef SAVE_GLIDE
    call persist_glide
%endif
%endif
    jmp glide_show
.idle:
    pop bp
    retf

adjust_time:
    mov ah, al
    and ax, 807Fh
    add al, dh
    test al, 80h
    jz glide_edit.combine
    mov al, 0
    test dh, dh
    js glide_edit.combine
    mov al, 127
    jmp glide_edit.combine
%else
glide_mode equ glide_text+14
%endif

glide_open:
%ifdef GLIDE_WHEELS
    mov byte cs:[selected_time], 1
%endif
    mov byte [645Dh], 12
    jmp short glide_show
glide_edit:
    cmp dl, 6
    jne .setting
    mov byte [645Dh], 3
    jmp short glide_show
.setting:
    push dx
    call current_program
    pop dx
    jc glide_show
    mov al, cs:[program_glide+bx]
%ifdef GLIDE_WHEELS
    mov byte cs:[selected_time], 0
    cmp dl, 4
    je .toggle
    mov byte cs:[selected_time], 1
    cmp dl, 5
    jne .single
    mov dh, -10
    jmp adjust_time
.single:
%else
    cmp dl, 4
    je .toggle
%endif
    mov ah, al
    and ax, 807Fh
    cmp dl, 1
    jne .increase
    test al, al
    jz glide_show
    dec al
    jmp short .combine
.increase:
    inc al
    cmp dl, 3
    jne .clamp
    add al, 9
.clamp:
    cmp al, 127
    jbe .combine
    mov al, 127
.combine:
    or al, ah
    jmp short .store
.toggle:
%ifdef AUTO_GLIDE
    test al, 80h
    jz .switch
%ifdef MONO_101
%ifdef FX_SEND
    add ah, 40h
    cmp ah, 80h
    jne .write
    mov ah, 0c0h
.write:
    call save_mode
%else
    mov ah, cs:[program_auto+bx]
    shl ah, 1
    or ah, 40h
    cmp PANEL_MODE, 0
    jns .save_mode
    xor ah, ah
.save_mode:
    mov cs:[program_auto+bx], ah
%endif
    test ah, ah
%else
    xor byte cs:[program_auto+bx], 40h
%endif
%ifdef SAVE_GLIDE
    jnz .persist
%else
    jnz glide_show
%endif
.switch:
%endif
    xor al, 80h
.store:
    mov cs:[program_glide+bx], al
%ifdef SAVE_GLIDE
.persist:
    call persist_glide
%endif
glide_show:
%ifdef GLIDE_WHEELS
    mov di, glide_mode
    mov si, glide_digits
    cmp byte cs:[selected_time], 0
    je .highlight
    xchg di, si
.highlight:
    mov byte [di-1], '['
    mov byte [di+glide_width], ']'
    mov byte [si-1], ' '
    mov byte [si+glide_width], ' '
%endif
    call current_program
    jc .redraw
    mov al, cs:[program_glide+bx]
%ifdef GLIDE_WHEELS
    push ax
    mov si, glide_help
    test al, 80h
    jz .hint
    add si, 16
    test PANEL_MODE, 40h
    jz .hint
    add si, 16
%ifdef MONO_101
    cmp PANEL_MODE, 0
    jns .hint
    add si, 16
%endif
.hint:
    and ax, 7fh
    add ax, 4
    shr ax, 3
    mov di, glide_text+60
    mov cx, 16
.bar:
    mov dl, cs:[si]
    mov [di], dl
    mov byte [di+20], '-'
    test ax, ax
    jz .skip
    mov byte [di+20], '='
    dec ax
.skip:
    inc si
    inc di
    loop .bar
    pop ax
%endif
%ifdef AUTO_GLIDE
%ifdef SH101_LABEL
    mov word [glide_mode+3], '  '
%else
    mov byte [glide_mode+3], ' '
%endif
    test PANEL_MODE, 40h
    jz .manual
%ifdef MONO_101
    cmp PANEL_MODE, 0
    jns .auto
%ifdef SH101_LABEL
    mov word [glide_mode], 'SH'
    mov word [glide_mode+2], '10'
    mov byte [glide_mode+4], '1'
%else
    mov word [glide_mode], '10'
    mov byte [glide_mode+2], '1'
%endif
    jmp short .number
.auto:
%endif
    mov word [glide_mode+0], 'AU'
    mov word [glide_mode+2], 'TO'
    jmp short .number
.manual:
%endif
    mov word [glide_mode+0], 'OF'
    mov byte [glide_mode+2], 'F'
    test al, al
    jns .number
    mov word [glide_mode+0], 'ON'
    mov byte [glide_mode+2], ' '
.number:
    and ax, 7Fh
    mov cl, 100
    div cl
    add al, '0'
%ifndef GLIDE_WHEELS
%ifdef AUTO_GLIDE
    glide_digits equ glide_text+19
%else
    glide_digits equ glide_text+18
%endif
%endif
    mov [glide_digits], al
    mov al, ah
    aam
    xchg al, ah
    add ax, 3030h
    mov [glide_digits+1], ax
.redraw:
    mov ax, 0F9Eh
    retf
