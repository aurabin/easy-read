; Schreibgeschuetzte ISO9660- und FAT32-Leser in reinem x86-NASM.
; Der Aufrufer liefert einen Blockleser mit 512-Byte-Sektoren.
; ABI: cdecl, 32 Bit Protected Mode.

BITS 32

DEV_SECTOR_SIZE      equ 512
MAX_CLUSTER_SIZE     equ 65536
FS_ISO9660           equ 1
FS_FAT32             equ 2

struc FsVolume
    .type: resd 1
    .part_lba: resd 1
    .block_size: resd 1
    .root_lba: resd 1
    .root_size: resd 1
    .fat_start: resd 1
    .data_start: resd 1
    .spc: resd 1
    .root_cluster: resd 1
endstruc

struc FsFile
    .type: resd 1
    .offset: resd 1
    .size: resd 1
    .cluster: resd 1
endstruc

section .text
global fs_set_reader
global fs_mount_iso
global fs_mount_fat32
global fs_open
global fs_read

; void fs_set_reader(int (*reader)(uint32 lba, uint32 count, void *dst))
fs_set_reader:
    mov eax, [esp + 4]
    mov [blk_read_hook], eax
    ret

; Interner Blockleser.
; int blk_read(uint32 lba, uint32 count, void *dst)
blk_read:
    push ebx
    mov ebx, [blk_read_hook]
    test ebx, ebx
    jz .fail
    push dword [esp + 16]
    push dword [esp + 16]
    push dword [esp + 16]
    call ebx
    add esp, 12
    pop ebx
    ret
.fail:
    pop ebx
    mov eax, -1
    ret

; Liest Bytes aus einem Geraet mit 512-Byte-Sektoren.
; int read_bytes(uint32 byte_offset, void *dst, uint32 len)
read_bytes:
    pushad
    mov ecx, [esp + 36]
    add ecx, [esp + 44]
    jc .fail
    mov eax, [esp + 36]
    xor edx, edx
    mov ebx, DEV_SECTOR_SIZE
    div ebx
    mov [io_lba], eax
    mov [io_within], edx
    mov eax, [esp + 40]
    mov [io_dst], eax
    mov eax, [esp + 44]
    mov [io_left], eax
.loop:
    cmp dword [io_left], 0
    je .ok
    push dword sector_buffer
    push dword 1
    push dword [io_lba]
    call blk_read
    add esp, 12
    test eax, eax
    jnz .fail
    mov esi, sector_buffer
    add esi, [io_within]
    mov edi, [io_dst]
    mov ecx, DEV_SECTOR_SIZE
    sub ecx, [io_within]
    cmp ecx, [io_left]
    jbe .chunk_ok
    mov ecx, [io_left]
.chunk_ok:
    mov [io_chunk], ecx
    rep movsb
    mov ecx, [io_chunk]
    add [io_dst], ecx
    sub [io_left], ecx
    inc dword [io_lba]
    mov dword [io_within], 0
    jmp .loop
.ok:
    xor eax, eax
    jmp .done
.fail:
    mov eax, -1
.done:
    mov [esp + 28], eax
    popad
    ret

; int fs_mount_iso(uint32 partition_lba)
fs_mount_iso:
    pushad
    mov dword [volume + FsVolume.type], 0
    mov eax, [esp + 36]
    shl eax, 9
    jc .fail
    add eax, 16 * 2048
    jc .fail
    push dword 2048
    push dword dir_buffer
    push eax
    call read_bytes
    add esp, 12
    test eax, eax
    jnz .fail

    cmp dword [dir_buffer + 1], 0x30304443 ; "CD00"
    jne .fail
    cmp byte [dir_buffer + 5], '1'
    jne .fail
    cmp byte [dir_buffer + 6], 1
    jne .fail
    movzx eax, word [dir_buffer + 128]
    movzx edx, word [dir_buffer + 130]
    rol dx, 8
    cmp eax, edx
    jne .fail
    cmp eax, 512
    jb .fail
    cmp eax, 8192
    ja .fail
    test eax, 511
    jnz .fail

    mov ebx, [esp + 36]
    mov [volume + FsVolume.part_lba], ebx
    mov dword [volume + FsVolume.type], FS_ISO9660
    mov [volume + FsVolume.block_size], eax

    mov esi, dir_buffer + 156
    cmp byte [esi], 34
    jb .fail
    mov eax, [esi + 2]
    mov edx, [esi + 6]
    bswap edx
    cmp eax, edx
    jne .fail
    mov [volume + FsVolume.root_lba], eax
    mov eax, [esi + 10]
    mov edx, [esi + 14]
    bswap edx
    cmp eax, edx
    jne .fail
    mov [volume + FsVolume.root_size], eax
    xor eax, eax
    jmp .done
