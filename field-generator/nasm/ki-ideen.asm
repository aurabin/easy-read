; Kleine eigene Assembly-Bausteine. Anregung: Infini-AI-Lab (Quelle nicht belegt, kein Link im Projekt).
; Keine Python-Implementierung und kein kopierter Code.
; 1: Kandidatenbaum fuer spekulative Decodierung.
; 2: LSH-artige Buckets fuer die Kandidatenauswahl.
; 3: Sparse Attention als Bitmaske.
; 4: Ein kleiner Ringspeicher fuer fortlaufendes Lernen.

BITS 32

TREE_NODES           equ 16
MEMORY_SLOTS         equ 8
ATTENTION_BITS       equ 256
NONE32               equ 0xFFFFFFFF

struc IdeaTreeNode
    .left: resd 1
    .right: resd 1
    .parent: resd 1
    .token: resd 1
    .score: resd 1
endstruc

section .text
global idea_tree_init
global idea_tree_insert
global idea_tree_best_leaf
global idea_tree_path
global idea_lsh_hash
global idea_lsh_bucket
global idea_lsh_filter
global idea_attention_set
global idea_attention_clear
global idea_attention_test
global idea_attention_count
global idea_memory_reset
global idea_memory_observe
global idea_memory_best

; int idea_tree_init(void)
idea_tree_init:
    pushad
    cld
    mov edi, tree_nodes
    mov ecx, (TREE_NODES * IdeaTreeNode_size) / 4
    mov eax, NONE32
    rep stosd
    mov edi, tree_active
    mov ecx, TREE_NODES
    xor eax, eax
    rep stosb
    mov dword [tree_count], 0
    xor eax, eax
    mov [esp + 28], eax
    popad
    ret

; int idea_tree_insert(uint32 token, uint32 score)
idea_tree_insert:
    pushad
    mov eax, [esp + 36]
    mov [new_token], eax
    mov eax, [esp + 40]
    mov [new_score], eax
    xor ecx, ecx
.find_free:
    cmp ecx, TREE_NODES
    jae .full
    cmp byte [tree_active + ecx], 0
    je .found
    inc ecx
    jmp .find_free
.full:
    mov eax, -1
    jmp .done
.found:
    mov [new_index], ecx
    cmp dword [tree_count], 0
    je .root
    xor ebx, ebx
.walk:
    imul esi, ebx, IdeaTreeNode_size
    mov eax, [new_token]
    cmp eax, [tree_nodes + esi + IdeaTreeNode.token]
    jb .left
    mov eax, [tree_nodes + esi + IdeaTreeNode.right]
    cmp eax, NONE32
    jne .have_child
    mov eax, [new_index]
    mov [tree_nodes + esi + IdeaTreeNode.right], eax
    jmp .attach
.left:
    mov eax, [tree_nodes + esi + IdeaTreeNode.left]
    cmp eax, NONE32
    jne .have_child
    mov eax, [new_index]
    mov [tree_nodes + esi + IdeaTreeNode.left], eax
    jmp .attach
.have_child:
    mov ebx, eax
    jmp .walk
.attach:
    mov eax, [new_index]
    imul eax, IdeaTreeNode_size
    mov [tree_nodes + eax + IdeaTreeNode.parent], ebx
    jmp .store
.root:
    mov eax, [new_index]
    imul eax, IdeaTreeNode_size
    mov dword [tree_nodes + eax + IdeaTreeNode.parent], NONE32
.store:
    mov eax, [new_index]
    mov byte [tree_active + eax], 1
    imul eax, IdeaTreeNode_size
    mov edx, [new_token]
    mov [tree_nodes + eax + IdeaTreeNode.token], edx
    mov edx, [new_score]
    mov [tree_nodes + eax + IdeaTreeNode.score], edx
    inc dword [tree_count]
    mov eax, [new_index]
.done:
    mov [esp + 28], eax
    popad
    ret

; int idea_tree_best_leaf(void)
idea_tree_best_leaf:
    pushad
    mov dword [best_index], -1
    mov dword [best_score], 0
    xor ebx, ebx
.scan:
    cmp ebx, TREE_NODES
    jae .done
    cmp byte [tree_active + ebx], 0
    je .next
    imul eax, ebx, IdeaTreeNode_size
    cmp dword [tree_nodes + eax + IdeaTreeNode.left], NONE32
    jne .next
    cmp dword [tree_nodes + eax + IdeaTreeNode.right], NONE32
    jne .next
    mov edx, [tree_nodes + eax + IdeaTreeNode.score]
    cmp dword [best_index], -1
    je .better
    cmp edx, [best_score]
    jbe .next
.better:
    mov [best_index], ebx
    mov [best_score], edx
