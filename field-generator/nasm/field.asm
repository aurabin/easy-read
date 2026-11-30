; Der leise Garten - ein Feldgenerator in reinem x86-NASM.
; Multiboot 1, 32 Bit Protected Mode, VBE-Framebuffer, x87-Mathematik.
; Kein C, keine Laufzeit-Bibliothek, keine externen Daten.

BITS 32

MULTIBOOT_MAGIC       equ 0x1BADB002
MULTIBOOT_FLAGS       equ 0x00000007
MULTIBOOT_CHECKSUM    equ -(MULTIBOOT_MAGIC + MULTIBOOT_FLAGS)

COM1                 equ 0x3F8
PS2_STATUS           equ 0x64
PS2_DATA             equ 0x60
PIC1_COMMAND         equ 0x20
PIC1_DATA            equ 0x21
PIT_COMMAND          equ 0x43
PIT_CHANNEL0         equ 0x40
IRQ0_VECTOR          equ 0x20

FB_ADDR_OFFSET       equ 88
FB_PITCH_OFFSET      equ 96
FB_WIDTH_OFFSET      equ 100
FB_HEIGHT_OFFSET     equ 104
FB_BPP_OFFSET        equ 108
FB_TYPE_OFFSET      equ 109
MB_INFO_FRAMEBUFFER   equ 0x00001000

REAL_MODE_ADDR       equ 0x7000
REAL_MODE_STACK      equ 0x6000
VBE_RESULT_ADDR      equ 0x7100
VBE_MODE_ADDR        equ 0x7200
REAL_RETURN_ADDR     equ 0x7300
PROTECTED_TO_REAL_ADDR equ 0x7400
VBE_MODE_640_480_32  equ 0x0142

SEL_CODE32          equ 0x08
SEL_DATA32          equ 0x10
SEL_CODE16          equ 0x18
SEL_DATA16          equ 0x20

MAX_PARTICLES        equ 128
PARTICLE_SIZE        equ 24
LINE_MAX_STEPS       equ 2048

extern pnp_init
extern pnp_find_driver

COLOR_BG             equ 0x00070B14
COLOR_INK            equ 0x00EAF2FF
COLOR_MUTED          equ 0x009FB3D1
COLOR_SKY            equ 0x006FD3FF
COLOR_VIOLET         equ 0x007A20D0
COLOR_RED            equ 0x00E8382F
COLOR_YELLOW         equ 0x00F2D000
COLOR_GREEN          equ 0x003FA04A

struc Particle
    .x: resd 1
    .y: resd 1
    .px: resd 1
    .py: resd 1
    .speed: resd 1
    .speed_int: resd 1
endstruc

section .multiboot
align 4
mb_header:
    dd MULTIBOOT_MAGIC
    dd MULTIBOOT_FLAGS
    dd MULTIBOOT_CHECKSUM
    dd 0
    dd 0
    dd 0
    dd 0
    dd 0
    dd 0
    dd 640
    dd 480
    dd 32

section .text
global _start

_start:
    cli
    cld
    lgdt [fallback_gdt_pointer]
    jmp SEL_CODE32:.own_gdt
.own_gdt:
    mov ax, SEL_DATA32
    mov ds, ax
    mov es, ax
    mov fs, ax
    mov gs, ax
    mov ss, ax
    mov edi, bss_start
    mov ecx, bss_end - bss_start
    xor eax, eax
    rep stosb
    mov [mb_info], ebx
    mov esp, stack_top
    fninit
    mov dword [field_type], 0
    mov dword [node_x], 320
    mov dword [node_y], 240
    mov dword [strength], 0x3F800000
    call serial_init
    call pnp_report
    call framebuffer_init
    call interrupt_init
    call reset_particles
    call draw_scene
    mov esi, msg_ready
    call serial_print
    sti

.wait_for_tick:
    hlt
    mov eax, [ticks]
    cmp eax, [last_tick]
    je .wait_for_tick
    mov [last_tick], eax

    call poll_ps2
    call poll_serial

    call draw_scene
    cmp byte [paused], 0
    jne .wait_for_tick
    fild dword [ticks]
    fmul dword [tick_scale]
    fstp dword [time]
    fild dword [ticks]
    fmul dword [time_011]
    fstp dword [time_11]
    fild dword [ticks]
    fmul dword [time_007]
    fstp dword [time_07]
    fild dword [ticks]
    fmul dword [time_009]
    fstp dword [time_09]
    call update_particles
    jmp .wait_for_tick