.fail:
    mov dword [volume + FsVolume.type], 0
    mov eax, -1
.done:
    mov [esp + 28], eax
    popad
    ret

; Liest den naechsten Pfadbestandteil nach Grossbuchstaben.
; ESI = Pfad, EDI = Puffer. ECX = Laenge, EAX = 1 wenn noch ein Teil folgt.
path_component:
    cmp byte [esi], '/'
    jne .copy
    inc esi
.copy:
    xor ecx, ecx
    cmp byte [esi], 0
    je .empty
.loop:
    mov al, [esi]
    test al, al
    jz .end
    cmp al, '/'
    je .slash
    cmp ecx, 63
    jae .long
    cmp al, 'a'
    jb .store
    cmp al, 'z'
    ja .store
    sub al, 32
.store:
    mov [edi + ecx], al
    inc ecx
    inc esi
    jmp .loop
.slash:
    inc esi
    mov byte [edi + ecx], 0
    mov eax, 1
    ret
.end:
    mov byte [edi + ecx], 0
    xor eax, eax
    ret
.empty:
    mov byte [edi], 0
    xor eax, eax
    ret
.long:
    mov byte [edi + ecx], 0
    mov eax, -1
    ret

; Vergleicht einen ISO9660-Namen. ESI = Datenname, EDI = gesuchter Name.
iso_name_match:
    pushad
    mov ecx, [esi + 32]
    movzx ecx, cl
    add esi, 33
.entry_loop:
    test ecx, ecx
    jz .entry_end
    lodsb
    cmp al, ';'
    je .entry_end
    jmp .entry_char
.entry_end:
    xor eax, eax
    jmp .compare
.entry_char:
    ; Der aktuelle Datenname wird separat byteweise verglichen.
    ; Diese Schleppe wird nur fuer das Ende benoetigt.
    ; Der Vergleich erfolgt in iso_compare_name.
    jmp .compare
.compare:
    popad
    ret

; Vereinfachter direkter Vergleich mit Laengenpruefung.
; ESI = Record, EDI = gesuchter Name. EAX = 1 bei Gleichheit.
iso_compare_name:
    pushad
    movzx ecx, byte [esi + 32]
    lea esi, [esi + 33]
    xor edx, edx
.name_loop:
    test ecx, ecx
    jz .name_end
    lodsb
    dec ecx
    cmp al, ';'
    je .name_end
    cmp al, 'a'
    jb .store
    cmp al, 'z'
    ja .store
    sub al, 32
.store:
    cmp al, [edi + edx]
    jne .no
    inc edx
    jmp .name_loop
.name_end:
    cmp byte [edi + edx], 0
    jne .no
    mov eax, 1
    jmp .done
.no:
    xor eax, eax
.done:
    mov [esp + 28], eax
    popad
    ret

; Sucht einen Eintrag in einem ISO9660-Verzeichnis.
; EAX = Verzeichnis-LBA, EDX = Groesse, ESI = Name.
; Gefundene Werte stehen in found_lba, found_size, found_flags.
iso_find_entry:
    pushad
    mov [find_dir_lba], eax
    mov [find_dir_size], edx
    mov [find_name], esi
    xor eax, eax
    mov [find_pos], eax
