`timescale 1ns / 1ps
// F1 - Reset: after reset txd is high, tx_busy and rx_busy are low,
// and no stream output is valid. Also checked after a mid-frame reset.
module tb_f1_reset;
    localparam PRESCALE = 2;
    reg clk = 0, rst = 1;
    reg  [7:0] s_tdata = 0;  reg s_tvalid = 0;  wire s_tready;
    wire [7:0] m_tdata;      wire m_tvalid;     reg m_tready = 1;
    reg rxd = 1;             wire txd;
    wire tx_busy, rx_busy, rx_overrun_error, rx_frame_error;
    integer errors = 0;

    uart dut (.clk(clk), .rst(rst),
        .s_axis_tdata(s_tdata), .s_axis_tvalid(s_tvalid), .s_axis_tready(s_tready),
        .m_axis_tdata(m_tdata), .m_axis_tvalid(m_tvalid), .m_axis_tready(m_tready),
        .rxd(rxd), .txd(txd), .tx_busy(tx_busy), .rx_busy(rx_busy),
        .rx_overrun_error(rx_overrun_error), .rx_frame_error(rx_frame_error),
        .prescale(PRESCALE));

    always #5 clk = ~clk;

    task check_idle(input [255:0] label);
    begin
        if (txd !== 1'b1)      begin errors = errors + 1; $display("FAIL [%0s]: txd=%b, expected 1", label, txd); end
        if (tx_busy !== 1'b0)  begin errors = errors + 1; $display("FAIL [%0s]: tx_busy=%b, expected 0", label, tx_busy); end
        if (rx_busy !== 1'b0)  begin errors = errors + 1; $display("FAIL [%0s]: rx_busy=%b, expected 0", label, rx_busy); end
        if (m_tvalid !== 1'b0) begin errors = errors + 1; $display("FAIL [%0s]: m_axis_tvalid=%b, expected 0", label, m_tvalid); end
        if (rx_overrun_error !== 1'b0) begin errors = errors + 1; $display("FAIL [%0s]: overrun=%b", label, rx_overrun_error); end
        if (rx_frame_error !== 1'b0)   begin errors = errors + 1; $display("FAIL [%0s]: frame_err=%b", label, rx_frame_error); end
    end
    endtask

    integer i;
    initial begin
        $dumpfile("tb_f1_reset.vcd"); $dumpvars(0, tb_f1_reset);
        // --- power-up reset ---
        repeat (5) @(posedge clk);
        #1 check_idle("during reset");
        rst = 0;
        repeat (3) @(posedge clk);   // idle after reset
        #1;
        if (tx_busy !== 1'b0 || txd !== 1'b1) begin errors = errors + 1; $display("FAIL: idle after reset"); end

        // --- mid-activity reset: start a TX frame and an RX frame, then reset ---
        @(posedge clk); #1 s_tdata = 8'hA5; s_tvalid = 1;
        wait (s_tready && s_tvalid); @(posedge clk); #1 s_tvalid = 0;
        rxd = 0;                       // start bit on rxd
        repeat (40) @(posedge clk);    // well inside the frames
        #1;
        if (tx_busy !== 1'b1) begin errors = errors + 1; $display("FAIL: tx_busy never went high"); end
        rst = 1;
        repeat (2) @(posedge clk);
        rxd = 1;
        #1 check_idle("mid-frame reset");
        rst = 0;
        repeat (20) @(posedge clk); #1;
        check_idle("after release");

        if (errors == 0) $display("F1 RESET: PASS");
        else             $display("F1 RESET: FAIL (%0d errors)", errors);
        $finish;
    end
    initial begin #200000; $display("F1 RESET: FAIL (timeout)"); $finish; end
endmodule
