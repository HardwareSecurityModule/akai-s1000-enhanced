; Program tail +144..149: GL, enabled/time, mode, complement of both.
; Stock 150-byte layout retained. Only panel edits write the extension.
read_glide:
    cmp word [es:si+144],'GL'
    jne .bad
    mov ax,[es:si+146]
    mov dx,[es:si+148]
    not dx
    cmp ax,dx
    jne .bad
    test ah,ah
    jz .valid
    test al,80h
    jz .bad
    cmp ah,40h
    je .valid
    cmp ah,0c0h
    jne .bad
.valid:
    clc
    ret
.bad:
    stc
    ret

; ES points to the current program/sample bank at the directory hook.
rebuild_glide:
    pusha
    xor bx,bx
    xor si,si
.slot:
    cmp byte [es:si],1
    jne .default
    call read_glide
    jnc .apply
.default:
    mov ax,default_time
.apply:
    mov cs:[program_glide+bx],al
    call save_mode
    add si,150
    inc bx
    cmp bx,434
    jb .slot
    popa
    ret

persist_glide:
    pusha
    push es
    mov es,[048eh]
    imul si,bx,150
    cmp byte [es:si],1
    jne .out
    call read_glide
    jnc .write
    mov ax,[es:si+144]
    or ax,[es:si+146]
    or ax,[es:si+148]
    jnz .out
.write:
    call load_mode
    mov al,cs:[program_glide+bx]
    mov word [es:si+144],'GL'
    mov [es:si+146],ax
    not ax
    mov [es:si+148],ax
.out:
    pop es
    popa
    ret