.sector_loop:
    mov eax, [find_pos]
    cmp eax, [find_dir_size]
    jae .fail
    mov ebx, [find_dir_lba]
    xor edx, edx
    mov ecx, [volume + FsVolume.block_size]
    div ecx
    add ebx, eax
    mov eax, ebx
    imul eax, [volume + FsVolume.block_size]
    jc .fail
    mov edx, [volume + FsVolume.part_lba]
    shl edx, 9
    jc .fail
    add eax, edx
    jc .fail
    push dword [volume + FsVolume.block_size]
    push dword dir_buffer
    push eax
    call read_bytes
    add esp, 12
    test eax, eax
    jnz .fail

    xor eax, eax
    mov [record_pos], eax
    mov eax, [volume + FsVolume.block_size]
    mov ebx, [find_dir_size]
    sub ebx, [find_pos]
    cmp eax, ebx
    jbe .record_left_ok
    mov eax, ebx
.record_left_ok:
    mov [record_left], eax
.record_loop:
    mov eax, [record_left]
    cmp [record_pos], eax
    jae .next_sector
    mov ebx, [record_pos]
    movzx eax, byte [dir_buffer + ebx]
    test eax, eax
    jz .next_sector
    mov [record_len], eax
    cmp eax, 34
    jb .fail
    mov ecx, [record_pos]
    add ecx, eax
    cmp ecx, [record_left]
    ja .fail
    movzx eax, byte [dir_buffer + ebx + 32]
    test eax, eax
    jz .next_record
    lea edx, [eax + 33]
    cmp edx, [record_len]
    ja .fail
    cmp byte [dir_buffer + ebx + 33], '.'
    jne .compare
    cmp eax, 1
    je .next_record
    cmp byte [dir_buffer + ebx + 34], '.'
    jne .compare
.next_record:
    mov eax, [record_len]
    add [record_pos], eax
    jmp .record_loop
.compare:
    lea esi, [dir_buffer + ebx]
    mov edi, [find_name]
    call iso_compare_name
    test eax, eax
    jz .next_record
    mov eax, [esi + 2]
    mov edx, [esi + 6]
    bswap edx
    cmp eax, edx
    jne .fail
    mov [found_lba], eax
    mov eax, [esi + 10]
    mov edx, [esi + 14]
    bswap edx
    cmp eax, edx
    jne .fail
    mov [found_size], eax
    movzx eax, byte [esi + 25]
    mov [found_flags], eax
    xor eax, eax
    jmp .done
.next_sector:
    mov eax, [volume + FsVolume.block_size]
    add [find_pos], eax
    jmp .sector_loop
.fail:
    mov eax, -1
.done:
    mov [esp + 28], eax
    popad
    ret

; int iso_open(const char *path, FsFile *file)
iso_open:
    pushad
    mov esi, [esp + 36]
    mov [open_path_ptr], esi
    mov edi, [esp + 40]
    mov [open_file], edi
    mov eax, [volume + FsVolume.root_lba]
    mov [open_lba], eax
    mov eax, [volume + FsVolume.root_size]
    mov [open_size], eax
    lea edi, [component_buffer]
    call path_component
    mov [open_path_ptr], esi
    mov [open_more], eax
    test eax, eax
    js .fail
    test ecx, ecx
    jz .root
.next:
    mov eax, [open_lba]
    mov edx, [open_size]
    lea esi, [component_buffer]
    call iso_find_entry
    test eax, eax
    jnz .fail
    cmp dword [open_more], 1
    je .more
    mov ebx, [open_file]
    mov dword [ebx + FsFile.type], FS_ISO9660
    mov eax, [found_lba]
    mov edx, [volume + FsVolume.block_size]
    imul eax, edx
    jc .fail
    mov [ebx + FsFile.offset], eax
    mov eax, [found_size]
    mov [ebx + FsFile.size], eax
    xor eax, eax
    jmp .done
