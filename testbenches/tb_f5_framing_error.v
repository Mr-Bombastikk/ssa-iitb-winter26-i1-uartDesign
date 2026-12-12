`timescale 1ns / 1ps
// F5 - Framing error: a frame with a low stop bit sets rx_frame_error
// (and is not delivered); a good frame does not set it.
module tb_f5_framing_error;
    localparam PRESCALE = 2;
    localparam BT = PRESCALE * 8 * 10;       // ns per bit
    reg clk = 0, rst = 1;
    wire s_tready;
    wire [7:0] m_tdata;  wire m_tvalid;
    reg rxd = 1;         wire txd;
    wire tx_busy, rx_busy, rx_overrun_error, rx_frame_error;
    integer errors = 0, frame_errs = 0, good = 0;

    uart dut (.clk(clk), .rst(rst),
        .s_axis_tdata(8'h00), .s_axis_tvalid(1'b0), .s_axis_tready(s_tready),
        .m_axis_tdata(m_tdata), .m_axis_tvalid(m_tvalid), .m_axis_tready(1'b1),
        .rxd(rxd), .txd(txd), .tx_busy(tx_busy), .rx_busy(rx_busy),
        .rx_overrun_error(rx_overrun_error), .rx_frame_error(rx_frame_error),
        .prescale(PRESCALE));

    always #5 clk = ~clk;

    // rx_frame_error is a 1-clock pulse: count pulses
    always @(posedge clk) begin
        if (rx_frame_error) frame_errs = frame_errs + 1;
        if (m_tvalid)       good = good + 1;
    end

    // stop_low=1: stop bit is low when sampled (at mid-bit). The line is
    // released back to idle 3/4 into the stop bit so the receiver does not
    // mistake the remaining low level for a new start bit.
    task drive_frame(input [7:0] b, input stop_low);
        integer k;
    begin
        rxd = 0; #(BT);
        for (k = 0; k < 8; k = k + 1) begin rxd = b[k]; #(BT); end
        if (stop_low) begin rxd = 0; #(BT * 3 / 4); rxd = 1; #(BT / 4); end
        else          begin rxd = 1; #(BT); end
        #(BT * 3);                                // idle gap
    end
    endtask

    initial begin
        $dumpfile("tb_f5_framing_error.vcd"); $dumpvars(0, tb_f5_framing_error);
        repeat (4) @(posedge clk); rst = 0; #(BT * 2);

        // 1. good frame: no error
        drive_frame(8'hC3, 0);
        if (frame_errs != 0) begin errors = errors + 1; $display("FAIL: frame error on a good frame"); end
        if (good != 1)       begin errors = errors + 1; $display("FAIL: good frame not received"); end

        // 2. bad stop bit: frame error flagged, byte discarded
        drive_frame(8'h96, 1);
        if (frame_errs != 1) begin errors = errors + 1; $display("FAIL: expected 1 rx_frame_error pulse, saw %0d", frame_errs); end
        else $display("  low stop bit -> rx_frame_error asserted");
        if (good != 1)       begin errors = errors + 1; $display("FAIL: bad frame was delivered on stream output"); end

        // 3. receiver recovers and takes the next good frame
        drive_frame(8'h2D, 0);
        if (frame_errs != 1) begin errors = errors + 1; $display("FAIL: extra frame error after recovery"); end
        if (good != 2)       begin errors = errors + 1; $display("FAIL: receiver did not recover after framing error"); end
        else $display("  receiver recovered, next good frame received");

        // 4. all-zero data with low stop (break-like)
        drive_frame(8'h00, 1);
        if (frame_errs != 2) begin errors = errors + 1; $display("FAIL: expected 2nd rx_frame_error, saw %0d", frame_errs); end

        if (errors == 0) $display("F5 FRAMING ERROR: PASS");
        else             $display("F5 FRAMING ERROR: FAIL (%0d errors)", errors);
        $finish;
    end
    initial begin #2000000; $display("F5 FRAMING ERROR: FAIL (timeout)"); $finish; end
endmodule
