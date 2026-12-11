/* relay_lab.c : relay.c + board-lab commands (Vitis 2022.2 standalone, CORE-5300)
 *   PC (Tera Term, UART0 MIO 14/15) <-> PS <-> UART1 (EMIO) <-> RV32I MCU (firmware d03_lab)
 *   Normal typing is relayed byte by byte like relay.c.
 *   A line that starts with '~' is a relay command (not sent to the MCU) :
 *     ~baud <n>   set the PS UART1 (MCU side) baud rate, e.g. ~baud 118000
 *     ~sweep      UART RX/TX tolerance : MCU "echo" mode, then for each PS-side baud
 *                 109,000 .. 122,000 (step 1,000) send 200 bytes and count echoed mismatches
 *     ~soak <n>   n bytes (LFSR pattern, no ESC) through MCU "echo" at 115,200 :
 *                 errors, lost bytes, elapsed time  (CDC run with the uartsrc=ps build)
 *   Both test commands start MCU echo by sending "echo\r" and end it with ESC.
 *   MCU baud : 115,412 (48.01 MHz / 416) or 115,741 (uartsrc=ps : 50 MHz / 432)
 */
#include <stdio.h>
#include <string.h>
#include "xparameters.h"
#include "xuartps.h"
#include "xtime_l.h"

#define BAUD    115200u
#define ESC     0x1Bu

static XUartPs uart_mcu;   /* UART1 : EMIO -> PL (MCU) */
static XUartPs uart_pc;    /* UART0 : MIO 14/15 -> USB-UART */
static u32 bm, bp;         /* base addresses */

static void pc_puts(const char *s) { while (*s) XUartPs_SendByte(bp, (u8)*s++); }
static void pc_num(const char *k, unsigned v) { char b[48]; snprintf(b, sizeof b, "%s%u", k, v); pc_puts(b); }

static int uart_init(XUartPs *u, u16 id)
{
        XUartPs_Config *cfg = XUartPs_LookupConfig(id);
        if (cfg == NULL) return XST_FAILURE;
        if (XUartPs_CfgInitialize(u, cfg, cfg->BaseAddress) != XST_SUCCESS) return XST_FAILURE;
        XUartPs_SetBaudRate(u, BAUD);
        return XST_SUCCESS;
}

static u64 now_us(void) { XTime t; XTime_GetTime(&t); return (u64)t * 1000000u / COUNTS_PER_SECOND; }

/* drain MCU bytes for 'ms' milliseconds (optionally echo them to the PC) */
static void mcu_drain(unsigned ms, int show)
{
        u64 end = now_us() + (u64)ms * 1000u;
        while (now_us() < end)
                if (XUartPs_IsReceiveData(bm)) { u8 c = XUartPs_RecvByte(bm); if (show) XUartPs_SendByte(bp, c); }
}

static void mcu_send(const char *s) { while (*s) XUartPs_SendByte(bm, (u8)*s++); }

/* send n bytes, keep at most 8 in flight, compare echoes ; returns mismatches, *lost = missing */
static unsigned echo_run(unsigned n, unsigned *lost, u64 *us)
{
        u8 q[16]; unsigned qw = 0, qr = 0, sent = 0, bad = 0;
        u16 lfsr = 0xACE1u;
        u64 t0 = now_us(), last = t0;
        while (qr < n) {
                if (sent < n && qw - qr < 8u) {
                        u8 c;
                        do { lfsr = (u16)((lfsr >> 1) ^ (-(lfsr & 1u) & 0xB400u)); c = (u8)lfsr; } while (c == ESC);
                        XUartPs_SendByte(bm, c);
                        q[qw++ & 15u] = c; sent++;
                }
                if (XUartPs_IsReceiveData(bm)) {
                        u8 c = XUartPs_RecvByte(bm);
                        if (c != q[qr & 15u]) bad++;
                        qr++; last = now_us();
                }
                if (now_us() - last > 20000u) break;     /* 20 ms without a byte : stop */
        }
        *lost = n - qr;
        *us = now_us() - t0;
        return bad;
}