.more:
    test byte [found_flags], 2
    jz .fail
    mov eax, [found_lba]
    mov [open_lba], eax
    mov eax, [found_size]
    mov [open_size], eax
    mov esi, [open_path_ptr]
    lea edi, [component_buffer]
    call path_component
    mov [open_path_ptr], esi
    mov [open_more], eax
    test eax, eax
    js .fail
    test ecx, ecx
    jz .fail
    jmp .next
.root:
    mov ebx, [open_file]
    mov dword [ebx + FsFile.type], FS_ISO9660
    mov eax, [volume + FsVolume.root_lba]
    mov edx, [volume + FsVolume.block_size]
    imul eax, edx
    jc .fail
    mov [ebx + FsFile.offset], eax
    mov eax, [volume + FsVolume.root_size]
    mov [ebx + FsFile.size], eax
    xor eax, eax
    jmp .done
.fail:
    mov eax, -1
.done:
    mov [esp + 28], eax
    popad
    ret

; int fs_mount_fat32(uint32 partition_lba)
fs_mount_fat32:
    pushad
    mov dword [volume + FsVolume.type], 0
    mov eax, [esp + 36]
    shl eax, 9
    jc .fail
    push dword 512
    push dword sector_buffer
    push eax
    call read_bytes
    add esp, 12
    test eax, eax
    jnz .fail
    cmp word [sector_buffer + 510], 0xAA55
    jne .fail
    movzx eax, word [sector_buffer + 11]
    cmp eax, 512
    jb .fail
    cmp eax, 4096
    ja .fail
    test eax, 511
    jnz .fail
    mov [fat_bps], eax
    movzx eax, byte [sector_buffer + 13]
    test eax, eax
    jz .fail
    mov edx, eax
    dec edx
    test eax, edx
    jnz .fail
    cmp eax, 128
    ja .fail
    mov [fat_spc], eax
    movzx eax, word [sector_buffer + 14]
    test eax, eax
    jz .fail
    mov [fat_reserved], eax
    movzx eax, byte [sector_buffer + 16]
    test eax, eax
    jz .fail
    mov [fat_count], eax
    cmp word [sector_buffer + 17], 0
    jne .fail
    cmp word [sector_buffer + 22], 0
    jne .fail
    mov eax, [sector_buffer + 36]
    test eax, eax
    jz .fail
    mov [fat_size32], eax
    mov eax, [sector_buffer + 44]
    cmp eax, 2
    jb .fail
    cmp eax, 0x0FFFFFF8
    jae .fail
    mov [fat_root_cluster], eax

    mov eax, [sector_buffer + 32]
    test eax, eax
    jz .fail
    mov ebx, eax
    mov eax, [fat_size32]
    imul eax, [fat_count]
    jc .fail
    jo .fail
    add eax, [fat_reserved]
    jc .fail
    cmp ebx, eax
    jbe .fail
    sub ebx, eax
    xor edx, edx
    mov eax, ebx
    div dword [fat_spc]
    cmp eax, 65525
    jb .fail
    cmp eax, 0x0FFFFFF6
    ja .fail
    mov [fat_cluster_count], eax
    add eax, 2
    cmp [fat_root_cluster], eax
    jae .fail

    mov ebx, [esp + 36]
    mov [volume + FsVolume.part_lba], ebx
    mov dword [volume + FsVolume.type], FS_FAT32
    cmp dword [fat_bps], 512
    jne .fail
    mov eax, [fat_bps]
    mov [volume + FsVolume.block_size], eax
    mov eax, ebx
    add eax, [fat_reserved]
    jc .fail
    mov [volume + FsVolume.fat_start], eax
    mov eax, [fat_size32]
    imul eax, [fat_count]
    jc .fail
    add eax, [volume + FsVolume.fat_start]
    jc .fail
    mov [volume + FsVolume.data_start], eax
    mov eax, [fat_spc]
    mov [volume + FsVolume.spc], eax
    mov eax, [fat_root_cluster]
    mov [volume + FsVolume.root_cluster], eax
    xor eax, eax
    jmp .done
.fail:
    mov dword [volume + FsVolume.type], 0
    mov eax, -1
