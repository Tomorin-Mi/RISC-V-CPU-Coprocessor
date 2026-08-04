ENTRY(_start)
SECTIONS
{
    . = 0x80000000;
    .text.start : { boot.o(.text.start) }
    .text : {
        *(.text*)
        *(.rodata*)
    }

    . = 0xF0000000;
    .data : { *(.data*) }
    .bss : {
        _BSS_START_ = .;
        *(.bss*)
        *(COMMON)
        _BSS_END_ = .;
    }

    ASSERT(_BSS_END_ <= 0xF0000200, "SensorBench BSS is too large")
}