.next:
    inc ebx
    jmp .scan
.done:
    mov eax, [best_index]
    mov [esp + 28], eax
    popad
    ret

; int idea_tree_path(uint32 node, uint32 *buffer, uint32 max)
idea_tree_path:
    pushad
    mov eax, [esp + 36]
    mov [path_node], eax
    mov edi, [esp + 40]
    mov [path_buffer], edi
    mov eax, [esp + 44]
    mov [path_max], eax
    xor ecx, ecx
.walk:
    mov eax, [path_node]
    cmp eax, NONE32
    je .reverse
    cmp ecx, [path_max]
    jae .full
    imul eax, IdeaTreeNode_size
    mov edx, [tree_nodes + eax + IdeaTreeNode.token]
    mov eax, [path_buffer]
    mov [eax + ecx * 4], edx
    mov eax, [path_node]
    imul eax, IdeaTreeNode_size
    mov eax, [tree_nodes + eax + IdeaTreeNode.parent]
    mov [path_node], eax
    inc ecx
    jmp .walk
.full:
    mov eax, -1
    jmp .done
.reverse:
    mov eax, ecx
    shr eax, 1
    mov [path_half], eax
    xor ebx, ebx
.reverse_loop:
    cmp ebx, [path_half]
    jae .done_ok
    mov eax, ecx
    dec eax
    sub eax, ebx
    mov edx, [path_buffer]
    mov esi, [edx + ebx * 4]
    mov edi, [edx + eax * 4]
    mov [edx + ebx * 4], edi
    mov [edx + eax * 4], esi
    inc ebx
    jmp .reverse_loop
.done_ok:
    mov eax, ecx
.done:
    mov [esp + 28], eax
    popad
    ret

; uint32 idea_lsh_hash(uint32 token)
idea_lsh_hash:
    mov eax, [esp + 4]
    xor eax, 0x9E3779B9
    mov ecx, eax
    shr ecx, 16
    xor eax, ecx
    imul eax, eax, 0x85EBCA6B
    mov ecx, eax
    shr ecx, 13
    xor eax, ecx
    imul eax, eax, 0xC2B2AE35
    mov ecx, eax
    shr ecx, 16
    xor eax, ecx
    ret

; uint32 idea_lsh_bucket(uint32 token, uint32 seed)
idea_lsh_bucket:
    push dword [esp + 4]
    call idea_lsh_hash
    add esp, 4
    xor eax, [esp + 8]
    and eax, 3
    ret

; int idea_lsh_filter(uint32 *tokens, uint32 count, uint32 bucket,
;                     uint32 *out, uint32 max)
idea_lsh_filter:
    pushad
    mov esi, [esp + 36]
    mov eax, [esp + 40]
    mov [filter_count], eax
    mov eax, [esp + 44]
    mov [filter_bucket], eax
    mov edi, [esp + 48]
    mov [filter_out], edi
    mov eax, [esp + 52]
    mov [filter_max], eax
    xor ecx, ecx
    xor edx, edx
.loop:
    cmp ecx, [filter_count]
    jae .done
    cmp edx, [filter_max]
    jae .full
    mov eax, [esi + ecx * 4]
    mov ebx, eax
    xor eax, 0x9E3779B9
    mov edi, eax
    shr edi, 16
    xor eax, edi
    imul eax, eax, 0x85EBCA6B
    mov edi, eax
    shr edi, 13
    xor eax, edi
    imul eax, eax, 0xC2B2AE35
    mov edi, eax
    shr edi, 16
    xor eax, edi
    and eax, 3
    cmp eax, [filter_bucket]
    jne .next
    mov eax, [filter_out]
    mov [eax + edx * 4], ebx
    inc edx
.next:
    inc ecx
    jmp .loop
.full:
    mov eax, -1
    jmp .done
.done:
    mov eax, edx
    mov [esp + 28], eax
    popad
    ret

; void idea_attention_set(uint32 bit)
idea_attention_set:
    pushad
    mov eax, [esp + 36]
    cmp eax, ATTENTION_BITS
    jae .done
    mov ecx, eax
    and ecx, 31
    shr eax, 5
    mov edx, 1
    shl edx, cl
    or [attention_mask + eax * 4], edx
.done:
    popad
    ret

; void idea_attention_clear(uint32 bit)
idea_attention_clear:
    pushad
    mov eax, [esp + 36]
    cmp eax, ATTENTION_BITS
    jae .done
    mov ecx, eax
    and ecx, 31
    shr eax, 5
    mov edx, 1
    shl edx, cl
    not edx
    and [attention_mask + eax * 4], edx
.done:
    popad
    ret