.done:
    mov [esp + 28], eax
    popad
    ret

; Liest einen Cluster in cluster_buffer. EAX = Cluster.
fat_read_cluster:
    pushad
    mov [fat_cluster], eax
    cmp eax, 2
    jb .fail
    mov edx, [fat_cluster_count]
    add edx, 2
    cmp eax, edx
    jae .fail
    sub eax, 2
    mov edx, [volume + FsVolume.spc]
    imul eax, edx
    jc .fail
    add eax, [volume + FsVolume.data_start]
    jc .fail
    push dword cluster_buffer
    push dword [volume + FsVolume.spc]
    push eax
    call blk_read
    add esp, 12
    test eax, eax
    jnz .fail
    xor eax, eax
    jmp .done
.fail:
    mov eax, -1
.done:
    mov [esp + 28], eax
    popad
    ret

; EAX = Cluster. EAX = naechster Cluster oder -1.
fat_next_cluster:
    pushad
    cmp eax, 2
    jb .fail
    mov edx, [fat_cluster_count]
    add edx, 2
    cmp eax, edx
    jae .fail
    mov [fat_cluster], eax
    mov edx, eax
    shl edx, 2
    mov ebx, DEV_SECTOR_SIZE
    xor eax, eax
    div ebx
    add eax, [volume + FsVolume.fat_start]
    shl eax, 9
    push dword 1
    push dword sector_buffer
    push eax
    call read_bytes
    add esp, 12
    test eax, eax
    jnz .fail
    mov eax, [fat_cluster]
    and eax, 127
    shl eax, 2
    mov eax, [sector_buffer + eax]
    and eax, 0x0FFFFFFF
    cmp eax, 2
    jb .fail
    cmp eax, 0x0FFFFFF8
    jae .eoc
    mov edx, [fat_cluster_count]
    add edx, 2
    cmp eax, edx
    jae .fail
    jmp .done
.eoc:
    mov eax, 0x0FFFFFFF
    jmp .done
.fail:
    mov eax, -1
.done:
    mov [esp + 28], eax
    popad
    ret

; Baut einen vergleichbaren 8.3-Namen. ESI = Directoryintrag.
fat_format_name:
    pushad
    lea edi, [fat_name_buffer]
    xor ecx, ecx
.copy_base:
    cmp ecx, 8
    jae .base_done
    lodsb
    cmp al, ' '
    je .base_done
    mov [edi], al
    inc edi
    inc ecx
    jmp .copy_base
.base_done:
    mov esi, [fat_entry_ptr]
    add esi, 8
    cmp byte [esi], ' '
    je .end
    mov byte [edi], '.'
    inc edi
    xor ecx, ecx
.copy_ext:
    cmp ecx, 3
    jae .end
    lodsb
    cmp al, ' '
    je .end
    mov [edi], al
    inc edi
    inc ecx
    jmp .copy_ext
.end:
    mov byte [edi], 0
    popad
    ret

; Vergleicht FAT-Name mit Pfadbestandteil. EAX = 1 bei Gleichheit.
fat_name_match:
    pushad
    mov [fat_entry_ptr], esi
    call fat_format_name
    lea esi, [fat_name_buffer]
    mov edi, component_buffer
.loop:
    mov al, [edi]
    test al, al
    jz .search_end
    mov dl, [esi]
    test dl, dl
    jz .no
    cmp dl, 'a'
    jb .compare
    cmp dl, 'z'
    ja .compare
    sub dl, 32
.compare:
    cmp al, dl
    jne .no
    inc esi
    inc edi
    jmp .loop
.search_end:
    cmp byte [esi], 0
    jne .no
    mov eax, 1
    jmp .done
.no:
    xor eax, eax
.done:
    mov [esp + 28], eax
    popad
    ret

; Sucht einen Eintrag im FAT32-Verzeichnis. EAX = Startcluster.
fat_find_entry:
    pushad
    mov [find_cluster], eax
    xor eax, eax
    mov [fat_steps], eax
.cluster_loop:
    inc dword [fat_steps]
    mov eax, [fat_steps]
    cmp eax, [fat_cluster_count]
    ja .fail
    mov eax, [find_cluster]
    call fat_read_cluster
    test eax, eax
    jnz .fail
    xor ebx, ebx
    mov eax, [fat_spc]
    shl eax, 9
    mov [dir_bytes], eax
.entry_loop:
    cmp ebx, [dir_bytes]
    jae .next_cluster
    lea esi, [cluster_buffer + ebx]
    mov al, [esi]
    test al, al
    jz .fail
    cmp al, 0xE5
    je .next_entry
    mov al, [esi + 11]
    cmp al, 0x0F
    je .next_entry
    test al, 0x08
    jnz .next_entry
    call fat_name_match
    test eax, eax
    jz .next_entry
    movzx eax, word [esi + 20]
    shl eax, 16
    movzx edx, word [esi + 26]
    or eax, edx
    mov [found_cluster], eax
    mov eax, [esi + 28]
    mov [found_size], eax
    movzx eax, byte [esi + 11]
    mov [found_flags], eax
    xor eax, eax
    jmp .done
.next_entry:
    add ebx, 32
    jmp .entry_loop
.next_cluster:
    mov eax, [find_cluster]
    call fat_next_cluster
    cmp eax, 0x0FFFFFFF
    je .fail
    test eax, eax
    js .fail
    mov [find_cluster], eax
    jmp .cluster_loop
.fail:
    mov eax, -1
.done:
    mov [esp + 28], eax
    popad
    ret

; int fat_open(const char *path, FsFile *file)
fat_open:
    pushad
    mov esi, [esp + 36]
    mov [open_path_ptr], esi
    mov edi, [esp + 40]
    mov [open_file], edi
    mov eax, [volume + FsVolume.root_cluster]
    mov [open_cluster], eax
    lea edi, [component_buffer]
    call path_component
    mov [open_path_ptr], esi
    mov [open_more], eax
    test eax, eax
    js .fail
    test ecx, ecx
    jz .root
.next:
    mov eax, [open_cluster]
    call fat_find_entry
    test eax, eax
    jnz .fail
    cmp dword [open_more], 1
    je .more
    mov ebx, [open_file]
    mov dword [ebx + FsFile.type], FS_FAT32
    mov eax, [found_cluster]
    mov [ebx + FsFile.cluster], eax
    mov eax, [found_size]
    mov [ebx + FsFile.size], eax
    xor eax, eax
    jmp .done
.more:
    test byte [found_flags], 0x10
    jz .fail
    mov eax, [found_cluster]
    mov [open_cluster], eax
    mov esi, [open_path_ptr]
    lea edi, [component_buffer]
    call path_component
    mov [open_path_ptr], esi
    mov [open_more], eax
    test eax, eax
    js .fail
    test ecx, ecx
    jz .fail
    jmp .next
.root:
    mov ebx, [open_file]
    mov dword [ebx + FsFile.type], FS_FAT32
    mov eax, [volume + FsVolume.root_cluster]
    mov [ebx + FsFile.cluster], eax
    mov dword [ebx + FsFile.size], 0
    xor eax, eax
    jmp .done
.fail:
    mov eax, -1
.done:
    mov [esp + 28], eax
    popad
    ret

; int fs_open(const char *path, FsFile *file)
fs_open:
    cmp dword [volume + FsVolume.type], FS_ISO9660
    je iso_open
    cmp dword [volume + FsVolume.type], FS_FAT32
    je fat_open
    mov eax, -1
    ret

; int fs_read(FsFile *file, uint32 offset, void *dst, uint32 len)
fs_read:
    pushad
    mov ebx, [esp + 36]
    mov eax, [esp + 40]
    mov edx, [esp + 48]
    add eax, edx
    jc .fail
    cmp eax, [ebx + FsFile.size]
    ja .fail
    mov eax, [ebx + FsFile.type]
    cmp eax, FS_ISO9660
    je .iso
    cmp eax, FS_FAT32
    je .fat
    jmp .fail
