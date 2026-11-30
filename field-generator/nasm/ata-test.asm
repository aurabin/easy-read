; Multiboot-1-Boottest fuer den schreibgeschuetzten ATA-PIO-Treiber.
; Laeuft unter QEMU mit einer IDE-Festplatte. Ausgabe nur ueber COM1.
BITS 32

MULTIBOOT_MAGIC       equ 0x1BADB002
MULTIBOOT_FLAGS       equ 0x00000003
MULTIBOOT_CHECKSUM    equ -(MULTIBOOT_MAGIC + MULTIBOOT_FLAGS)

COM1                 equ 0x3F8
DEBUG_EXIT           equ 0xF4
CODE_SEL             equ 0x08
DATA_SEL             equ 0x10

ATA_ERR_INVALID      equ -2
ATA_ERR_RANGE        equ -3

extern ata_init
extern ata_device_count
extern ata_read

section .multiboot
align 4
mb_header:
    dd MULTIBOOT_MAGIC
    dd MULTIBOOT_FLAGS
    dd MULTIBOOT_CHECKSUM

section .text
global _start

_start:
    cli
    cld
    lgdt [gdt_descriptor]
    jmp CODE_SEL:protected_entry

protected_entry:
    mov ax, DATA_SEL
    mov ds, ax
    mov es, ax
    mov ss, ax
    mov esp, stack_top

    mov edi, bss_start
    mov ecx, bss_end - bss_start
    xor eax, eax
    rep stosb

    call serial_init
    mov byte [stage], '1'
    call ata_init
    mov [last_result], eax
    cmp eax, 1
    jne .fail

    mov byte [stage], '2'
    call ata_device_count
    mov [last_result], eax
    cmp eax, 1
    jne .fail

    mov byte [stage], '3'
    push dword read_buffer
    push dword 1
    push dword 0
    call ata_read
    add esp, 12
    mov [last_result], eax
    test eax, eax
    jnz .fail
    call check_pattern_0

    push dword read_buffer
    push dword 1
    push dword 1
    call ata_read
    add esp, 12
    mov [last_result], eax
    test eax, eax
    jnz .fail
    call check_pattern_1

    push dword read_buffer
    push dword 1
    push dword 256
    call ata_read
    add esp, 12
    mov [last_result], eax
    test eax, eax
    jnz .fail
    call check_pattern_256

    mov byte [stage], '4'
    push dword read_buffer
    push dword 2
    push dword 0
    call ata_read
    add esp, 12
    mov [last_result], eax
    test eax, eax
    jnz .fail
    call check_pattern_0
    call check_pattern_1_second

    mov byte [stage], '5'
    push dword read_buffer
    push dword 0
    push dword 0
    call ata_read
    add esp, 12
    mov [last_result], eax
    cmp eax, ATA_ERR_INVALID
    jne .fail

    push dword read_buffer
    push dword 257
    push dword 0
    call ata_read
    add esp, 12
    mov [last_result], eax
    cmp eax, ATA_ERR_INVALID
    jne .fail

    push dword 0
    push dword 1
    push dword 0
    call ata_read
    add esp, 12
    mov [last_result], eax
    cmp eax, ATA_ERR_INVALID
    jne .fail

    push dword read_buffer
    push dword 1
    push dword 0xFFFFFFFF
    call ata_read
    add esp, 12
    mov [last_result], eax
    cmp eax, ATA_ERR_RANGE
    jne .fail

    mov byte [stage], '6'
    call ata_init
    mov [last_result], eax
    cmp eax, 1
    jne .fail
    call ata_device_count
    mov [last_result], eax
    cmp eax, 1
    jne .fail
    push dword read_buffer
    push dword 1
    push dword 1
    call ata_read
    add esp, 12
    mov [last_result], eax
    test eax, eax
    jnz .fail
    call check_pattern_1

    mov esi, msg_pass
    call serial_print
    mov eax, 0x10
    mov dx, DEBUG_EXIT
    out dx, eax