pnp_report:
    call pnp_init
    test eax, eax
    jz .empty
    mov esi, msg_pnp_ok
    call serial_print
    push dword 1
    call pnp_find_driver
    add esp, 4
    cmp eax, -1
    je .ata
    mov esi, msg_pnp_vga
    call serial_print
.ata:
    push dword 2
    call pnp_find_driver
    add esp, 4
    cmp eax, -1
    je .ahci
    mov esi, msg_pnp_ata
    call serial_print
.ahci:
    push dword 3
    call pnp_find_driver
    add esp, 4
    cmp eax, -1
    je .nvme
    mov esi, msg_pnp_ahci
    call serial_print
.nvme:
    push dword 4
    call pnp_find_driver
    add esp, 4
    cmp eax, -1
    je .virtio
    mov esi, msg_pnp_nvme
    call serial_print
.virtio:
    push dword 5
    call pnp_find_driver
    add esp, 4
    cmp eax, -1
    je .done
    mov esi, msg_pnp_virtio
    call serial_print
    ret
.empty:
    mov esi, msg_pnp_empty
    call serial_print
.done:
    ret

framebuffer_init:
    mov ebx, [mb_info]
    test ebx, ebx
    jz .bios
    test dword [ebx], MB_INFO_FRAMEBUFFER
    jz .bios
    cmp dword [ebx + FB_ADDR_OFFSET + 4], 0
    jne .bios
    mov edx, [ebx + FB_ADDR_OFFSET]
    test edx, edx
    jz .bios
    mov eax, [ebx + FB_PITCH_OFFSET]
    test eax, eax
    jz .bios
    cmp eax, 640 * 4
    jb .bios
    cmp eax, 16384
    ja .bios
    mov ecx, [ebx + FB_WIDTH_OFFSET]
    cmp ecx, 640
    jb .bios
    mov esi, [ebx + FB_HEIGHT_OFFSET]
    cmp esi, 480
    jb .bios
    cmp byte [ebx + FB_BPP_OFFSET], 32
    jne .bios
    cmp byte [ebx + FB_TYPE_OFFSET], 1
    jne .bios
    mov [fb_addr], edx
    mov [fb_pitch], eax
    mov [fb_width], ecx
    mov [fb_height], esi
    ret
.bios:
    call framebuffer_set_vbe
    test eax, eax
    jz .fail
    ret
.fail:
    mov esi, msg_no_fb
    call serial_print
.hang:
    cli
    hlt
    jmp .hang

; Ruft VBE im Real-Modus, wenn GRUB keine Framebuffer-Info liefert.
framebuffer_set_vbe:
    pushad
    mov [fallback_esp], esp
    cli
    cld
    lgdt [fallback_gdt_pointer]
    jmp SEL_CODE32:.own_gdt
.own_gdt:
    mov ax, SEL_DATA32
    mov ds, ax
    mov es, ax
    mov fs, ax
    mov gs, ax
    mov ss, ax

    mov esi, real_mode_entry
    mov edi, REAL_MODE_ADDR
    mov ecx, real_mode_end - real_mode_entry
    rep movsb
    mov esi, protected_return_stub
    mov edi, REAL_RETURN_ADDR
    mov ecx, protected_return_stub_end - protected_return_stub
    rep movsb
    mov esi, protected_to_real
    mov edi, PROTECTED_TO_REAL_ADDR
    mov ecx, protected_to_real_end - protected_to_real
    rep movsb

    mov edi, VBE_RESULT_ADDR
    xor eax, eax
    mov ecx, 8
    rep stosd
    mov edi, VBE_RESULT_ADDR + 16
    mov ax, 0x03FF
    stosw
    xor eax, eax
    stosd
    jmp SEL_CODE16:PROTECTED_TO_REAL_ADDR

bits 16
protected_to_real:
    mov ax, SEL_DATA16
    mov ds, ax
    mov es, ax
    mov fs, ax
    mov gs, ax
    mov ss, ax
    mov sp, REAL_MODE_STACK
    mov eax, cr0
    and eax, 0xFFFFFFFE
    mov cr0, eax
    jmp 0x0000:REAL_MODE_ADDR
protected_to_real_end:

bits 32
protected_resume:
    mov ax, SEL_DATA32
    mov ds, ax
    mov es, ax
    mov fs, ax
    mov gs, ax
    mov ss, ax
    mov esp, [fallback_esp]

    mov ebx, VBE_RESULT_ADDR
    cmp byte [ebx + 12], 1
    jne .fail
    mov edx, [ebx]
    test edx, edx
    jz .fail
    movzx eax, word [ebx + 4]
    cmp eax, 640 * 4
    jb .fail
    cmp eax, 16384
    ja .fail
    movzx ecx, word [ebx + 6]
    cmp ecx, 640
    jb .fail
    movzx esi, word [ebx + 8]
    cmp esi, 480
    jb .fail
    cmp byte [ebx + 10], 32
    jne .fail
    cmp byte [ebx + 11], 1
    jne .fail
    mov [fb_addr], edx
    mov [fb_pitch], eax
    mov [fb_width], ecx
    mov [fb_height], esi
    mov dword [esp + 28], 1
    popad
    ret
.fail:
    mov dword [esp + 28], 0
    popad
    ret

bits 32
protected_return_stub:
    jmp SEL_CODE32:protected_resume
protected_return_stub_end:

bits 16
real_mode_entry:
    cli
    cld
    lidt [VBE_RESULT_ADDR + 16]
    xor ax, ax
    mov ds, ax
    mov es, ax
    mov fs, ax
    mov gs, ax
    mov ss, ax
    mov sp, REAL_MODE_STACK

    mov di, VBE_MODE_ADDR
    mov cx, 128
    rep stosw

    mov di, VBE_MODE_ADDR
    mov ax, 0x4F01
    mov cx, VBE_MODE_640_480_32
    int 0x10
    cmp ax, 0x004F
    jne .fail
    mov ax, [VBE_MODE_ADDR]
    and ax, 0x0081
    cmp ax, 0x0081
    jne .fail
    cmp word [VBE_MODE_ADDR + 18], 640
    jne .fail
    cmp word [VBE_MODE_ADDR + 20], 480
    jne .fail
    cmp byte [VBE_MODE_ADDR + 25], 32
    jne .fail
    cmp byte [VBE_MODE_ADDR + 27], 6
    jne .fail

    mov ax, [VBE_MODE_ADDR + 32]
    mov [VBE_RESULT_ADDR], ax
    mov ax, [VBE_MODE_ADDR + 34]
    mov [VBE_RESULT_ADDR + 2], ax
    mov ax, [VBE_MODE_ADDR + 16]
    mov [VBE_RESULT_ADDR + 4], ax
    mov ax, [VBE_MODE_ADDR + 18]
    mov [VBE_RESULT_ADDR + 6], ax
    mov ax, [VBE_MODE_ADDR + 20]
    mov [VBE_RESULT_ADDR + 8], ax
    mov al, [VBE_MODE_ADDR + 25]
    mov [VBE_RESULT_ADDR + 10], al
    mov byte [VBE_RESULT_ADDR + 11], 1

    mov ax, 0x4F02
    mov bx, VBE_MODE_640_480_32 | 0x4000
    int 0x10
    cmp ax, 0x004F
    jne .fail
    mov byte [VBE_RESULT_ADDR + 12], 1
.return:
    cli
    cld
    xor ax, ax
    mov ds, ax
    mov es, ax
    mov fs, ax
    mov gs, ax
    mov ss, ax
    mov sp, REAL_MODE_STACK
    mov eax, cr0
    or eax, 1
    mov cr0, eax
    jmp SEL_CODE32:REAL_RETURN_ADDR
.fail:
    mov byte [VBE_RESULT_ADDR + 12], 0
    jmp .return
real_mode_end:

bits 32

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

poll_serial:
    mov dx, COM1 + 5
    in al, dx
    test al, 0x01
    jz .done
    mov dx, COM1
    in al, dx
    call handle_command
.done:
    ret

poll_ps2:
    mov dx, PS2_STATUS
    in al, dx
    test al, 0x01
    jz .done
    mov dx, PS2_DATA
    in al, dx
    test al, 0x80
    jnz .release
    cmp al, [last_key]
    je .done
    mov [last_key], al
    movzx ebx, al
    mov al, 0
    cmp bl, 0x02
    jb .map_done
    cmp bl, 0x07
    ja .other
    lea eax, [ebx - 0x02 + 0x31]
    jmp .map_done
.other:
    cmp bl, 0x39
    jne .not_space
    mov al, 0x20
    jmp .map_done
.not_space:
    cmp bl, 0x0D
    jne .not_plus
    mov al, '+'
    jmp .map_done
.not_plus:
    cmp bl, 0x0C
    jne .not_minus
    mov al, '-'
    jmp .map_done
.not_minus:
    cmp bl, 0x13
    jne .not_r
    mov al, 'r'
    jmp .map_done
.not_r:
    cmp bl, 0x48
    jne .not_up
    mov al, 'w'
    jmp .map_done
.not_up:
    cmp bl, 0x50
    jne .not_down
    mov al, 's'
    jmp .map_done
.not_down:
    cmp bl, 0x4B
    jne .not_left
    mov al, 'a'
    jmp .map_done
.not_left:
    cmp bl, 0x4D
    jne .not_right
    mov al, 'd'
    jmp .map_done
.not_right:
    cmp bl, 0x01
    jne .map_done
    mov al, 'q'
.map_done:
    test al, al
    jz .done
    call handle_command
    ret
.release:
    mov byte [last_key], 0
.done:
    ret

handle_command:
    pushad
    cmp al, '1'
    jb .not_field
    cmp al, '6'
    ja .not_field
    sub al, '1'
    movzx eax, al
    mov [field_type], eax
    inc al
    mov byte [msg_number], al
    add byte [msg_number], '0'
    mov byte [msg_number + 1], 10
    mov esi, msg_field
    call serial_print
    mov esi, msg_number
    call serial_print
    jmp .done
.not_field:
    cmp al, 'q'
    je .halt
    cmp al, 'r'
    je .reset
    cmp al, '+'
    je .stronger
    cmp al, '-'
    je .weaker
    cmp al, 0x20
    je .pause
    cmp al, 'w'
    je .up
    cmp al, 's'
    je .down
    cmp al, 'a'
    je .left
    cmp al, 'd'
    je .right
    jmp .done
.halt:
    mov esi, msg_halt
    call serial_print
    mov al, 0x10
    out 0xF4, al
    cli
.hang:
    hlt
    jmp .hang
.reset:
    call reset_particles
    jmp .done
.stronger:
    fld dword [strength]
    fadd dword [strength_step]
    fstp dword [strength]
    jmp .done
.weaker:
    fld dword [strength]
    fsub dword [strength_step]
    fstp dword [strength]
    jmp .done
.pause:
    xor byte [paused], 1
    jmp .done
.up:
    sub dword [node_y], 8
    jmp .done
.down:
    add dword [node_y], 8
    jmp .done
.left:
    sub dword [node_x], 8
    jmp .done
.right:
    add dword [node_x], 8
.done:
    popad
    ret

interrupt_init:
    mov eax, irq0_handler
    mov word [idt + IRQ0_VECTOR * 8], ax
    shr eax, 16
    mov word [idt + IRQ0_VECTOR * 8 + 6], ax
    mov word [idt + IRQ0_VECTOR * 8 + 2], SEL_CODE32
    mov byte [idt + IRQ0_VECTOR * 8 + 4], 0
    mov byte [idt + IRQ0_VECTOR * 8 + 5], 0x8E
    mov word [idt_descriptor], 256 * 8 - 1
    mov dword [idt_descriptor + 2], idt

    mov al, 0x11
    out PIC1_COMMAND, al
    mov al, 0x20
    out PIC1_DATA, al
    mov al, 0x04
    out PIC1_DATA, al
    mov al, 0x01
    out PIC1_DATA, al

    mov al, 0x11
    out 0xA0, al
    mov al, 0x28
    out 0xA1, al
    mov al, 0x02
    out 0xA1, al
    mov al, 0x01
    out 0xA1, al

    mov al, 0xFE
    out PIC1_DATA, al
    mov al, 0xFF
    out 0xA1, al

    mov al, 0x36
    out PIT_COMMAND, al
    mov ax, 1193
    out PIT_CHANNEL0, al
    mov al, ah
    out PIT_CHANNEL0, al
    lidt [idt_descriptor]
    ret

irq0_handler:
    pushad
    inc dword [ticks]
    mov al, 0x20
    out PIC1_COMMAND, al
    popad
    iretd

reset_particles:
    mov dword [seed], 0x12345678
    mov edi, particles
    xor esi, esi
.loop:
    cmp esi, MAX_PARTICLES
    jae .done
    call rand32
    xor edx, edx
    mov ebx, 680
    div ebx
    sub edx, 20
    mov [edi + Particle.x], edx
    mov [edi + Particle.px], edx
    call rand32
    xor edx, edx
    mov ebx, 520
    div ebx
    sub edx, 20
    mov [edi + Particle.y], edx
    mov [edi + Particle.py], edx
    call rand32
    xor edx, edx
    mov ebx, 10
    div ebx
    add edx, 6
    mov [edi + Particle.speed_int], edx
    fild dword [edi + Particle.speed_int]
    fmul dword [speed_scale]
    fstp dword [edi + Particle.speed]
    add edi, PARTICLE_SIZE
    inc esi
    jmp .loop
.done:
    ret

rand32:
    mov eax, [seed]
    mov ecx, eax
    shl eax, 13
    xor ecx, eax
    mov eax, ecx
    shr eax, 17
    xor ecx, eax
    mov eax, ecx
    shl eax, 5
    xor ecx, eax
    mov [seed], ecx
    mov eax, ecx
    ret

calc_angle:
    fild dword [arg_x]
    fsub dword [center_x]
    fstp dword [tmp_dx]
    fild dword [arg_y]
    fsub dword [center_y]
    fstp dword [tmp_dy]

    mov eax, [field_type]
    cmp eax, 2
    je .wave
    cmp eax, 4
    je .grid
    cmp eax, 5
    je .mandelbrot

    fld dword [tmp_dx]
    fld dword [tmp_dy]
    fpatan
    cmp dword [field_type], 3
    je .attract
    fld dword [half_pi]
    faddp st1, st0
    jmp .disturb
.attract:
    fldpi
    faddp st1, st0
    jmp .disturb

.wave:
    fild dword [arg_x]
    fmul dword [wave_x]
    fsub dword [time_11]
    fsin
    fmul dword [wave_a]
    fild dword [arg_y]
    fmul dword [wave_y]
    fadd dword [time_07]
    fcos
    fmul dword [wave_b]
    faddp st1, st0
    jmp .disturb

.grid:
    mov eax, [arg_x]
    xor edx, edx
    mov ebx, 48
    div ebx
    mov ecx, edx
    mov eax, [arg_y]
    xor edx, edx
    mov ebx, 48
    div ebx
    add ecx, edx
    test ecx, 1
    jz .grid_zero
    fld dword [half_pi]
    jmp .disturb
.grid_zero:
    fldz
    jmp .disturb

.mandelbrot:
    fild dword [arg_x]
    fsub dword [center_x]
    fmul dword [mb_scale]
    fsub dword [mb_shift]
    fstp dword [mb_cr]
    fild dword [arg_y]
    fsub dword [center_y]
    fmul dword [mb_scale]
    fstp dword [mb_ci]
    fldz
    fstp dword [mb_zx]
    fldz
    fstp dword [mb_zy]
    mov ecx, 12
.mb_loop:
    fld dword [mb_zx]
    fmul dword [mb_zx]
    fld dword [mb_zy]
    fmul dword [mb_zy]
    fsubp st1, st0
    fadd dword [mb_cr]
    fstp dword [mb_nx]
    fld dword [mb_zx]
    fmul dword [mb_zy]
    fadd dword [mb_two]
    fmul dword [mb_zy]
    fadd dword [mb_ci]
    fstp dword [mb_ny]
    fld dword [mb_nx]
    fstp dword [mb_zx]
    fld dword [mb_ny]
    fstp dword [mb_zy]
    loop .mb_loop
    fld dword [mb_zx]
    fld dword [mb_zy]
    fpatan
    fldpi
    faddp st1, st0

.disturb:
    fld dword [tmp_dx]
    fmul dword [tmp_dx]
    fld dword [tmp_dy]
    fmul dword [tmp_dy]
    faddp st1, st0
    fsqrt
    fmul dword [disturb_scale]
    fsub dword [time_09]
    fsin
    fmul dword [disturb_amount]
    faddp st1, st0
    fstp dword [tmp_angle]

    mov eax, [node_x]
    sub eax, [arg_x]
    mov [tmp_dx], eax
    fild dword [tmp_dx]
    fstp dword [tmp_dx]
    fld dword [tmp_dx]
    fmul dword [tmp_dx]
    mov eax, [node_y]
    sub eax, [arg_y]
    mov [tmp_dy], eax
    fild dword [tmp_dy]
    fstp dword [tmp_dy]
    fld dword [tmp_dy]
    fmul dword [tmp_dy]
    faddp st1, st0
    fsqrt
    fmul dword [node_inv_radius]
    fld1
    fsubrp st1, st0
    fmul dword [strength]
    fstp dword [tmp_weight]
    cmp dword [tmp_weight], 0
    jg .node_positive
    fld dword [tmp_angle]
    ret
.node_positive:
    fld dword [tmp_weight]
    fmul dword [node_mix]
    fld dword [node_angle]
    fsub dword [tmp_angle]
    fmulp st1, st0
    fld dword [tmp_angle]
    faddp st1, st0
    ret

update_particles:
    fninit
    mov edi, particles
    xor esi, esi
.loop:
    cmp esi, MAX_PARTICLES
    jae .done
    mov eax, [edi + Particle.x]
    mov [arg_x], eax
    mov eax, [edi + Particle.y]
    mov [arg_y], eax
    call calc_angle
    fstp dword [tmp_angle]

    fld dword [strength]
    fmul dword [edi + Particle.speed]
    fmul dword [particle_scale]
    fstp dword [tmp_speed]

    fld dword [tmp_angle]
    fcos
    fmul dword [tmp_speed]
    fistp dword [delta_x]
    fld dword [tmp_angle]
    fsin
    fmul dword [tmp_speed]
    fistp dword [delta_y]

    push dword [edi + Particle.y]
    push dword [edi + Particle.x]
    push dword [edi + Particle.py]
    push dword [edi + Particle.px]
    push dword COLOR_SKY
    call draw_line
    add esp, 20

    mov eax, [edi + Particle.x]
    mov [edi + Particle.px], eax
    mov eax, [edi + Particle.y]
    mov [edi + Particle.py], eax
    mov eax, [edi + Particle.x]
    add eax, [delta_x]
    mov [edi + Particle.x], eax
    mov eax, [edi + Particle.y]
    add eax, [delta_y]
    mov [edi + Particle.y], eax

    cmp dword [edi + Particle.x], -20
    jge .x_high
    mov dword [edi + Particle.x], 659
.x_high:
    cmp dword [edi + Particle.x], 660
    jl .y_low
    mov dword [edi + Particle.x], -20
.y_low:
    cmp dword [edi + Particle.y], -20
    jge .y_high
    mov dword [edi + Particle.y], 499
.y_high:
    cmp dword [edi + Particle.y], 500
    jl .next
    mov dword [edi + Particle.y], -20
.next:
    add edi, PARTICLE_SIZE
    inc esi
    jmp .loop
.done:
    ret

draw_scene:
    pushad
    mov edi, [fb_addr]
    mov ecx, [fb_pitch]
    shr ecx, 2
    imul ecx, [fb_height]
    mov eax, COLOR_BG
    rep stosd

    xor ebx, ebx
.digits:
    cmp ebx, 6
    jae .node
    mov eax, ebx
    imul eax, 24
    add eax, 16
    push eax
    push 12
    mov eax, ebx
    add eax, '0'
    push eax
    push dword 2
    cmp ebx, [field_type]
    jne .muted
    push dword COLOR_SKY
    jmp .call_digit
.muted:
    push dword COLOR_MUTED
.call_digit:
    call draw_digit
    add esp, 20
    inc ebx
    jmp .digits
.node:
    push dword COLOR_YELLOW
    push dword 7
    push dword [node_y]
    push dword [node_x]
    call draw_circle
    add esp, 16
    mov eax, [node_y]
    push eax
    mov eax, [node_x]
    add eax, 12
    push eax
    mov eax, [node_y]
    push eax
    mov eax, [node_x]
    sub eax, 12
    push eax
    push dword COLOR_RED
    call draw_line
    add esp, 20

    mov eax, [node_y]
    add eax, 12
    push eax
    mov eax, [node_x]
    push eax
    mov eax, [node_y]
    sub eax, 12
    push eax
    mov eax, [node_x]
    push eax
    push dword COLOR_RED
    call draw_line
    add esp, 20
    popad
    ret

plot:
    pushad
    mov eax, [esp + 36]
    cmp eax, 0
    jl .done
    cmp eax, [fb_width]
    jae .done
    mov edx, [esp + 40]
    cmp edx, 0
    jl .done
    cmp edx, [fb_height]
    jae .done
    imul eax, [fb_pitch]
    add eax, [fb_addr]
    mov ecx, [esp + 44]
    mov [eax + edx * 4], ecx
.done:
    popad
    ret

draw_line:
    push ebp
    mov ebp, esp
    sub esp, 36
    mov eax, [ebp + 16]
    sub eax, [ebp + 8]
    jns .dx_positive
    neg eax
    mov dword [ebp - 32], -1
    jmp .dx_done
.dx_positive:
    mov dword [ebp - 32], 1
.dx_done:
    mov [ebp - 4], eax
    mov eax, [ebp + 20]
    sub eax, [ebp + 12]
    jns .dy_positive
    neg eax
    mov dword [ebp - 28], -1
    jmp .dy_done
.dy_positive:
    mov dword [ebp - 28], 1
.dy_done:
    mov [ebp - 8], eax
    mov eax, [ebp - 4]
    cmp eax, [ebp - 8]
    jae .err_y
    mov eax, [ebp - 8]
.err_y:
    mov [ebp - 12], eax
    mov dword [ebp - 36], 0
.loop:
    push dword [ebp + 24]
    push dword [ebp + 12]
    push dword [ebp + 8]
    call plot
    add esp, 12
    inc dword [ebp - 36]
    cmp dword [ebp - 36], LINE_MAX_STEPS
    jae .done

    mov eax, [ebp + 8]
    cmp eax, [ebp + 16]
    jne .step
    mov eax, [ebp + 12]
    cmp eax, [ebp + 20]
    je .done
.step:
    mov ebx, [ebp - 12]
    shl ebx, 1
    mov [ebp - 16], ebx
    mov eax, [ebp + 8]
    cmp eax, [ebp + 16]
    je .no_x
    mov eax, [ebp - 8]
    neg eax
    cmp ebx, eax
    jle .no_x
    mov eax, [ebp - 8]
    sub dword [ebp - 12], eax
    mov eax, [ebp + 8]
    add eax, [ebp - 32]
    mov [ebp + 8], eax
.no_x:
    mov eax, [ebp + 12]
    cmp eax, [ebp + 20]
    je .no_y
    mov ebx, [ebp - 16]
    cmp ebx, [ebp - 4]
    jge .no_y
    mov eax, [ebp - 4]
    add dword [ebp - 12], eax
    mov eax, [ebp + 12]
    add eax, [ebp - 28]
    mov [ebp + 12], eax
.no_y:
    jmp .loop
.done:
    leave
    ret

draw_circle:
    push ebp
    mov ebp, esp
    sub esp, 32
    push ebx
    push esi
    push edi
    mov eax, [ebp + 16]
    mov [ebp - 4], eax
    mov dword [ebp - 8], 0
    mov ebx, eax
    neg ebx
    inc ebx
    mov [ebp - 12], ebx
.loop:
    mov eax, [ebp - 4]
    cmp eax, [ebp - 8]
    jl .done
    mov eax, [ebp + 8]
    add eax, [ebp - 4]
    mov [ebp - 16], eax
    mov eax, [ebp + 8]
    sub eax, [ebp - 4]
    mov [ebp - 20], eax
    mov eax, [ebp + 12]
    add eax, [ebp - 8]
    mov [ebp - 24], eax
    mov eax, [ebp + 12]
    sub eax, [ebp - 8]
    mov [ebp - 28], eax

    push dword [ebp + 20]
    push dword [ebp - 24]
    push dword [ebp - 16]
    call plot
    add esp, 12
    push dword [ebp + 20]
    push dword [ebp - 24]
    push dword [ebp - 20]
    call plot
    add esp, 12
    push dword [ebp + 20]
    push dword [ebp - 28]
    push dword [ebp - 16]
    call plot
    add esp, 12
    push dword [ebp + 20]
    push dword [ebp - 28]
    push dword [ebp - 20]
    call plot
    add esp, 12

    mov eax, [ebp + 12]
    add eax, [ebp - 4]
    mov [ebp - 24], eax
    mov eax, [ebp + 12]
    sub eax, [ebp - 4]
    mov [ebp - 28], eax
    mov eax, [ebp + 8]
    add eax, [ebp - 8]
    mov [ebp - 16], eax
    mov eax, [ebp + 8]
    sub eax, [ebp - 8]
    mov [ebp - 20], eax

    push dword [ebp + 20]
    push dword [ebp - 16]
    push dword [ebp - 24]
    call plot
    add esp, 12
    push dword [ebp + 20]
    push dword [ebp - 16]
    push dword [ebp - 20]
    call plot
    add esp, 12
    push dword [ebp + 20]
    push dword [ebp - 28]
    push dword [ebp - 24]
    call plot
    add esp, 12
    push dword [ebp + 20]
    push dword [ebp - 28]
    push dword [ebp - 20]
    call plot
    add esp, 12

    inc dword [ebp - 8]
    cmp dword [ebp - 12], 0
    jge .x_shrink
    mov eax, [ebp - 8]
    shl eax, 1
    inc eax
    add [ebp - 12], eax
    jmp .loop
.x_shrink:
    dec dword [ebp - 4]
    mov eax, [ebp - 8]
    sub eax, [ebp - 4]
    shl eax, 1
    inc eax
    sub [ebp - 12], eax
    jmp .loop
.done:
    pop edi
    pop esi
    pop ebx
    leave
    ret

draw_digit:
    push ebp
    mov ebp, esp
    sub esp, 16
    push ebx
    push esi
    push edi
    movzx eax, byte [ebp + 16]
    sub eax, '0'
    cmp eax, 9
    ja .done
    lea esi, [digit_bits + eax]
    movzx eax, byte [esi]
    mov [ebp - 4], eax
    xor ebx, ebx
.rows:
    cmp ebx, 5
    jae .done
    xor edx, edx
.cols:
    cmp edx, 3
    jae .next_row
    mov edi, ebx
    imul edi, 3
    add edi, edx
    mov ecx, edi
    mov eax, [ebp - 4]
    shr eax, cl
    test al, 1
    jz .skip
    push dword [ebp + 24]
    mov eax, [ebp + 12]
    imul eax, [ebp + 20]
    add eax, ebx
    push eax
    mov eax, [ebp + 8]
    imul eax, [ebp + 20]
    add eax, edx
    push eax
    call plot
    add esp, 12
.skip:
    inc edx
    jmp .cols
.next_row:
    inc ebx
    jmp .rows
.done:
    pop edi
    pop esi
    pop ebx
    leave
    ret

section .rodata
alignb 8
fallback_gdt:
    dq 0
    dq 0x00CF9A000000FFFF
    dq 0x00CF92000000FFFF
    dq 0x00009A000000FFFF
    dq 0x000092000000FFFF
fallback_gdt_end:
fallback_gdt_pointer:
    dw fallback_gdt_end - fallback_gdt - 1
    dd fallback_gdt

center_x: dd 320.0
center_y: dd 240.0
half_pi: dd 1.5707963267948966
node_angle: dd 0.7853981633974483
tick_scale: dd 0.001
time_011: dd 0.0011
time_007: dd 0.0007
time_009: dd 0.0009
speed_scale: dd 0.1
particle_scale: dd 1.7
wave_x: dd 0.011
wave_y: dd 0.009
wave_a: dd 1.2
wave_b: dd 0.5
disturb_scale: dd 0.012
disturb_amount: dd 0.5
node_inv_radius: dd 0.004761904761904762
node_mix: dd 0.65
mb_scale: dd 0.0015
mb_shift: dd 0.6
mb_two: dd 2.0
strength_step: dd 0.1

msg_ready: db 'FIELD_READY 1', 10, 0
msg_no_fb: db 'NO_FRAMEBUFFER', 10, 0
msg_pnp_ok: db 'PNP_OK', 10, 0
msg_pnp_empty: db 'PNP_EMPTY', 10, 0
msg_pnp_vga: db 'PNP_VGA', 10, 0
msg_pnp_ata: db 'PNP_ATA', 10, 0
msg_pnp_ahci: db 'PNP_AHCI', 10, 0
msg_pnp_nvme: db 'PNP_NVME', 10, 0
msg_pnp_virtio: db 'PNP_VIRTIO', 10, 0
msg_field: db 'FIELD ', 0
msg_number: db '0', 10, 0
msg_halt: db 'FIELD_HALT', 10, 0

digit_bits:
    db 0x7, 0x5, 0x5, 0x5, 0x7
    db 0x2, 0x6, 0x2, 0x2, 0x7
    db 0x7, 0x1, 0x7, 0x4, 0x7
    db 0x7, 0x1, 0x7, 0x1, 0x7
    db 0x5, 0x5, 0x7, 0x1, 0x1
    db 0x7, 0x4, 0x7, 0x1, 0x7
    db 0x7, 0x4, 0x7, 0x5, 0x7
    db 0x7, 0x1, 0x2, 0x2, 0x2
    db 0x7, 0x5, 0x7, 0x5, 0x7
    db 0x7, 0x5, 0x7, 0x1, 0x7

section .bss
alignb 16
bss_start:
mb_info: resd 1
fallback_esp: resd 1
fb_addr: resd 1
fb_pitch: resd 1
fb_width: resd 1
fb_height: resd 1
ticks: resd 1
last_tick: resd 1
time: resd 1
time_11: resd 1
time_07: resd 1
time_09: resd 1
field_type: resd 1
seed: resd 1
node_x: resd 1
node_y: resd 1
paused: resb 1
last_key: resb 1
strength: resd 1
arg_x: resd 1
arg_y: resd 1
tmp_dx: resd 1
tmp_dy: resd 1
tmp_angle: resd 1
tmp_weight: resd 1
tmp_speed: resd 1
delta_x: resd 1
delta_y: resd 1
mb_cr: resd 1
mb_ci: resd 1
mb_zx: resd 1
mb_zy: resd 1
mb_nx: resd 1
mb_ny: resd 1

alignb 16
particles: resb MAX_PARTICLES * PARTICLE_SIZE

alignb 16
idt: resb 256 * 8
idt_descriptor:
    resw 1
    resd 1

alignb 16
stack_bottom: resb 16384
stack_top:
bss_end:
