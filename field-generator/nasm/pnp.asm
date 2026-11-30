; PCI Plug and Play in reinem x86-NASM.
; Findet Geraete, liest Klassen und BARs und ordnet Treiber-IDs zu.
; Keine Schreibbefehle auf Datentraeger.

BITS 32

PCI_CONFIG_ADDRESS   equ 0xCF8
PCI_CONFIG_DATA      equ 0xCFC
PNP_MAX_DEVICES      equ 64

PNP_DRIVER_NONE      equ 0
PNP_DRIVER_VGA       equ 1
PNP_DRIVER_ATA       equ 2
PNP_DRIVER_AHCI      equ 3
PNP_DRIVER_NVME      equ 4
PNP_DRIVER_VIRTIO    equ 5
PNP_DRIVER_HDA       equ 6
PNP_DRIVER_XHCI      equ 7
PNP_DRIVER_NET       equ 8
PNP_DRIVER_ATAPI     equ 9

struc PnpDevice
    .bus: resd 1
    .slot: resd 1
    .function: resd 1
    .vendor: resd 1
    .device_id: resd 1
    .class_code: resd 1
    .header_type: resd 1
    .command: resd 1
    .irq: resd 1
    .driver_id: resd 1
    .bar0: resd 1
    .bar1: resd 1
    .bar2: resd 1
    .bar3: resd 1
    .bar4: resd 1
    .bar5: resd 1
endstruc

section .text
global pnp_init
global pnp_count
global pnp_get_device
global pnp_find_driver
global pnp_find_class
global pnp_enable_device

; uint32 pci_config_read32(uint32 bus, uint32 slot, uint32 function, uint32 offset)
pci_config_read32:
    pushad
    mov eax, [esp + 36]
    and eax, 0xFF
    shl eax, 16
    mov edx, [esp + 40]
    and edx, 0x1F
    shl edx, 11
    or eax, edx
    mov edx, [esp + 44]
    and edx, 0x07
    shl edx, 8
    or eax, edx
    mov edx, [esp + 48]
    and edx, 0xFC
    or eax, edx
    or eax, 0x80000000
    mov dx, PCI_CONFIG_ADDRESS
    out dx, eax
    mov dx, PCI_CONFIG_DATA
    in eax, dx
    mov [esp + 28], eax
    popad
    ret

; void pci_config_write32(uint32 bus, uint32 slot, uint32 function,
;                         uint32 offset, uint32 value)
pci_config_write32:
    pushad
    mov eax, [esp + 36]
    and eax, 0xFF
    shl eax, 16
    mov edx, [esp + 40]
    and edx, 0x1F
    shl edx, 11
    or eax, edx
    mov edx, [esp + 44]
    and edx, 0x07
    shl edx, 8
    or eax, edx
    mov edx, [esp + 48]
    and edx, 0xFC
    or eax, edx
    or eax, 0x80000000
    mov dx, PCI_CONFIG_ADDRESS
    out dx, eax
    mov eax, [esp + 52]
    mov dx, PCI_CONFIG_DATA
    out dx, eax
    popad
    ret

; EAX = base class, EDX = subclass, ECX = prog IF,
; EBX = vendor, ESI = device ID. EAX = driver ID.
classify_driver:
    cmp eax, 0x03
    jne .storage
    mov eax, PNP_DRIVER_VGA
    ret
.storage:
    cmp eax, 0x01
    jne .virtio
    cmp edx, 0x01
    je .ata
    cmp edx, 0x02
    je .atapi
    cmp edx, 0x06
    je .ahci
    cmp edx, 0x08
    je .nvme
    xor eax, eax
    ret
.ata:
    mov eax, PNP_DRIVER_ATA
    ret
.atapi:
    mov eax, PNP_DRIVER_ATAPI
    ret
.ahci:
    mov eax, PNP_DRIVER_AHCI
    ret
.nvme:
    mov eax, PNP_DRIVER_NVME
    ret
