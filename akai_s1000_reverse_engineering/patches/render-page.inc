%macro render_page 0
rendpage:
    db 8ah,0,0,'RENDER   Slice '
pick equ 2e8h+($-rendpage)
    db '00/00      '
%%status equ 2e8h+($-rendpage)
    db '        '
    db 8ah,0,11,'Make '
what equ 2e8h+($-rendpage)
    db 'ONE     End '
ending equ 2e8h+($-rendpage)
    db 'CUT    '
    db 8ah,0,21,'RAM '
kib equ 2e8h+($-rendpage)
    db '----- KiB'
    db 8ah,0,32,'PROG = P02 Ch03'
%ifdef JUNGLE
    db 8ah,0,42,'JNGL to TIME'
    db 8ah,3,56,'ONE  ALL  PROG STEP END  JNGL '
%else
    db 8ah,0,42,'STEP returns'
    db 8ah,3,56,'ONE  ALL  PROG STEP CUT  THRU '
%endif
go equ 2e8h+($-rendpage)
    db 'GO   BACK',255
%endmacro
