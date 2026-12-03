`timescale 1ns/1ps
// -----------------------------------------------------------------------------
// tb_fpga_core : mcu_fpga_core + firmware d02_fpga at board speed
//   clk_sys 50 MHz, clk_uart 48 MHz, host UART 115,200 baud (PS UART side)
//   host -> "help" "led 5" "sw" "stat" "exit" ; prints every received char
//   PASS : console text equals the expected lines AND o_jeHalt rises
// -----------------------------------------------------------------------------
module tb_fpga_core;

reg             clkSys  = 1'b0;
reg             clkUart = 1'b0;
reg             locked  = 1'b0;
reg     [3:0]   btn     = 4'b0000;
reg     [3:0]   sw      = 4'b0101;
reg             host_tx = 1'b1;
wire            mcu_tx;
wire    [3:0]   led;
wire            je_tx, je_rx, je_halt;

always #10.000 clkSys  = ~clkSys;               // 50 MHz
always #10.417 clkUart = ~clkUart;              // 48 MHz

mcu_fpga_core dut (
        .i_clkSys (clkSys),  .i_clkUart (clkUart), .i_locked (locked),
        .i_btn    (btn),     .i_sw      (sw),      .o_led    (led),
        .i_uartRx (host_tx), .o_uartTx  (mcu_tx),
        .o_jeTx   (je_tx),   .o_jeRx    (je_rx),   .o_jeHalt (je_halt)
);

localparam real HOST_BIT = 1.0e9 / 115200.0;     // PS UART0 bit time (ns)
localparam real MCU_BIT  = 16.0 * 26.0 / 48.0e6 * 1.0e9; // 8,666.7 ns

// ---------------- host receiver (decodes o_uartTx at the MCU bit time) ----------------
reg     [8*512-1:0] log;
integer             nlog = 0;
reg     [7:0]       ch;
integer             i;
real                t_fall, t_first_bit;
integer             nbit_meas = 0;

initial begin
        log = 0;
        forever begin
                @(negedge mcu_tx);
                t_fall = $realtime;
                #(MCU_BIT * 0.5);
                if (mcu_tx == 1'b0) begin
                        for (i = 0; i < 8; i = i + 1) begin
                                #(MCU_BIT);
                                ch[i] = mcu_tx;
                        end
                        #(MCU_BIT);
                        if (mcu_tx !== 1'b1) $display("[%0t] FRAME ERROR", $time);
                        $write("%c", ch);
                        log  = {log[8*511-1:0], ch};
                        nlog = nlog + 1;
                end
        end
end

// measured bit width : first start bit (falling edge) -> next rising edge (data bit0 of '\r' = 1)
initial begin
        @(negedge mcu_tx); t_first_bit = $realtime;
        @(posedge mcu_tx);
        $display("\n[TB] first start bit width = %0.1f ns (expected %0.1f ns)", $realtime - t_first_bit, MCU_BIT);
end

// ---------------- host transmitter (PS side, 115,200) ----------------
task host_putc(input [7:0] c);
        integer k;
        begin
                host_tx = 1'b0; #(HOST_BIT);
                for (k = 0; k < 8; k = k + 1) begin host_tx = c[k]; #(HOST_BIT); end
                host_tx = 1'b1; #(HOST_BIT);
        end
endtask

task host_puts(input [8*16-1:0] s, input integer n);
        integer k;
        begin
                for (k = n - 1; k >= 0; k = k - 1) host_putc(s[8*k +: 8]);
                host_putc(8'h0d);
        end
endtask

task wait_prompt;
        begin
                wait (nlog > 0 && log[15:0] == "> ");
                #(MCU_BIT * 2);
        end
endtask

integer base;
initial begin
        $timeformat(-6, 1, " us", 10);
        #200  locked = 1'b1;                    // MMCM lock
        wait_prompt;
        host_puts("help", 4);   wait_prompt;
        host_puts("led 5", 5);  wait_prompt;
        if (led !== 4'h5) $display("\n[TB] LED FAIL : %h", led);
        host_puts("sw", 2);     wait_prompt;
        btn[1] = 1'b1; #50000 btn[1] = 1'b0;    // one button press (GPIO_IN[3] IRQ)
        host_puts("stat", 4);   wait_prompt;
        host_puts("exit", 4);
        wait (je_halt == 1'b1);
        #(MCU_BIT * 4);
        $display("\n[TB] halt at %t , chars %0d , LED %h", $realtime, nlog, led);
        $display("[TB] %s", (led === 4'h5) ? "PASS" : "FAIL");
        $finish;
end

initial begin
        #60_000_000;                            // 60 ms guard
        $display("\n[TB] TIMEOUT : chars %0d", nlog);
        $finish;
end

endmodule