.hang:
    cli
    hlt
    jmp .hang

.fail:
    mov esi, msg_fail
    call serial_print
    mov esi, stage
    call serial_print
    mov esi, msg_newline
    call serial_print
    mov esi, msg_status
    call serial_print
    mov eax, [last_result]
    call serial_print_hex
    mov eax, 0x11
    mov dx, DEBUG_EXIT
    out dx, eax
    jmp .hang

; Prueft 512 Bytes gegen (index * 37 + 11) mod 256.
check_pattern_0:
    xor ecx, ecx
.loop:
    mov eax, ecx
    imul eax, eax, 37
    add eax, 11
    and eax, 0xFF
    cmp byte [read_buffer + ecx], al
    jne protected_entry.fail
    inc ecx
    cmp ecx, 512
    jb .loop
    ret

; Prueft 512 Bytes gegen index XOR 0xA5.
check_pattern_1:
    xor ecx, ecx
.loop:
    mov eax, ecx
    xor eax, 0xA5
    cmp byte [read_buffer + ecx], al
    jne protected_entry.fail
    inc ecx
    cmp ecx, 512
    jb .loop
    ret

check_pattern_1_second:
    xor ecx, ecx
.loop:
    mov eax, ecx
    xor eax, 0xA5
    cmp byte [read_buffer + ecx + 512], al
    jne protected_entry.fail
    inc ecx
    cmp ecx, 512
    jb .loop
    ret

; Prueft 512 Bytes gegen (index * 13 + 0xC3) mod 256.
check_pattern_256:
    xor ecx, ecx
.loop:
    mov eax, ecx
    imul eax, eax, 13
    add eax, 0xC3
    and eax, 0xFF
    cmp byte [read_buffer + ecx], al
    jne protected_entry.fail
    inc ecx
    cmp ecx, 512
    jb .loop
    ret

serial_print_hex:
    push ebx
    mov edi, hex_buffer
    mov ecx, 8
.loop:
    rol eax, 4
    mov bl, al
    and bl, 0x0F
    cmp bl, 9
    jbe .digit
    add bl, 'A' - 10
    jmp .store
.digit:
    add bl, '0'
.store:
    mov [edi], bl
    inc edi
    dec ecx
    jnz .loop
    mov byte [edi], 0
    mov esi, hex_buffer
    call serial_print
    mov esi, msg_newline
    call serial_print
    pop ebx
    ret

serial_init:
    mov dx, COM1 + 1
    xor al, al
    out dx, al
    mov dx, COM1 + 3
    mov al, 0x80
    out dx, al
    mov dx, COM1
    mov al, 1
    out dx, al
    mov dx, COM1 + 1
    xor al, al
    out dx, al
    mov dx, COM1 + 3
    mov al, 0x03
    out dx, al
    mov dx, COM1 + 2
    mov al, 0xC7
    out dx, al
    ret

serial_print:
    lodsb
    test al, al
    jz .done
    push eax
.wait:
    mov dx, COM1 + 5
    in al, dx
    test al, 0x20
    jz .wait
    pop eax
    mov dx, COM1
    out dx, al
    jmp serial_print
.done:
    ret

section .rodata
align 8
gdt:
    dq 0
    dq 0x00CF9A000000FFFF
    dq 0x00CF92000000FFFF
gdt_end:
gdt_descriptor:
    dw gdt_end - gdt - 1
    dd gdt

msg_pass: db 'ATA_TEST_PASS devices=1', 10, 0
msg_fail: db 'ATA_TEST_FAIL stage=', 0
msg_newline: db 10, 0
msg_status: db 'status=0x', 0

section .bss
alignb 16
global bss_start
global bss_end
bss_start:
    resb 16384
stack_top:
    read_buffer: resb 1024
    stage: resb 1
    stage_term: resb 1
    last_result: resd 1
    hex_buffer: resb 9
bss_end:
