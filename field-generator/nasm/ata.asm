; Schreibgeschuetzter ATA-PIO-Treiber in reinem x86-NASM.
; PCI-Erkennung kommt ausschliesslich aus pnp.asm.
; Datentraegerbefehle: nur ATA IDENTIFY (0xEC) und READ SECTORS (0x20).
; Keine DMA, keine IRQs und keine Schreibbefehle auf Sektoren.
;
; cdecl-API (32 Bit):
;   int ata_init(void)
;   int ata_device_count(void)
;   int ata_read(uint32 lba, uint32 count, void *dst)
;
; ata_read verwendet das erste erkannte ATA-Geraet.
; count ist 1..256. dst braucht Platz fuer count * 512 Bytes.
; LBA und Kapazitaet sind auf LBA28 begrenzt.
; Jede Warteschleife hoert nach ATA_POLL_LIMIT Status-Lesungen auf.
; Rueckgabe: 0 bei Erfolg, sonst eine negative ATA_ERR_*-Zahl.
; Der Treiber ist fuer den Boot-Kontext gedacht und nicht wiedereintrittsfaehig.

BITS 32

PNP_DRIVER_ATA          equ 2
PNP_DEVICE_SIZE         equ 0x40
PNP_DEVICE_BUS          equ 0x00
PNP_DEVICE_SLOT         equ 0x04
PNP_DEVICE_FUNCTION     equ 0x08
PNP_DEVICE_COMMAND      equ 0x1C
PNP_DEVICE_DRIVER_ID    equ 0x24
PNP_DEVICE_CLASS_CODE   equ 0x14
PNP_DEVICE_BAR0         equ 0x28
PNP_DEVICE_BAR1         equ 0x2C
PNP_DEVICE_BAR2         equ 0x30
PNP_DEVICE_BAR3         equ 0x34

ATA_MAX_CHANNELS        equ 4
ATA_MAX_DEVICES         equ 8
ATA_POLL_LIMIT          equ 0x01000000

ATA_OK                  equ 0
ATA_ERR_NO_DEVICE       equ -1
ATA_ERR_INVALID         equ -2
ATA_ERR_RANGE           equ -3
ATA_ERR_TIMEOUT         equ -4
ATA_ERR_STATUS          equ -5
ATA_ERR_UNSUPPORTED     equ -6

ATA_READ_SECTORS        equ 0x20
ATA_IDENTIFY            equ 0xEC
ATA_FLAG_LBA            equ 1

struc AtaChannel
    .io_base: resd 1
    .control_base: resd 1
endstruc

struc AtaDevice
    .io_base: resd 1
    .control_base: resd 1
    .drive: resd 1
    .flags: resd 1
    .sectors: resd 1
    .model: resb 40
endstruc

extern pnp_init
extern pnp_find_driver
extern pnp_get_device
extern pci_config_read32
extern pci_config_write32

section .text
global ata_init
global ata_device_count
global ata_read

; int ata_init(void)
ata_init:
    pushad
    cld

    xor eax, eax
    mov edi, ata_state_begin
    mov ecx, ata_state_end - ata_state_begin
    rep stosb

    call pnp_init
    cmp eax, -1
    je .fail
    mov [ata_pnp_total], eax

    push dword PNP_DRIVER_ATA
    call pnp_find_driver
    add esp, 4
    cmp eax, -1
    je .fallback
    mov [ata_scan_index], eax

.scan:
    mov eax, [ata_scan_index]
    cmp eax, [ata_pnp_total]
    jae .empty

    push dword pnp_scratch
    push eax
    call pnp_get_device
    add esp, 8
    test eax, eax
    jnz .next

    cmp dword [pnp_scratch + PNP_DEVICE_DRIVER_ID], PNP_DRIVER_ATA
    jne .next

    call ata_enable_io_only
    call ata_parse_controller

.next:
    inc dword [ata_scan_index]
    jmp .scan