.virtio:
    cmp ebx, 0x1AF4
    jne .audio
    cmp esi, 0x1001
    je .virtio_block
    cmp esi, 0x1042
    je .virtio_block
    xor eax, eax
    ret
.virtio_block:
    mov eax, PNP_DRIVER_VIRTIO
    ret
.audio:
    cmp eax, 0x04
    jne .usb
    cmp edx, 0x03
    je .hda
    xor eax, eax
    ret
.hda:
    mov eax, PNP_DRIVER_HDA
    ret
.usb:
    cmp eax, 0x0C
    jne .network
    cmp edx, 0x03
    je .xhci
    xor eax, eax
    ret
.xhci:
    mov eax, PNP_DRIVER_XHCI
    ret
.network:
    cmp eax, 0x02
    jne .none
    mov eax, PNP_DRIVER_NET
    ret
.none:
    xor eax, eax
    ret

; int pnp_init(void)
pnp_init:
    pushad
    mov dword [pnp_device_count], 0
    cld
    mov edi, pnp_devices
    mov ecx, (PNP_MAX_DEVICES * PnpDevice_size) / 4
    xor eax, eax
    rep stosd

    xor ebp, ebp
.bus_loop:
    cmp ebp, 256
    jae .done
    xor ebx, ebx
.slot_loop:
    cmp ebx, 32
    jae .next_bus
    xor esi, esi
    push ebp
    push ebx
    push esi
    push dword 0
    call pci_config_read32
    add esp, 16
    cmp eax, 0xFFFFFFFF
    je .next_slot
    mov [scan_vendor], eax

    push ebp
    push ebx
    push esi
    push dword 0x0C
    call pci_config_read32
    add esp, 16
    mov [scan_header], eax
    mov edi, [scan_header]
    shr edi, 16
    and edi, 0xFF
    test edi, 0x80
    jz .one_function
    mov dword [scan_functions], 8
    jmp .function_loop
.one_function:
    mov dword [scan_functions], 1
.function_loop:
    mov eax, [scan_functions]
    cmp esi, eax
    jae .next_slot
    cmp dword [pnp_device_count], PNP_MAX_DEVICES
    jae .done

    push ebp
    push ebx
    push esi
    push dword 0
    call pci_config_read32
    add esp, 16
    mov [scan_vendor], eax
    cmp eax, 0xFFFFFFFF
    je .next_function
    mov edx, eax
    shr edx, 16
    mov [scan_device_id], edx

    push ebp
    push ebx
    push esi
    push dword 0x08
    call pci_config_read32
    add esp, 16
    mov [scan_class], eax
    and dword [scan_class], 0xFFFFFF

    push ebp
    push ebx
    push esi
    push dword 0x04
    call pci_config_read32
    add esp, 16
    mov [scan_command], eax

    push ebp
    push ebx
    push esi
    push dword 0x3C
    call pci_config_read32
    add esp, 16
    mov [scan_irq], eax
    and dword [scan_irq], 0xFF

    mov eax, [scan_class]
    shr eax, 16
    mov edx, [scan_class]
    shr edx, 8
    and edx, 0xFF
    mov ecx, [scan_class]
    and ecx, 0xFF
    push ebx
    push esi
    mov ebx, [scan_vendor]
    and ebx, 0xFFFF
    mov esi, [scan_device_id]
    call classify_driver
    mov [scan_driver], eax
    pop esi
    pop ebx

    mov eax, [pnp_device_count]
    imul eax, PnpDevice_size
    mov edi, pnp_devices
    add edi, eax
    mov eax, ebp
    mov [edi + PnpDevice.bus], eax
    mov eax, ebx
    mov [edi + PnpDevice.slot], eax
    mov eax, esi
    mov [edi + PnpDevice.function], eax
    mov eax, [scan_vendor]
    and eax, 0xFFFF
    mov [edi + PnpDevice.vendor], eax
    mov eax, [scan_device_id]
    mov [edi + PnpDevice.device_id], eax
    mov eax, [scan_class]
    mov [edi + PnpDevice.class_code], eax
    mov eax, [scan_header]
    mov [edi + PnpDevice.header_type], eax
    mov eax, [scan_command]
    mov [edi + PnpDevice.command], eax
    mov eax, [scan_irq]
    mov [edi + PnpDevice.irq], eax
    mov eax, [scan_driver]
    mov [edi + PnpDevice.driver_id], eax

    xor ecx, ecx