static void echo_begin(void) { mcu_send("echo\r"); mcu_drain(30, 0); }
static void echo_end(void)   { XUartPs_SendByte(bm, ESC); mcu_drain(30, 0); }

static void cmd_sweep(void)
{
        pc_puts("\r\n[sweep] PS-side baud vs MCU 115,412 (or 115,741) : 200 bytes each\r\n");
        echo_begin();
        for (u32 b = 109000u; b <= 122000u; b += 1000u) {
                unsigned lost; u64 us;
                XUartPs_SetBaudRate(&uart_mcu, b);
                mcu_drain(5, 0);
                unsigned bad = echo_run(200, &lost, &us);
                pc_num("[sweep] baud=", b); pc_num(" bad=", bad); pc_num(" lost=", lost);
                pc_puts((bad == 0 && lost == 0) ? " OK\r\n" : " FAIL\r\n");
                XUartPs_SetBaudRate(&uart_mcu, BAUD);   /* resync the MCU line between steps */
                mcu_drain(5, 0);
        }
        XUartPs_SetBaudRate(&uart_mcu, BAUD);
        echo_end();
        pc_puts("[sweep] done\r\n");
}

static void cmd_soak(unsigned n)
{
        unsigned lost; u64 us;
        if (n == 0) n = 100000u;
        pc_num("\r\n[soak] bytes=", n); pc_puts(" ...\r\n");
        echo_begin();
        unsigned bad = echo_run(n, &lost, &us);
        echo_end();
        pc_num("[soak] bad=", bad); pc_num(" lost=", lost);
        pc_num(" ms=", (unsigned)(us / 1000u));
        pc_puts((bad == 0 && lost == 0) ? " OK\r\n" : " FAIL\r\n");
}

static void run_cmd(char *s)
{
        unsigned v = 0;
        if (sscanf(s, "baud %u", &v) == 1) {
                int r = XUartPs_SetBaudRate(&uart_mcu, v);
                pc_num("\r\n[relay] UART1 baud=", v); pc_puts(r == XST_SUCCESS ? " set\r\n" : " rejected\r\n");
        } else if (!strncmp(s, "sweep", 5)) {
                cmd_sweep();
        } else if (sscanf(s, "soak %u", &v) >= 0 && !strncmp(s, "soak", 4)) {
                cmd_soak(v);
        } else {
                pc_puts("\r\n[relay] ~baud <n> | ~sweep | ~soak <n>\r\n");
        }
}

int main(void)
{
        if (uart_init(&uart_mcu, XPAR_PS7_UART_1_DEVICE_ID) != XST_SUCCESS ||
            uart_init(&uart_pc,  XPAR_PS7_UART_0_DEVICE_ID) != XST_SUCCESS) return 1;
        bm = uart_mcu.Config.BaseAddress;
        bp = uart_pc.Config.BaseAddress;

        pc_puts("\r\n[relay_lab] PS UART0 (USB) <-> UART1 (EMIO) <-> RV32I MCU , 115200 baud\r\n");
        pc_puts("[relay_lab] ~baud <n> | ~sweep | ~soak <n> ; press PL PB0 to reset the MCU\r\n");

        char cmd[32]; int incmd = 0; unsigned n = 0;
        for (;;) {
                if (XUartPs_IsReceiveData(bm)) XUartPs_SendByte(bp, XUartPs_RecvByte(bm));
                if (XUartPs_IsReceiveData(bp)) {
                        u8 c = XUartPs_RecvByte(bp);
                        if (!incmd && c == '~') { incmd = 1; n = 0; XUartPs_SendByte(bp, c); continue; }
                        if (incmd) {
                                if (c == '\r') { cmd[n] = 0; incmd = 0; run_cmd(cmd); }
                                else if (n < sizeof(cmd) - 1) { cmd[n++] = (char)c; XUartPs_SendByte(bp, c); }
                                continue;
                        }
                        XUartPs_SendByte(bm, c);
                }
        }
        return 0;
}