.fallback:
    call ata_scan_pci
.empty:
    mov eax, [ata_device_total]
    jmp .done
.fail:
    mov eax, ATA_ERR_NO_DEVICE
.done:
    mov [esp + 28], eax
    popad
    ret

; Aktiviert nur PCI-I/O und die Interrupt-Sperre. Bus Master bleibt aus.
ata_enable_io_only:
    pushad
    mov eax, [pnp_scratch + PNP_DEVICE_COMMAND]
    and eax, 0xFFFFFFFB
    or eax, 0x0401
    push eax
    push dword 4
    push dword [pnp_scratch + PNP_DEVICE_FUNCTION]
    push dword [pnp_scratch + PNP_DEVICE_SLOT]
    push dword [pnp_scratch + PNP_DEVICE_BUS]
    call pci_config_write32
    add esp, 20
    popad
    ret

; Ruefall fuer den vorhandenen PnP-Code: Seine internen PCI-Aufrufe
; haben die Argumente in der falschen Reihenfolge, und die Klassensuche liest
; das falsche Byte. pnp.asm bleibt unveraendert. Dieser Scan benutzt nur dessen
; externe PCI-Funktionen und dieselbe Klasse
; 01:01 (PNP_DRIVER_ATA = 2). Der normale PnP-Weg oben bleibt erhalten.
ata_scan_pci:
    pushad
    xor ebp, ebp
.bus_loop:
    cmp ebp, 256
    jae .done
    xor ebx, ebx
.slot_loop:
    cmp ebx, 32
    jae .next_bus
    xor esi, esi
.function_loop:
    cmp esi, 8
    jae .next_slot
    cmp dword [ata_channel_count], ATA_MAX_CHANNELS
    jae .done

    push dword 0
    push esi
    push ebx
    push ebp
    call pci_config_read32
    add esp, 16
    cmp eax, 0xFFFFFFFF
    je .next_function

    push dword 8
    push esi
    push ebx
    push ebp
    call pci_config_read32
    add esp, 16
    mov [pnp_scratch + PNP_DEVICE_CLASS_CODE], eax
    mov edx, eax
    shr edx, 24
    and edx, 0xFF
    cmp edx, 1
    jne .next_function
    mov edx, eax
    shr edx, 16
    and edx, 0xFF
    cmp edx, 1
    jne .next_function

    push dword 4
    push esi
    push ebx
    push ebp
    call pci_config_read32
    add esp, 16
    and eax, 0xFFFFFFFB
    or eax, 0x0401
    push eax
    push dword 4
    push esi
    push ebx
    push ebp
    call pci_config_write32
    add esp, 20

    mov dword [pnp_scratch + PNP_DEVICE_DRIVER_ID], PNP_DRIVER_ATA
    mov edi, pnp_scratch
    xor ecx, ecx
.bar_loop:
    cmp ecx, 4
    jae .probe
    mov eax, ecx
    shl eax, 2
    add eax, 0x10
    push eax
    push esi
    push ebx
    push ebp
    call pci_config_read32
    add esp, 16
    mov [edi + PNP_DEVICE_BAR0 + ecx * 4], eax
    inc ecx
    jmp .bar_loop
.probe:
    call ata_parse_controller

.next_function:
    inc esi
    jmp .function_loop
.next_slot:
    inc ebx
    jmp .slot_loop
.next_bus:
    inc ebp
    jmp .bus_loop
.done:
    popad
    ret

; int ata_device_count(void)
ata_device_count:
    mov eax, [ata_device_total]
    ret

; Liest die beiden moeglichen Kanaele eines PCI-IDE-Controllers.
; PnpDevice kommt von pnp_get_device oder vom PCI-Ruefall in pnp_scratch.
; Die Offsets sind das ABI der vorhandenen PnpDevice-Struktur.
ata_parse_controller:
    pushad

    mov eax, [pnp_scratch + PNP_DEVICE_BAR0]
    mov edx, 0x1F0
    call ata_command_base
    jc .secondary
    mov ebx, eax

    mov eax, [pnp_scratch + PNP_DEVICE_BAR1]
    mov edx, 0x3F6
    call ata_control_base
    jc .secondary
    mov edx, eax
    mov eax, ebx
    call ata_probe_channel