.bar_loop:
    cmp ecx, 6
    jae .stored
    mov eax, ecx
    shl eax, 2
    add eax, 0x10
    push ebp
    push ebx
    push esi
    push eax
    call pci_config_read32
    add esp, 16
    mov [edi + PnpDevice.bar0 + ecx * 4], eax
    inc ecx
    jmp .bar_loop
.stored:
    inc dword [pnp_device_count]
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
    mov eax, [pnp_device_count]
    mov [esp + 28], eax
    popad
    ret

; int pnp_count(void)
pnp_count:
    mov eax, [pnp_device_count]
    ret

; int pnp_get_device(uint32 index, PnpDevice *out)
pnp_get_device:
    pushad
    mov eax, [esp + 36]
    cmp eax, [pnp_device_count]
    jae .fail
    imul eax, PnpDevice_size
    mov esi, pnp_devices
    add esi, eax
    mov edi, [esp + 40]
    mov ecx, PnpDevice_size / 4
    rep movsd
    xor eax, eax
    jmp .done
.fail:
    mov eax, -1
.done:
    mov [esp + 28], eax
    popad
    ret

; int pnp_find_driver(uint32 driver_id)
pnp_find_driver:
    pushad
    mov eax, [esp + 36]
    mov [find_driver_id], eax
    xor ecx, ecx
.loop:
    cmp ecx, [pnp_device_count]
    jae .not_found
    imul eax, ecx, PnpDevice_size
    mov edx, [pnp_devices + eax + PnpDevice.driver_id]
    cmp edx, [find_driver_id]
    je .found
    inc ecx
    jmp .loop
.found:
    mov eax, ecx
    jmp .done
.not_found:
    mov eax, -1
.done:
    mov [esp + 28], eax
    popad
    ret

; int pnp_find_class(uint32 base_class, uint32 subclass)
pnp_find_class:
    pushad
    mov eax, [esp + 36]
    shl eax, 16
    mov [find_class], eax
    mov eax, [esp + 40]
    shl eax, 8
    or [find_class], eax
    xor ecx, ecx
.loop:
    cmp ecx, [pnp_device_count]
    jae .not_found
    imul eax, ecx, PnpDevice_size
    mov edx, [pnp_devices + eax + PnpDevice.class_code]
    and edx, 0xFFFF00
    cmp edx, [find_class]
    je .found
    inc ecx
    jmp .loop
.found:
    mov eax, ecx
    jmp .done
.not_found:
    mov eax, -1
.done:
    mov [esp + 28], eax
    popad
    ret

; int pnp_enable_device(uint32 index)
pnp_enable_device:
    pushad
    mov eax, [esp + 36]
    cmp eax, [pnp_device_count]
    jae .fail
    imul eax, PnpDevice_size
    lea edi, [pnp_devices + eax]
    mov ebx, [edi + PnpDevice.bus]
    mov ecx, [edi + PnpDevice.slot]
    mov esi, [edi + PnpDevice.function]
    mov eax, [edi + PnpDevice.command]
    or eax, 0x07
    push eax
    push dword 0x04
    push esi
    push ecx
    push ebx
    call pci_config_write32
    add esp, 20
    xor eax, eax
    jmp .done
.fail:
    mov eax, -1
.done:
    mov [esp + 28], eax
    popad
    ret

section .bss
alignb 16
pnp_devices: resb PNP_MAX_DEVICES * PnpDevice_size
pnp_device_count: resd 1
scan_vendor: resd 1
scan_device_id: resd 1
scan_header: resd 1
scan_class: resd 1
scan_command: resd 1
scan_irq: resd 1
scan_driver: resd 1
scan_functions: resd 1
find_driver_id: resd 1
find_class: resd 1
