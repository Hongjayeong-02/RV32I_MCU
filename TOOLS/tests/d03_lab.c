/* d03_lab : CORE-5300 board experiments (FPGA LAB build, mcu_fpga_core #(.LAB(1)))  REPLAY-TEST
 *   UART 115,412 baud (BAUDDIV 25 at 48.01 MHz ; d03_labps : BAUDDIV 26 at 50 MHz PS FCLK1)
 *   commands : help | lat | pulse | err | echo | stat
 *     lat   : interrupt latency, 256 runs. GPIO_OUT[1] rises (stimulus) -> looped back to
 *             GPIO_IN[3] in the LAB wrapper -> GPIO IRQ -> lab_entry writes GPIO_OUT[0] = 1
 *             (first store of the handler). Prints min / max / avg cycles measured with mcycle
 *             (from the csrr just before the stimulus store to the csrr right after the mark store).
 *             Scope : CH1 je_rx = GPIO_OUT[1] , CH2 je_halt = GPIO_OUT[0]  (rising to rising)
 *     pulse : same stimulus every ~20 us until a key arrives (scope persistence / averaging)
 *     err   : UART CTRL written twice back to back : the 2nd write meets CFG_BUSY -> PSLVERR ->
 *             store access fault (mcause 7, mtval = 0x4000000C). ILA trigger : pslverr
 *     echo  : every received byte is sent back, ESC (0x1B) ends (PS relay ~sweep / ~soak use it)
 *     stat  : mcycle, minstret, GPIO IRQ count, bus-error traps
 *   built with -Os (pragma) : 4 KB ROM */
#pragma GCC optimize ("Os")
#include "mcu.h"

#ifndef BAUDDIV
#define BAUDDIV 25u             /* 48.01 MHz / (16 x 26) = 115,412 baud */
#endif
#define RXQ     32u
#define STIM    (1u << 1)       /* GPIO_OUT[1] : stimulus  (je_rx pin in LAB) */
#define LOOP    (1u << 3)       /* GPIO_IN[3]  : PB1 | GPIO_OUT[1] in LAB */
#define NLAT    256u

static volatile uint8_t  rxq[RXQ];
static volatile uint32_t rx_wr, rx_rd, gpio_irq, berr, berr_tval, done;
volatile uint32_t lab_tentry;           /* mcycle after the mark store (lab_entry) */

/* fast trap vector : mark first, then the normal C trap path (sw/trap.S) */
__asm__ (
"        .section .text\n"
"        .align  2\n"
"        .globl  lab_entry\n"
"lab_entry:\n"
"        csrrw   t0, mscratch, t0\n"
"        addi    sp, sp, -4\n"
"        sw      t1, 0(sp)\n"
"        li      t0, 0x40001000\n"
"        li      t1, 1\n"
"        sw      t1, 4(t0)\n"              /* GPIO_OUT = 0001 : mark (stimulus bit cleared) */
"        csrr    t1, mcycle\n"
"        la      t0, lab_tentry\n"
"        sw      t1, 0(t0)\n"
"        lw      t1, 0(sp)\n"
"        addi    sp, sp, 4\n"
"        csrrw   t0, mscratch, t0\n"
"        j       trap_entry\n"
);
extern void lab_entry(void);

uint32_t trap_handler(uint32_t cause, uint32_t epc)
{
        if (cause == MCAUSE_MEI) {
                while (UART_STATUS & UART_ST_RXAVAIL) {
                        uint32_t d = UART_RXDATA;
                        if (rx_wr - rx_rd < RXQ) rxq[rx_wr++ & (RXQ - 1)] = (uint8_t)d;
                }
                uint32_t s = GPIO_IRQ_STATUS;
                if (s) { GPIO_IRQ_STATUS = s; gpio_irq++; done = 1; }
                return epc;
        }
        if (cause == 7u) {                      /* store access fault (bus error) */
                berr++;
                berr_tval = csr_read(mtval);
        } else {
                berr += 0x100u;                 /* anything else : counted apart */
        }
        return epc + 4;
}

static void uart_cfg(volatile uint32_t *reg, uint32_t v)
{
        while (UART_STATUS & UART_ST_CFGBUSY) ;
        *reg = v;
        while (UART_STATUS & UART_ST_CFGBUSY) ;
}

