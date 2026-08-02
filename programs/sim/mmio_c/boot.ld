/* Very simple linker script. */
ENTRY(_start)

SECTIONS {
    . = 0x80000000;
    .text.start : {
        boot.o( .text )
    }
    .text : {
        *(.text);
        *(.rodata*);
    }

    . = 0xF0000000;
    .data : {
        _DATA_START_ = .;
        *(.data*);
        _DATA_END_ = .;
    }

    .bss : {
        _BSS_START_ = .;
        *(.bss*);
        _BSS_END_ = .;
    }

}