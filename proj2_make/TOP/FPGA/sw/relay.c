/* relay.c : PS UART0 (MIO 14/15 -> JTAG/UART USB, Tera Term) <-> PS UART1 (EMIO) <-> RV32I MCU in the PL
 *   CORE-5300 (XC7Z010) , Vitis 2022.2 standalone
 *   - the board manual : USB serial = UART0 on MIO 14/15 , PS clock 33.3333 MHz
 *   - both UARTs 115,200 8N1 (MCU side : 48 MHz / (16 x 26) = 115,385 baud, +0.16 %)
 *   - polling, byte by byte, both directions
 *   - press PL PB0 (V15, MCU reset) after this program starts : the MCU banner is printed
 *     right after reset, and the relay must already be running to catch it
 */
#include "xparameters.h"
#include "xuartps.h"

#define BAUD 115200u

static XUartPs uart_mcu;   /* UART1 : EMIO -> PL (MCU) */
static XUartPs uart_pc;    /* UART0 : MIO 14/15 -> USB-UART */

static void pc_puts(const char *s)          /* no BSP stdout dependency */
{
        while (*s) XUartPs_SendByte(uart_pc.Config.BaseAddress, (u8)*s++);
}

static int uart_init(XUartPs *u, u16 id)
{
        XUartPs_Config *cfg = XUartPs_LookupConfig(id);
        if (cfg == NULL) return XST_FAILURE;
        if (XUartPs_CfgInitialize(u, cfg, cfg->BaseAddress) != XST_SUCCESS) return XST_FAILURE;
        XUartPs_SetBaudRate(u, BAUD);
        return XST_SUCCESS;
}

int main(void)
{
        if (uart_init(&uart_mcu, XPAR_PS7_UART_1_DEVICE_ID) != XST_SUCCESS ||
            uart_init(&uart_pc,  XPAR_PS7_UART_0_DEVICE_ID) != XST_SUCCESS) {
                return 1;
        }

        pc_puts("\r\n[relay] PS UART0 (USB) <-> UART1 (EMIO) <-> RV32I MCU , 115200 baud\r\n");
        pc_puts("[relay] press PL PB0 to reset the MCU\r\n");

        const u32 base_mcu = uart_mcu.Config.BaseAddress;
        const u32 base_pc  = uart_pc.Config.BaseAddress;

        for (;;) {
                if (XUartPs_IsReceiveData(base_mcu)) {           /* MCU -> PC */
                        XUartPs_SendByte(base_pc, XUartPs_RecvByte(base_mcu));
                }
                if (XUartPs_IsReceiveData(base_pc)) {            /* PC -> MCU */
                        u8 c = XUartPs_RecvByte(base_pc);
                        XUartPs_SendByte(base_mcu, c);
                }
        }
        return 0;
}