static void putc_(char c)
{
        while (UART_STATUS & UART_ST_TXFULL) ;
        UART_TXDATA = (uint8_t)c;
}
static void puts_(const char *s) { while (*s) putc_(*s++); }
static void puthex(uint32_t v, int n)
{
        for (int i = (n - 1) * 4; i >= 0; i -= 4) putc_("0123456789abcdef"[(v >> i) & 0xF]);
}
static void putdec(uint32_t v)
{
        char b[11]; int n = 0;
        do { b[n++] = (char)('0' + v % 10u); v /= 10u; } while (v);
        while (n) putc_(b[--n]);
}
static int  rx_ready(void) { return rx_rd != rx_wr; }
static char getc_(void)
{
        while (!rx_ready()) ;
        return (char)rxq[rx_rd++ & (RXQ - 1)];
}
static int streq(const char *a, const char *b)
{
        while (*a && *a == *b) { a++; b++; }
        return *a == *b;
}

/* one stimulus -> mark ; returns mcycle(after mark) - mcycle(before stimulus) */
static uint32_t one_lat(void)
{
        GPIO_OUT = 0;
        for (volatile int k = 0; k < 8; k++) ;          /* input synchronizer sees the low */
        done = 0; lab_tentry = 0;
        uint32_t t0 = csr_read(mcycle);
        GPIO_OUT = STIM;
        while (!done) ;
        GPIO_OUT = 0;
        return lab_tentry - t0;
}

static void cmd_lat(void)
{
        uint32_t mn = 0xFFFFFFFFu, mx = 0, sum = 0;
        for (uint32_t i = 0; i < NLAT; i++) {
                uint32_t c = one_lat();
                if (c < mn) mn = c;
                if (c > mx) mx = c;
                sum += c;
        }
        puts_("lat n="); putdec(NLAT);
        puts_(" min="); putdec(mn);
        puts_(" max="); putdec(mx);
        puts_(" avg_x100="); putdec(sum * 100u / NLAT);
        puts_(" cycles\r\n");
}

static void cmd_pulse(void)
{
        puts_("pulse : any key stops\r\n");
        uint32_t n = 0;
        while (!rx_ready()) {
                one_lat();
                n++;
                for (volatile int k = 0; k < 200; k++) ;  /* ~20 us between pulses at 50 MHz */
        }
        (void)getc_();
        puts_("pulses="); putdec(n); puts_("\r\n");
}

static void cmd_err(void)
{
        uint32_t before = berr;
        while (UART_STATUS & UART_ST_CFGBUSY) ;
        UART_CTRL = UART_CTRL_EN | UART_CTRL_TXEN | UART_CTRL_RXEN;     /* accepted : CFG_BUSY */
        UART_CTRL = UART_CTRL_EN | UART_CTRL_TXEN | UART_CTRL_RXEN;     /* refused : PSLVERR */
        while (UART_STATUS & UART_ST_CFGBUSY) ;
        puts_("err traps="); putdec(berr - before);
        puts_(" mtval="); puthex(berr_tval, 8);
        puts_((berr - before == 1u && berr_tval == 0x4000000Cu) ? " OK\r\n" : " CHECK\r\n");
}

static void cmd_echo(void)
{
        puts_("echo : ESC ends\r\n");
        for (;;) {
                char c = getc_();
                if (c == 0x1B) break;
                putc_(c);
        }
        puts_("\r\necho end\r\n");
}

int main(void)
{
        csr_write(mtvec, (uint32_t)lab_entry);
        uart_cfg(&UART_BAUDDIV, BAUDDIV);
        uart_cfg(&UART_CTRL, UART_CTRL_EN | UART_CTRL_TXEN | UART_CTRL_RXEN);
        UART_IRQ_EN = UART_IRQ_RX;
        GPIO_IRQ_EN = LOOP;
        csr_write(mie, MIE_MEIE);
        csr_set(mstatus, MSTATUS_MIE);

        puts_("\r\nRV32I MCU lab (lat | pulse | err | echo | stat)\r\n");
        char line[16];
        for (;;) {
                puts_("> ");
                uint32_t n = 0;
                for (;;) {
                        char c = getc_();
                        if (c == '\r') break;
                        if (n < sizeof(line) - 1) { line[n++] = c; putc_(c); }
                }
                line[n] = 0;
                puts_("\r\n");
                if      (streq(line, "lat"))   cmd_lat();
                else if (streq(line, "pulse")) cmd_pulse();
                else if (streq(line, "err"))   cmd_err();
                else if (streq(line, "echo"))  cmd_echo();
                else if (streq(line, "stat")) {
                        puts_("cycle="); puthex(csr_read(mcycle), 8);
                        puts_(" instret="); puthex(csr_read(minstret), 8);
                        puts_(" gpio_irq="); putdec(gpio_irq);
                        puts_(" berr="); putdec(berr);
                        puts_("\r\n");
                } else if (streq(line, "help")) {
                        puts_("lat | pulse | err | echo | stat\r\n");
                } else puts_("?\r\n");
        }
        return 0;
}
