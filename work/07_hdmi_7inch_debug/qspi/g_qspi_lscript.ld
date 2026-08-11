_STACK_SIZE = DEFINED(_STACK_SIZE) ? _STACK_SIZE : 0x4000;
_HEAP_SIZE  = DEFINED(_HEAP_SIZE) ? _HEAP_SIZE : 0x2000;
_IRQ_STACK_SIZE        = DEFINED(_IRQ_STACK_SIZE)        ? _IRQ_STACK_SIZE        : 0x800;
_SUPERVISOR_STACK_SIZE = DEFINED(_SUPERVISOR_STACK_SIZE) ? _SUPERVISOR_STACK_SIZE : 0x400;
_ABORT_STACK_SIZE      = DEFINED(_ABORT_STACK_SIZE)      ? _ABORT_STACK_SIZE      : 0x400;
_FIQ_STACK_SIZE        = DEFINED(_FIQ_STACK_SIZE)        ? _FIQ_STACK_SIZE        : 0x400;
_UNDEF_STACK_SIZE      = DEFINED(_UNDEF_STACK_SIZE)      ? _UNDEF_STACK_SIZE      : 0x400;

/*
 * QSPI boot application region.  The FSBL executes from low OCM, so the
 * product application must not use the JTAG-only 0x00000000 link address.
 * Stop below 0x10000000, where the product's RAW/FILTER/FFT buffers begin.
 */
MEMORY { ps7_ddr_0 (rwx) : ORIGIN = 0x00100000, LENGTH = 0x0FF00000 }

ENTRY(_vector_table)

SECTIONS {
  .text : { KEEP (*(.vectors)) *(.boot) *(.text) *(.text.*) *(.gnu.linkonce.t.*) } > ps7_ddr_0
  .init : { KEEP (*(.init)) } > ps7_ddr_0
  .fini : { KEEP (*(.fini)) } > ps7_ddr_0
  .rodata : { *(.rodata) *(.rodata.*) *(.gnu.linkonce.r.*) } > ps7_ddr_0
  .mmu_tbl (ALIGN(0x4000)) : { __mmu_tbl_start = .; *(.mmu_tbl) __mmu_tbl_end = .; } > ps7_ddr_0
  .data : { *(.data) *(.data.*) *(.gnu.linkonce.d.*) } > ps7_ddr_0
  .eh_frame : { *(.eh_frame) } > ps7_ddr_0
  .ARM.exidx : { *(.ARM.exidx* .gnu.linkonce.armexidx.*) } > ps7_ddr_0
  .sbss2 (NOLOAD) : { __sbss2_start = .; *(.sbss2) *(.sbss2.*); __sbss2_end = .; } > ps7_ddr_0
  .sbss (NOLOAD) : { __sbss_start = .; *(.sbss) *(.sbss.*); __sbss_end = .; } > ps7_ddr_0
  .bss (NOLOAD) : { __bss_start = .; *(.bss) *(.bss.*) *(COMMON); __bss_end = .; } > ps7_ddr_0
  .heap (NOLOAD) : { . = ALIGN(16); _heap = .; _heap_start = .; HeapBase = .; . += _HEAP_SIZE; HeapLimit = .; _heap_end = .; } > ps7_ddr_0
  .stack (NOLOAD) : {
    . = ALIGN(16); _stack_end = .; . += _STACK_SIZE; . = ALIGN(16); _stack = .; __stack = .;
    . = ALIGN(16); __irq_stack_end = .; . += _IRQ_STACK_SIZE; . = ALIGN(16); __irq_stack = .;
    . = ALIGN(16); __supervisor_stack_end = .; . += _SUPERVISOR_STACK_SIZE; . = ALIGN(16); __supervisor_stack = .;
    . = ALIGN(16); __abort_stack_end = .; . += _ABORT_STACK_SIZE; . = ALIGN(16); __abort_stack = .;
    . = ALIGN(16); __fiq_stack_end = .; . += _FIQ_STACK_SIZE; . = ALIGN(16); __fiq_stack = .;
    . = ALIGN(16); __undef_stack_end = .; . += _UNDEF_STACK_SIZE; . = ALIGN(16); __undef_stack = .;
  } > ps7_ddr_0
  _end = .;
}
