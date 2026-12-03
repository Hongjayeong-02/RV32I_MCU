`timescale 1ns/1ps
// -----------------------------------------------------------------------------
// mcu_fpga_core : CORE-5300 (XC7Z010) board wrapper around the ASIC mcu_top (RTL unchanged)
//   used as a Block Design module reference (design_1/core)
//
//   clocks : PL clk 50 MHz (U18) -> clk_wiz : clk_out1 = i_clkSys 50 MHz
//            clk_out2 = i_clkUart 48.01 MHz (firmware BAUDDIV 25 -> 115,412 baud)
//   reset  : MMCM locked AND NOT PL PB0 (V15) -> mcu_top i_rst_n (asynchronous ;
//            mcu_top / UART V4 have their own reset synchronizers)
//   GPIO   : i_gpioIn  = {PL PB1 (W15), SW[2:0]}  (firmware : bit 3 rising edge = button IRQ)
//            o_gpioOut -> LED[3:0]
//   UART   : o_uartTx -> PS UART1 RX (EMIO) ; PS UART1 TX (EMIO) -> i_uartRx
//            the PS relay program forwards UART1 <-> UART0 (MIO 14/15, JTAG/SERIAL USB)
//            SW3 = 1 : MCU RX held at idle (1) -> PL-only run without PS software
//            (bitstream from Vivado Hardware Manager, banner checked on the scope)
//   probes : CAMERA header (Select SW = CAMERA) : G15 = uartTx, M17 = uartRx, M18 = halt
// -----------------------------------------------------------------------------
module mcu_fpga_core (
        input   wire            i_clkSys,
        input   wire            i_clkUart,
        input   wire            i_locked,

        input   wire    [3:0]   i_btn,
        input   wire    [3:0]   i_sw,
        output  wire    [3:0]   o_led,

        input   wire            i_uartRx,
        output  wire            o_uartTx,

        output  wire            o_jeTx,
        output  wire            o_jeRx,
        output  wire            o_jeHalt
);

wire            w_rst_n = i_locked & ~i_btn[0];
wire            w_halt;
wire            w_rx    = i_sw[3] ? 1'b1 : i_uartRx;

mcu_top u_mcu (
        .i_clkSys       (i_clkSys),
        .i_clkUart      (i_clkUart),
        .i_rst_n        (w_rst_n),
        .i_uartRx       (w_rx),
        .o_uartTx       (o_uartTx),
        .i_gpioIn       ({i_btn[1], i_sw[2:0]}),
        .o_gpioOut      (o_led),
        .o_halt         (w_halt)
);

assign o_jeTx   = o_uartTx;
assign o_jeRx   = w_rx;
assign o_jeHalt = w_halt;

endmodule