.secondary:
    mov eax, [pnp_scratch + PNP_DEVICE_BAR2]
    mov edx, 0x170
    call ata_command_base
    jc .done
    mov ebx, eax

    mov eax, [pnp_scratch + PNP_DEVICE_BAR3]
    mov edx, 0x376
    call ata_control_base
    jc .done
    mov edx, eax
    mov eax, ebx
    call ata_probe_channel

.done:
    popad
    ret

; EAX = PCI-BAR, EDX = Legacy-Ersatz. EAX = echter I/O-Port.
ata_command_base:
    test eax, eax
    jz .fallback
    test al, 1
    jz .bad
    and eax, 0xFFFFFFFC
    jz .fallback
    cmp eax, 0xFFF8
    ja .bad
    clc
    ret
.fallback:
    mov eax, edx
    clc
    ret
.bad:
    stc
    ret

; EAX = PCI-BAR, EDX = Legacy-Ersatz. EAX = Device-Control-Port.
ata_control_base:
    test eax, eax
    jz .fallback
    test al, 1
    jz .bad
    and eax, 0xFFFFFFFC
    jz .fallback
    add eax, 2
    cmp eax, 0xFFFF
    ja .bad
    clc
    ret
.fallback:
    mov eax, edx
    clc
    ret
.bad:
    stc
    ret

; EAX = Command-Basis, EDX = Control-Basis.
ata_probe_channel:
    pushad
    mov [probe_io_base], eax
    mov [probe_control_base], edx

    cmp dword [ata_channel_count], ATA_MAX_CHANNELS
    jae .done

    mov ecx, [ata_channel_count]
    mov edi, ata_channels
    imul edi, edi, AtaChannel_size
.check_duplicate:
    test ecx, ecx
    jz .add_channel
    sub edi, AtaChannel_size
    cmp eax, [edi + AtaChannel.io_base]
    jne .check_next
    cmp edx, [edi + AtaChannel.control_base]
    je .done
.check_next:
    dec ecx
    jmp .check_duplicate

.add_channel:
    mov eax, [ata_channel_count]
    imul eax, eax, AtaChannel_size
    mov edi, ata_channels
    add edi, eax
    mov eax, [probe_io_base]
    mov [edi + AtaChannel.io_base], eax
    mov eax, [probe_control_base]
    mov [edi + AtaChannel.control_base], eax
    inc dword [ata_channel_count]
    mov eax, [ata_channel_count]
    dec eax
    mov [probe_channel_index], eax

    ; nIEN setzen: Der Kanal darf keine IRQs ausloesen.
    mov dx, word [probe_control_base]
    mov al, 0x02
    out dx, al

    xor ebp, ebp
.drive_loop:
    cmp dword [ata_device_total], ATA_MAX_DEVICES
    jae .done
    mov [probe_drive], ebp
    call ata_identify_one
    test eax, eax
    jnz .next_drive
    inc dword [ata_device_total]
.next_drive:
    inc ebp
    cmp ebp, 2
    jb .drive_loop

.done:
    popad
    ret