.iso:
    mov eax, [ebx + FsFile.offset]
    add eax, [esp + 40]
    jc .fail
    push dword [esp + 48]
    push dword [esp + 48]
    push eax
    call read_bytes
    add esp, 12
    test eax, eax
    jnz .fail
    mov eax, [esp + 48]
    jmp .done
.fat:
    mov eax, [ebx + FsFile.cluster]
    mov [read_cluster], eax
    mov eax, [esp + 40]
    mov [read_offset], eax
    mov eax, [esp + 48]
    mov [read_left], eax
    mov edi, [esp + 44]
    mov [read_dst], edi
    mov dword [fat_steps], 0
.cluster_loop:
    cmp dword [read_left], 0
    je .fat_ok
    mov eax, [fat_spc]
    shl eax, 9
    mov [read_cluster_bytes], eax
.skip_loop:
    mov eax, [read_offset]
    cmp eax, [read_cluster_bytes]
    jb .copy_cluster
    sub eax, [read_cluster_bytes]
    mov [read_offset], eax
    inc dword [fat_steps]
    mov eax, [fat_steps]
    cmp eax, [fat_cluster_count]
    ja .fail
    mov eax, [read_cluster]
    call fat_next_cluster
    cmp eax, 0x0FFFFFFF
    je .fail
    test eax, eax
    js .fail
    mov [read_cluster], eax
    jmp .skip_loop
.copy_cluster:
    mov eax, [read_cluster]
    call fat_read_cluster
    test eax, eax
    jnz .fail
    mov esi, cluster_buffer
    add esi, [read_offset]
    mov ecx, [read_cluster_bytes]
    sub ecx, [read_offset]
    cmp ecx, [read_left]
    jbe .copy_size
    mov ecx, [read_left]
.copy_size:
    mov [read_chunk], ecx
    mov edi, [read_dst]
    rep movsb
    mov ecx, [read_chunk]
    add [read_dst], ecx
    sub [read_left], ecx
    cmp dword [read_left], 0
    je .fat_ok
    mov dword [read_offset], 0
    inc dword [fat_steps]
    mov eax, [fat_steps]
    cmp eax, [fat_cluster_count]
    ja .fail
    mov eax, [read_cluster]
    call fat_next_cluster
    cmp eax, 0x0FFFFFFF
    je .fail
    test eax, eax
    js .fail
    mov [read_cluster], eax
    jmp .cluster_loop
.fat_ok:
    mov eax, [esp + 48]
    jmp .done
.fail:
    mov eax, -1
.done:
    mov [esp + 28], eax
    popad
    ret

section .bss
alignb 16
blk_read_hook: resd 1
volume: resb FsVolume_size

sector_buffer: resb 4096
dir_buffer: resb 8192
cluster_buffer: resb MAX_CLUSTER_SIZE
component_buffer: resb 64
fat_name_buffer: resb 16

io_lba: resd 1
io_within: resd 1
io_dst: resd 1
io_left: resd 1
io_chunk: resd 1

find_dir_lba: resd 1
find_dir_size: resd 1
find_name: resd 1
find_pos: resd 1
record_pos: resd 1
record_left: resd 1
record_len: resd 1
found_lba: resd 1
found_size: resd 1
found_flags: resd 1
found_cluster: resd 1
open_file: resd 1
open_path_ptr: resd 1
open_lba: resd 1
open_size: resd 1
open_cluster: resd 1
open_more: resd 1

fat_bps: resd 1
fat_spc: resd 1
fat_reserved: resd 1
fat_count: resd 1
fat_size32: resd 1
fat_root_cluster: resd 1
fat_cluster_count: resd 1
fat_steps: resd 1
fat_cluster: resd 1
fat_entry_ptr: resd 1
dir_bytes: resd 1
find_cluster: resd 1

read_cluster: resd 1
read_offset: resd 1
read_left: resd 1
read_dst: resd 1
read_cluster_bytes: resd 1
read_chunk: resd 1
