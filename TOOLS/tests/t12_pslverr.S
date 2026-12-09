# t12_pslverr : UART V4 refused config write -> store access fault  REPLAY-TEST
#   A CTRL / BAUDDIV write while CFG_BUSY = 1 is refused by UART V4 (PSLVERR = 1,
#   register keeps its value). Path : PSLVERR -> APB bridge o_err -> dbus o_err
#   -> core i_dmemErr -> store access fault (mcause 7, mtval = address).
#   P1 BAUDDIV write while busy : trap 7, mtval 0x40000010, value kept
#   P2 CTRL    write while busy : trap 7, mtval 0x4000000C, value kept
#   P3 IRQ_EN  write while busy : not a config register -> no trap
#   P4 config write after polling CFG_BUSY = 0 : no trap, value applied
#   handler logs mcause / mepc / mtval in x20 / x21 / x22, counts in x23,
#   returns to mepc + 4. x20-x27 belong to the handler, x30/x31 to CHECK.
#   replay mode : the ISS does not model CFG_BUSY, check_replay.py accepts an
#   RTL store access fault only on a word store to UART CTRL / BAUDDIV.
#include "test_macros.h"
        .section .text.init
        .globl _start
_start:
        la      x5, handler
        csrw    mtvec, x5
        li      x23, 0
        li      x8, 0x40000000          # UART base
        jal     x1, wait_cfg            # CFG_BUSY = 0 after reset

        # P1 BAUDDIV refused while busy
        li      x9, 1
        sw      x9, 0x10(x8)            # accepted : CFG_BUSY -> 1
        li      x10, 2
p1:     sw      x10, 0x10(x8)           # refused  : PSLVERR -> trap 7
        CHECK(x23, 1)
        CHECK(x20, 7)
        CHECK(x22, 0x40000010)
        la      x6, p1
        sub     x7, x21, x6             ; CHECK(x7, 0)
        jal     x1, wait_cfg
        lw      x11, 0x10(x8)           ; CHECK(x11, 1)     # refused write did not change BAUDDIV

        # P2 CTRL refused while busy
        li      x9, 7                   # EN | TXEN | RXEN
        sw      x9, 0x0C(x8)
        li      x10, 0
p2:     sw      x10, 0x0C(x8)
        CHECK(x23, 2)
        CHECK(x20, 7)
        CHECK(x22, 0x4000000C)
        la      x6, p2
        sub     x7, x21, x6             ; CHECK(x7, 0)
        jal     x1, wait_cfg
        lw      x11, 0x0C(x8)
        andi    x11, x11, 7             ; CHECK(x11, 7)

        # P3 IRQ_EN is not a config register : accepted while busy
        li      x9, 3
        sw      x9, 0x10(x8)            # BAUDDIV = 3 : CFG_BUSY -> 1
        sw      x0, 0x14(x8)            # IRQ_EN = 0 while busy : no trap
        CHECK(x23, 2)
        jal     x1, wait_cfg
        lw      x11, 0x10(x8)           ; CHECK(x11, 3)

        # P4 polled config write : no trap, value applied
        li      x9, 5
        sw      x9, 0x10(x8)
        jal     x1, wait_cfg
        lw      x11, 0x10(x8)           ; CHECK(x11, 5)
        CHECK(x23, 2)
        PASS

# wait until STATUS.CFG_BUSY (bit 9) = 0 ; x12 / x13 scratch
wait_cfg:
        li      x13, 2000
1:      lw      x12, 8(x8)
        andi    x12, x12, 0x200
        beqz    x12, 2f
        addi    x13, x13, -1
        bnez    x13, 1b
        CHECK(x13, 1)                   # timeout -> FAIL
2:      jalr    x0, 0(x1)

handler:
        csrr    x20, mcause
        csrr    x21, mepc
        csrr    x22, mtval
        addi    x23, x23, 1
        addi    x26, x21, 4
        csrw    mepc, x26
        mret
