`timescale 1ns/1ps
// -----------------------------------------------------------------------------
// tb_lab : mcu_fpga_core #(.LAB(1)) + firmware d03_lab at board speed (expected values for the board lab)
//   clk_sys 50 MHz, clk_uart 48 MHz, host UART 115,200 baud (PS UART side)
//   host -> "lat" "err" "echo" (+ bytes, ESC) "stat" ; prints every received char
//   pin-to-pin latency je_rx (GPIO_OUT[1]) rise -> je_halt (GPIO_OUT[0]) rise : what the scope will show
// -----------------------------------------------------------------------------
module tb_lab;

reg             clkSys  = 1'b0;
reg             clkUart = 1'b0;
reg             locked  = 1'b0;
reg     [3:0]   btn     = 4'b0000;
reg     [3:0]   sw      = 4'b0000;
reg             host_tx = 1'b1;
wire            mcu_tx;
wire    [3:0]   led;
wire            je_tx, je_rx, je_halt;

always #10.000 clkSys  = ~clkSys;               // 50 MHz
always #10.417 clkUart = ~clkUart;              // 48 MHz

mcu_fpga_core #(.LAB(1)) dut (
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

// ---------------- pin-to-pin latency (scope view) ----------------
real    t_stim, d, dmin, dmax, dsum;
integer nlat = 0;
initial begin
        dmin = 1.0e9; dmax = 0.0; dsum = 0.0;
        forever begin
                @(posedge je_rx); t_stim = $realtime;
                @(posedge je_halt);
                d = $realtime - t_stim;
                if (d < dmin) dmin = d;
                if (d > dmax) dmax = d;
                dsum = dsum + d; nlat = nlat + 1;
        end
end

integer k;
initial begin
        $timeformat(-6, 1, " us", 10);
        #200  locked = 1'b1;
        wait_prompt;
        if (!$test$plusargs("NOLAT")) begin
        host_puts("lat", 3);    wait_prompt;
        $display("\n[TB] pin-to-pin je_rx^ -> je_halt^ : n=%0d min=%0.1f ns max=%0.1f ns avg=%0.1f ns (= %0.2f .. %0.2f cycles @ 20 ns)",
                 nlat, dmin, dmax, dsum / nlat, dmin / 20.0, dmax / 20.0);
        end
        host_puts("err", 3);    wait_prompt;
        host_puts("echo", 4);
        wait (nlog > 0 && log[7:0] == 8'h0a);
        #(MCU_BIT * 12);
        for (k = 0; k < 8; k = k + 1) host_putc(8'h41 + k);
        host_putc(8'h1b);       wait_prompt;
        host_puts("stat", 4);   wait_prompt;
        $display("\n[TB] done at %t , chars %0d", $realtime, nlog);
        $finish;
end

initial begin
        #200_000_000;
        $display("\n[TB] TIMEOUT : chars %0d", nlog);
        $finish;
end

endmodule