; Fuer den aktuellen Kanal und probe_drive IDENTIFY ausfuehren.
ata_identify_one:
    pushad
    mov eax, [probe_channel_index]
    imul eax, eax, AtaChannel_size
    mov edx, ata_channels
    add edx, eax
    mov eax, [edx + AtaChannel.io_base]
    mov [identify_io_base], eax
    mov eax, [edx + AtaChannel.control_base]
    mov [identify_control_base], eax

    mov eax, [identify_io_base]
    add eax, 6
    mov dx, ax
    movzx eax, byte [probe_drive]
    shl eax, 4
    or al, 0xA0
    out dx, al

    mov dx, word [identify_control_base]
    in al, dx
    in al, dx
    in al, dx
    in al, dx

    mov dx, word [identify_io_base]
    xor al, al
    out dx, al
    inc dx
    out dx, al
    inc dx
    mov al, 1
    out dx, al
    inc dx
    out dx, al
    inc dx
    out dx, al
    inc dx
    out dx, al
    inc dx
    inc dx
    mov al, ATA_IDENTIFY
    out dx, al

    mov ecx, ATA_POLL_LIMIT
.poll:
    mov dx, word [identify_io_base]
    add dx, 7
    in al, dx
    test al, 0x80
    jnz .poll_next
    test al, 0x01
    jnz .absent
    cmp al, 0
    je .absent
    cmp al, 0xFF
    je .absent
    test al, 0x08
    jz .poll_next

    mov dx, word [identify_io_base]
    add dx, 4
    in al, dx
    cmp al, 0x14
    je .absent
    inc dx
    in al, dx
    cmp al, 0xEB
    je .absent

    mov dx, word [identify_io_base]
    mov edi, identify_buffer
    mov ecx, 256
    cld
    rep insw

    mov eax, [ata_device_total]
    imul eax, eax, AtaDevice_size
    mov edi, ata_devices
    add edi, eax
    mov eax, [identify_io_base]
    mov [edi + AtaDevice.io_base], eax
    mov eax, [identify_control_base]
    mov [edi + AtaDevice.control_base], eax
    movzx eax, byte [probe_drive]
    mov [edi + AtaDevice.drive], eax

    xor eax, eax
    test word [identify_buffer + 49 * 2], 0x0200
    jz .store_device
    mov eax, ATA_FLAG_LBA
.store_device:
    mov [edi + AtaDevice.flags], eax

    movzx eax, word [identify_buffer + 60 * 2]
    movzx edx, word [identify_buffer + 61 * 2]
    shl edx, 16
    or eax, edx
    mov [edi + AtaDevice.sectors], eax

    mov esi, identify_buffer + 27 * 2
    lea edi, [edi + AtaDevice.model]
    mov ecx, 20
.model_loop:
    mov ax, [esi]
    xchg al, ah
    stosw
    add esi, 2
    dec ecx
    jnz .model_loop

    xor eax, eax
    jmp .done

.poll_next:
    dec ecx
    jnz .poll
.absent:
    mov eax, ATA_ERR_NO_DEVICE
.done:
    mov [esp + 28], eax
    popad
    ret

; int ata_read(uint32 lba, uint32 count, void *dst)
ata_read:
    pushad
    cld
    cmp dword [ata_device_total], 0
    je .no_device

    mov esi, ata_devices
    mov eax, [esp + 44]
    test eax, eax
    jz .invalid

    mov ebx, [esp + 36]
    mov ecx, [esp + 40]
    test ecx, ecx
    jz .invalid
    cmp ecx, 256
    ja .invalid

    test byte [esi + AtaDevice.flags], ATA_FLAG_LBA
    jz .unsupported
    cmp ebx, [esi + AtaDevice.sectors]
    jae .range
    mov eax, [esi + AtaDevice.sectors]
    sub eax, ebx
    cmp ecx, eax
    ja .range

    mov eax, [esi + AtaDevice.io_base]
    add eax, 6
    mov dx, ax
    movzx eax, byte [esi + AtaDevice.drive]
    shl eax, 4
    or al, 0xE0
    out dx, al

    mov dx, word [esi + AtaDevice.control_base]
    in al, dx
    in al, dx
    in al, dx
    in al, dx

    call ata_wait_ready
    test eax, eax
    jnz .done

    mov dx, word [esi + AtaDevice.io_base]
    add dx, 2
    mov al, cl
    out dx, al
    inc dx
    mov al, bl
    out dx, al
    inc dx
    mov eax, ebx
    shr eax, 8
    out dx, al
    inc dx
    mov eax, ebx
    shr eax, 16
    out dx, al
    inc dx
    mov eax, ebx
    shr eax, 24
    and al, 0x0F
    movzx edx, byte [esi + AtaDevice.drive]
    shl edx, 4
    or al, dl
    or al, 0xE0
    mov dx, word [esi + AtaDevice.io_base]
    add dx, 6
    out dx, al
    add dx, 1
    mov al, ATA_READ_SECTORS
    out dx, al

    mov [read_remaining], ecx
    mov edi, [esp + 44]
    mov [read_dst], edi