; int idea_attention_test(uint32 bit)
idea_attention_test:
    pushad
    mov eax, [esp + 36]
    cmp eax, ATTENTION_BITS
    jae .no
    mov ecx, eax
    and ecx, 31
    shr eax, 5
    mov edx, 1
    shl edx, cl
    test [attention_mask + eax * 4], edx
    jz .no
    mov eax, 1
    jmp .done
.no:
    xor eax, eax
.done:
    mov [esp + 28], eax
    popad
    ret

; int idea_attention_count(void)
idea_attention_count:
    pushad
    xor ebx, ebx
    xor ecx, ecx
.scan:
    cmp ecx, ATTENTION_BITS / 32
    jae .done
    mov eax, [attention_mask + ecx * 4]
.pop:
    test eax, eax
    jz .next
    inc ebx
    mov edx, eax
    dec edx
    and eax, edx
    jmp .pop
.next:
    inc ecx
    jmp .scan
.done:
    mov eax, ebx
    mov [esp + 28], eax
    popad
    ret

; void idea_memory_reset(void)
idea_memory_reset:
    pushad
    mov edi, memory_records
    mov ecx, MEMORY_SLOTS * 3
    xor eax, eax
    rep stosd
    mov dword [memory_clock], 0
    popad
    ret

; int idea_memory_observe(uint32 hash, uint32 error)
idea_memory_observe:
    pushad
    mov eax, [esp + 36]
    mov [observe_hash], eax
    mov eax, [esp + 40]
    mov [observe_error], eax
    inc dword [memory_clock]
    xor ecx, ecx
.find:
    cmp ecx, MEMORY_SLOTS
    jae .full
    imul eax, ecx, 12
    cmp dword [memory_records + eax], 0
    je .store_empty
    mov edx, [observe_hash]
    cmp [memory_records + eax], edx
    je .update
    inc ecx
    jmp .find
.update:
    imul eax, ecx, 12
    mov edx, [observe_error]
    mov [memory_records + eax + 4], edx
    mov edx, [memory_clock]
    mov [memory_records + eax + 8], edx
    mov eax, ecx
    jmp .done
.store_empty:
    imul eax, ecx, 12
    mov edx, [observe_hash]
    mov [memory_records + eax], edx
    mov edx, [observe_error]
    mov [memory_records + eax + 4], edx
    mov edx, [memory_clock]
    mov [memory_records + eax + 8], edx
    mov eax, ecx
    jmp .done
.full:
    mov dword [replace_index], -1
    mov dword [replace_error], 0
    xor ecx, ecx
.choose:
    cmp ecx, MEMORY_SLOTS
    jae .replace
    imul eax, ecx, 12
    cmp dword [replace_index], -1
    je .pick
    mov edx, [memory_records + eax + 4]
    cmp edx, [replace_error]
    jbe .next
.pick:
    mov [replace_index], ecx
    mov edx, [memory_records + eax + 4]
    mov [replace_error], edx
.next:
    inc ecx
    jmp .choose
.replace:
    mov ecx, [replace_index]
    imul eax, ecx, 12
    mov edx, [observe_hash]
    mov [memory_records + eax], edx
    mov edx, [observe_error]
    mov [memory_records + eax + 4], edx
    mov edx, [memory_clock]
    mov [memory_records + eax + 8], edx
    mov eax, ecx
.done:
    mov [esp + 28], eax
    popad
    ret

; int idea_memory_best(void)
idea_memory_best:
    pushad
    mov dword [best_memory], -1
    mov dword [best_error], NONE32
    xor ecx, ecx
.scan:
    cmp ecx, MEMORY_SLOTS
    jae .done
    imul eax, ecx, 12
    cmp dword [memory_records + eax], 0
    je .next
    mov edx, [memory_records + eax + 4]
    cmp edx, [best_error]
    jae .next
    mov [best_memory], ecx
    mov [best_error], edx
.next:
    inc ecx
    jmp .scan
.done:
    mov eax, [best_memory]
    mov [esp + 28], eax
    popad
    ret

section .bss
alignb 16
tree_nodes: resb TREE_NODES * IdeaTreeNode_size
tree_active: resb TREE_NODES
tree_count: resd 1
new_token: resd 1
new_score: resd 1
new_index: resd 1
best_index: resd 1
best_score: resd 1
path_node: resd 1
path_buffer: resd 1
path_max: resd 1
path_half: resd 1

filter_count: resd 1
filter_bucket: resd 1
filter_out: resd 1
filter_max: resd 1

attention_mask: resb ATTENTION_BITS / 8

memory_records: resb MEMORY_SLOTS * 12
memory_clock: resd 1
observe_hash: resd 1
observe_error: resd 1
replace_index: resd 1
replace_error: resd 1
best_memory: resd 1
best_error: resd 1
