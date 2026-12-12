`timescale 1ns / 1ps
// F6 - Overrun: a second byte arriving while the first is still unread
// (tvalid high, tready low) sets rx_overrun_error.
module tb_f6_overrun;
    localparam PRESCALE = 2;
    localparam BT = PRESCALE * 8 * 10;       // ns per bit
    reg clk = 0, rst = 1;
    wire s_tready;
    wire [7:0] m_tdata;  wire m_tvalid;  reg m_tready = 0;
    reg rxd = 1;         wire txd;
    wire tx_busy, rx_busy, rx_overrun_error, rx_frame_error;
    integer errors = 0, overruns = 0;

    uart dut (.clk(clk), .rst(rst),
        .s_axis_tdata(8'h00), .s_axis_tvalid(1'b0), .s_axis_tready(s_tready),
        .m_axis_tdata(m_tdata), .m_axis_tvalid(m_tvalid), .m_axis_tready(m_tready),
        .rxd(rxd), .txd(txd), .tx_busy(tx_busy), .rx_busy(rx_busy),
        .rx_overrun_error(rx_overrun_error), .rx_frame_error(rx_frame_error),
        .prescale(PRESCALE));

    always #5 clk = ~clk;
    always @(posedge clk) if (rx_overrun_error) overruns = overruns + 1;

    task drive_frame(input [7:0] b);
        integer k;
    begin
        rxd = 0; #(BT);
        for (k = 0; k < 8; k = k + 1) begin rxd = b[k]; #(BT); end
        rxd = 1; #(BT);
        #(BT * 2);
    end
    endtask

    initial begin
        $dumpfile("tb_f6_overrun.vcd"); $dumpvars(0, tb_f6_overrun);
        repeat (4) @(posedge clk); rst = 0; #(BT * 2);

        // 1. first byte, never read
        drive_frame(8'h11);
        if (m_tvalid !== 1'b1 || m_tdata !== 8'h11) begin errors = errors + 1; $display("FAIL: first byte not pending"); end
        if (overruns != 0) begin errors = errors + 1; $display("FAIL: overrun flagged after only one byte"); end

        // 2. second byte while first is unread -> overrun
        drive_frame(8'h22);
        if (overruns != 1) begin errors = errors + 1; $display("FAIL: expected 1 rx_overrun_error pulse, saw %0d", overruns); end
        else $display("  second byte while first unread -> rx_overrun_error asserted");

        // 3. drain the pending byte
        m_tready = 1; @(posedge clk); #1 @(posedge clk); #1; m_tready = 0;
        if (m_tvalid !== 1'b0) begin errors = errors + 1; $display("FAIL: tvalid still high after read"); end

        // 4. control: with the first byte read in time, no overrun
        drive_frame(8'h33);
        m_tready = 1; @(posedge clk); #1 @(posedge clk); #1; m_tready = 0;
        drive_frame(8'h44);
        m_tready = 1; @(posedge clk); #1 @(posedge clk); #1; m_tready = 0;
        if (overruns != 1) begin errors = errors + 1; $display("FAIL: spurious overrun when bytes were read in time (total %0d)", overruns); end

        if (errors == 0) $display("F6 OVERRUN: PASS");
        else             $display("F6 OVERRUN: FAIL (%0d errors)", errors);
        $finish;
    end
    initial begin #2000000; $display("F6 OVERRUN: FAIL (timeout)"); $finish; end
endmodule
