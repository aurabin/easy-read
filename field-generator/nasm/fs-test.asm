; Selbsttest fuer den NASM-Dateisystemleser. Linux i386, keine libc.
BITS 32

extern fs_set_reader
extern fs_mount_iso
extern fs_mount_fat32
extern fs_open
extern fs_read

%define CHAIN_LEN 5000

%macro EXPECT_EQ 1
    cmp eax, %1
    jne test_fail
%endmacro

section .text
global _start

_start:
    mov byte [stage], '1'
    cmp dword [esp], 4
    jne test_fail

    mov ebx, [esp + 8]
    mov [image_path], ebx
    mov ebx, [esp + 12]
    movzx eax, byte [ebx]
    mov [image_type], eax
    cmp al, 'i'
    je .type_ok
    cmp al, 'f'
    jne test_fail
.type_ok:
    mov ebx, [esp + 16]
    movzx eax, byte [ebx]
    mov [test_mode], eax
    cmp al, 'p'
    je .mode_ok
    cmp al, 'm'
    je .mode_ok
    cmp al, 'b'
    je .mode_ok
    cmp al, 'c'
    je .mode_ok
    cmp al, 't'
    jne test_fail
.mode_ok:
    mov eax, 5
    mov ebx, [image_path]
    xor ecx, ecx
    xor edx, edx
    int 0x80
    test eax, eax
    js test_fail
    mov [image_fd], eax

    mov eax, 19
    mov ebx, [image_fd]
    xor ecx, ecx
    mov edx, 2
    int 0x80
    test eax, eax
    jle test_fail
    mov [image_size], eax

    mov eax, 192
    xor ebx, ebx
    mov ecx, [image_size]
    mov edx, 1
    mov esi, 2
    mov edi, [image_fd]
    xor ebp, ebp
    int 0x80
    test eax, eax
    js test_fail
    mov [image_map], eax

    push dword memory_read
    call fs_set_reader
    add esp, 4

    mov byte [stage], '2'
    cmp byte [image_type], 'i'
    je .mount_iso
    push dword 0
    call fs_mount_fat32
    add esp, 4
    jmp .mounted
.mount_iso:
    push dword 0
    call fs_mount_iso
    add esp, 4
.mounted:
    mov [mount_result], eax
    cmp byte [test_mode], 'b'
    je .bad_mount
    cmp byte [test_mode], 'c'
    je .bad_chain
    cmp byte [test_mode], 't'
    je .truncated
    EXPECT_EQ 0
    cmp byte [test_mode], 'm'
    je .missing_only
    jmp .positive

.bad_mount:
    test eax, eax
    jnz print_pass
    jmp test_fail

.bad_chain:
    EXPECT_EQ 0
    mov byte [stage], '3'
    push dword chain_handle
    push dword bad_chain_path
    call fs_open
    add esp, 8
    EXPECT_EQ 0
    cmp dword [chain_handle + 8], CHAIN_LEN
    jne test_fail
    mov byte [stage], '4'
    push dword CHAIN_LEN
    push dword file_data
    push dword 0
    push dword chain_handle
    call fs_read
    add esp, 16
    EXPECT_EQ -1
    jmp print_pass

.truncated:
    test eax, eax
    jnz print_pass
    mov byte [stage], '3'
    push dword other_handle
    push dword file_path
    call fs_open
    add esp, 8
    EXPECT_EQ -1
    jmp print_pass

.missing_only:
    mov byte [stage], '3'
    call run_missing_tests
    jmp print_pass

.positive:
    mov byte [stage], '3'
    push dword file_handle
    push dword file_path
    call fs_open
    add esp, 8
    EXPECT_EQ 0
    cmp dword [file_handle + 8], expected_len
    jne test_fail
    cmp byte [image_type], 'i'
    je .hello_type_iso
    cmp dword [file_handle], 2
    jne test_fail
    jmp .hello_type_done
.hello_type_iso:
    cmp dword [file_handle], 1
    jne test_fail
.hello_type_done:
    mov byte [stage], '4'
    push dword expected_len
    push dword file_data
    push dword 0
    push dword file_handle
    call fs_read
    add esp, 16
    EXPECT_EQ expected_len

    mov byte [stage], '5'
    mov esi, file_data
    mov edi, expected_data
    mov ecx, expected_len
    repe cmpsb
    jne test_fail

    mov byte [stage], '6'
    push dword chain_handle
    push dword chain_path
    call fs_open
    add esp, 8
    EXPECT_EQ 0
    cmp dword [chain_handle + 8], CHAIN_LEN
    jne test_fail
    push dword CHAIN_LEN
    push dword file_data
    push dword 0
    push dword chain_handle
    call fs_read
    add esp, 16
    EXPECT_EQ CHAIN_LEN

    mov byte [stage], '7'
    mov esi, file_data
    mov ecx, CHAIN_LEN
    xor ebx, ebx
    call check_pattern
    test eax, eax
    jnz test_fail

    mov byte [stage], '8'
    push dword 31
    push dword partial_data
    push dword 2041
    push dword chain_handle
    call fs_read
    add esp, 16
    EXPECT_EQ 31
    mov esi, partial_data
    mov ecx, 31
    mov ebx, 2041
    call check_pattern
    test eax, eax
    jnz test_fail

    push dword 7
    push dword partial_data
    push dword 4993
    push dword chain_handle
    call fs_read
    add esp, 16
    EXPECT_EQ 7
    mov esi, partial_data
    mov ecx, 7
    mov ebx, 4993
    call check_pattern
    test eax, eax
    jnz test_fail

    mov byte [partial_data], 0xA5
    push dword 0
    push dword partial_data
    push dword CHAIN_LEN
    push dword chain_handle
    call fs_read
    add esp, 16
    EXPECT_EQ 0
    cmp byte [partial_data], 0xA5
    jne test_fail

    mov byte [stage], '9'
    push dword 1
    push dword partial_data
    push dword CHAIN_LEN
    push dword chain_handle
    call fs_read
    add esp, 16
    EXPECT_EQ -1
    push dword 0
    push dword partial_data
    push dword CHAIN_LEN + 1
    push dword chain_handle
    call fs_read
    add esp, 16
    EXPECT_EQ -1
    push dword 1
    push dword partial_data
    push dword 0xFFFFFFFF
    push dword chain_handle
    call fs_read
    add esp, 16
    EXPECT_EQ -1

    mov byte [stage], 'A'
    push dword other_handle
    push dword root_path
    call fs_open
    add esp, 8
    EXPECT_EQ 0
    push dword other_handle
    push dword lower_path
    call fs_open
    add esp, 8
    EXPECT_EQ 0
    cmp dword [other_handle + 8], expected_len
    jne test_fail
    call run_missing_tests
    jmp print_pass

print_pass:
    cmp byte [image_type], 'i'
    je .iso
    mov ecx, msg_pass_fat
    mov edx, msg_pass_fat_len
    jmp .write
.iso:
    mov ecx, msg_pass_iso
    mov edx, msg_pass_iso_len
.write:
    mov eax, 4
    mov ebx, 1
    int 0x80
    xor ebx, ebx
    mov eax, 1
    int 0x80

test_fail:
    mov eax, 4
    mov ebx, 1
    mov ecx, msg_fail
    mov edx, msg_fail_len
    int 0x80
    mov al, [stage]
    mov [stage_buffer], al
    mov byte [stage_buffer + 1], 10
    mov eax, 4
    mov ebx, 1
    mov ecx, stage_buffer
    mov edx, 2
    int 0x80
    mov ebx, 1
    mov eax, 1
    int 0x80

; Alle angegebenen Namen muessen fehlschlagen.
run_missing_tests:
    push dword other_handle
    push dword missing_path
    call fs_open
    add esp, 8
    EXPECT_EQ -1
    push dword other_handle
    push dword nested_missing_path
    call fs_open
    add esp, 8
    EXPECT_EQ -1
    push dword other_handle
    push dword prefix_path
    call fs_open
    add esp, 8
    EXPECT_EQ -1
    push dword other_handle
    push dword through_file_path
    call fs_open
    add esp, 8
    EXPECT_EQ -1
    push dword other_handle
    push dword long_path
    call fs_open
    add esp, 8
    EXPECT_EQ -1
    ret

; Prueft bytes = (index * 37 + 11) mod 256.
; ESI = Daten, ECX = Laenge, EBX = erster Index.
check_pattern:
    pushad
.loop:
    test ecx, ecx
    jz .ok
    mov eax, ebx
    imul eax, 37
    add eax, 11
    cmp [esi], al
    jne .bad
    inc esi
    inc ebx
    dec ecx
    jmp .loop
.ok:
    xor eax, eax
    jmp .done
.bad:
    mov eax, -1
.done:
    mov [esp + 28], eax
    popad
    ret

; int memory_read(uint32 lba, uint32 count, void *dst)
memory_read:
    pushad
    mov eax, [esp + 36]
    mov ecx, [esp + 40]
    mov edi, [esp + 44]
    shl eax, 9
    jc .fail
    mov edx, eax
    mov ebx, [image_size]
    sub ebx, edx
    jb .fail
    mov eax, ecx
    shl eax, 9
    jc .fail
    cmp eax, ebx
    ja .fail
    shl ecx, 9
    mov esi, edx
    add esi, [image_map]
    jc .fail
    rep movsb
    xor eax, eax
    jmp .done
.fail:
    mov eax, -1
.done:
    mov [esp + 28], eax
    popad
    ret

section .data
file_path: db '/HELLO.TXT', 0
chain_path: db '/NEST/CHAIN.BIN', 0
bad_chain_path: db '/CHAIN.BIN', 0
root_path: db '/', 0
lower_path: db '/hello.txt', 0
missing_path: db '/MISSING.TXT', 0
nested_missing_path: db '/NEST/MISSING.BIN', 0
prefix_path: db '/HELLO.TX', 0
through_file_path: db '/HELLO.TXT/CHILD', 0
long_path: db '/'
times 64 db 'A'
db 0
expected_data: db 'NASM_FS_OK', 10
expected_len equ $ - expected_data
msg_pass_iso: db 'PASS: ISO9660', 10
msg_pass_iso_len equ $ - msg_pass_iso
msg_pass_fat: db 'PASS: FAT32', 10
msg_pass_fat_len equ $ - msg_pass_fat
msg_fail: db 'FAIL: Dateisystemleser Stufe '
msg_fail_len equ $ - msg_fail

section .bss
alignb 16
image_path: resd 1
image_type: resd 1
test_mode: resd 1
image_fd: resd 1
image_size: resd 1
image_map: resd 1
mount_result: resd 1
file_handle: resb 16
chain_handle: resb 16
other_handle: resb 16
file_data: resb CHAIN_LEN
partial_data: resb 64
stage: resb 1
stage_buffer: resb 2
