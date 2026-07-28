/* Very simple linker script. */
ENTRY(_start)
SECTIONS {
    . = 0x8000000;
    .text : { *(.text*) }
}