.sector_loop:
    call ata_wait_drq
    test eax, eax
    jnz .done

    mov dx, word [esi + AtaDevice.io_base]
    mov edi, [read_dst]
    mov ecx, 256
    rep insw
    add dword [read_dst], 512
    dec dword [read_remaining]
    jnz .sector_loop

    xor eax, eax
    jmp .done

.no_device:
    mov eax, ATA_ERR_NO_DEVICE
    jmp .done
.invalid:
    mov eax, ATA_ERR_INVALID
    jmp .done
.range:
    mov eax, ATA_ERR_RANGE
    jmp .done
.unsupported:
    mov eax, ATA_ERR_UNSUPPORTED
.done:
    mov [esp + 28], eax
    popad
    ret

; ESI zeigt auf das erste AtaDevice. Wartet auf !BSY und DRDY.
ata_wait_ready:
    pushad
    mov ecx, ATA_POLL_LIMIT
.loop:
    mov dx, word [esi + AtaDevice.io_base]
    add dx, 7
    in al, dx
    cmp al, 0
    je .no_device
    cmp al, 0xFF
    je .no_device
    test al, 0x80
    jnz .next
    test al, 0x01
    jnz .status
    test al, 0x40
    jz .next
    xor eax, eax
    jmp .done
.next:
    dec ecx
    jnz .loop
    mov eax, ATA_ERR_TIMEOUT
    jmp .done
.no_device:
    mov eax, ATA_ERR_NO_DEVICE
    jmp .done
.status:
    mov eax, ATA_ERR_STATUS
.done:
    mov [esp + 28], eax
    popad
    ret

; ESI zeigt auf das erste AtaDevice. Wartet auf einen PIO-Datenblock.
ata_wait_drq:
    pushad
    mov ecx, ATA_POLL_LIMIT
.loop:
    mov dx, word [esi + AtaDevice.io_base]
    add dx, 7
    in al, dx
    cmp al, 0
    je .no_device
    cmp al, 0xFF
    je .no_device
    test al, 0x80
    jnz .next
    test al, 0x01
    jnz .status
    test al, 0x08
    jz .next
    xor eax, eax
    jmp .done
.next:
    dec ecx
    jnz .loop
    mov eax, ATA_ERR_TIMEOUT
    jmp .done
.no_device:
    mov eax, ATA_ERR_NO_DEVICE
    jmp .done
.status:
    mov eax, ATA_ERR_STATUS
.done:
    mov [esp + 28], eax
    popad
    ret

section .bss
alignb 16
pnp_scratch: resb PNP_DEVICE_SIZE

ata_state_begin:
ata_channel_count: resd 1
ata_device_total: resd 1
ata_pnp_total: resd 1
ata_scan_index: resd 1
ata_channels: resb ATA_MAX_CHANNELS * AtaChannel_size
ata_devices: resb ATA_MAX_DEVICES * AtaDevice_size
identify_buffer: resb 512
probe_io_base: resd 1
probe_control_base: resd 1
probe_channel_index: resd 1
probe_drive: resd 1
identify_io_base: resd 1
identify_control_base: resd 1
read_remaining: resd 1
read_dst: resd 1
ata_state_end:
