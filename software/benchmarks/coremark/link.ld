OUTPUT_ARCH(riscv)
ENTRY(_start)
MEMORY {
    IMEM (rx) : ORIGIN = 0, LENGTH = 32K
    DMEM (rw) : ORIGIN = 0x10000, LENGTH = 0x7f00
}
SECTIONS {
    .text : { KEEP(*(.text.start)) *(.text .text.*) } > IMEM
    /* Both Harvard memories are preloaded. Constants must be data-readable. */
    .data : { *(.rodata .rodata.* .srodata*) *(.data .data.* .sdata*) } > DMEM
    .bss (NOLOAD) : {
        . = ALIGN(4);
        __bss_start = .;
        *(.bss .bss.* .sbss* COMMON)
        . = ALIGN(4);
        __bss_end = .;
    } > DMEM
    __stack_top = ORIGIN(DMEM) + LENGTH(DMEM);
    ASSERT(_start == 0 && ADDR(.data) == 0x10000, "Unexpected image origin")
    ASSERT(__bss_end + 8192 <= __stack_top, "Insufficient stack space")
}
