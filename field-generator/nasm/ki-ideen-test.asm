; Selbsttest fuer die eigenen Assembly-Ideen. Linux i386, keine libc.
BITS 32

extern idea_tree_init
extern idea_tree_insert
extern idea_tree_best_leaf
extern idea_tree_path
extern idea_lsh_hash
extern idea_lsh_bucket
extern idea_lsh_filter
extern idea_attention_set
extern idea_attention_clear
extern idea_attention_test
extern idea_attention_count
extern idea_memory_reset
extern idea_memory_observe
extern idea_memory_best

section .text
global _start

_start:
    mov byte [stage], '1'
    call idea_tree_init
    push dword 50
    push dword 10
    call idea_tree_insert
    add esp, 8
    cmp eax, 0
    jne .fail

    push dword 80
    push dword 5
    call idea_tree_insert
    add esp, 8
    cmp eax, 1
    jne .fail

    push dword 20
    push dword 15
    call idea_tree_insert
    add esp, 8
    push dword 100
    push dword 7
    call idea_tree_insert
    add esp, 8
    cmp eax, 3
    jne .fail

    call idea_tree_best_leaf
    cmp eax, 3
    jne .fail

    push dword 8
    push dword path_buffer
    push dword 3
    call idea_tree_path
    add esp, 12
    cmp eax, 3
    jne .fail
    cmp dword [path_buffer], 10
    jne .fail
    cmp dword [path_buffer + 4], 5
    jne .fail
    cmp dword [path_buffer + 8], 7
    jne .fail

    mov byte [stage], '2'
    push dword 123
    call idea_lsh_hash
    add esp, 4
    test eax, eax
    jz .fail

    push dword 0
    push dword 1
    call idea_lsh_bucket
    add esp, 8
    mov ebx, eax
    cmp ebx, 3
    ja .fail
    push dword 8
    push dword filtered
    push ebx
    push dword 8
    push dword tokens
    call idea_lsh_filter
    add esp, 20
    test eax, eax
    jz .fail
    cmp dword [filtered], 1
    jne .fail

    mov byte [stage], '3'
    push dword 0
    call idea_attention_set
    add esp, 4
    push dword 63
    call idea_attention_set
    add esp, 4
    push dword 64
    call idea_attention_set
    add esp, 4
    push dword 255
    call idea_attention_set
    add esp, 4
    mov byte [stage], 'a'
    call idea_attention_count
    cmp eax, 4
    jne .fail
    mov byte [stage], 'b'
    push dword 64
    call idea_attention_test
    add esp, 4
    test eax, eax
    jz .fail
    mov byte [stage], 'c'
    push dword 64
    call idea_attention_clear
    add esp, 4
    call idea_attention_count
    cmp eax, 3
    jne .fail

    mov byte [stage], '4'
    call idea_memory_reset
    push dword 50
    push dword 1
    call idea_memory_observe
    add esp, 8
    push dword 10
    push dword 2
    call idea_memory_observe
    add esp, 8
    push dword 90
    push dword 3
    call idea_memory_observe
    add esp, 8
    mov byte [stage], 'd'
    call idea_memory_best
    cmp eax, 1
    jne .fail
    mov byte [stage], 'e'
    push dword 95
    push dword 2
    call idea_memory_observe
    add esp, 8
    call idea_memory_best
    cmp eax, 0
    jne .fail

    mov eax, 4
    mov ebx, 1
    mov ecx, msg_pass
    mov edx, msg_pass_len
    int 0x80
    xor ebx, ebx
    mov eax, 1
    int 0x80

.fail:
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

section .data
tokens: dd 1, 2, 3, 4, 5, 6, 7, 8
msg_pass: db 'PASS: KI-Ideen in Assembly', 10
msg_pass_len equ $ - msg_pass
msg_fail: db 'FAIL: KI-Ideen', 10
msg_fail_len equ $ - msg_fail

section .bss
alignb 16
path_buffer: resd 8
filtered: resd 8
stage: resb 1
stage_buffer: resb 2
