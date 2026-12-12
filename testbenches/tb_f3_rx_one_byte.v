`timescale 1ns / 1ps
// F3 - Receive one byte: a good frame on rxd appears on the stream output
// with the right data (no error flags raised).
module tb_f3_rx_one_byte;
    localparam PRESCALE = 2;
    localparam BT = PRESCALE * 8 * 10;       // ns per bit
    reg clk = 0, rst = 1;
    wire s_tready;
    wire [7:0] m_tdata;  wire m_tvalid;  reg m_tready = 1;
    reg rxd = 1;         wire txd;
    wire tx_busy, rx_busy, rx_overrun_error, rx_frame_error;
    integer errors = 0, got = 0;
    reg [7:0] got_data;

    uart dut (.clk(clk), .rst(rst),
        .s_axis_tdata(8'h00), .s_axis_tvalid(1'b0), .s_axis_tready(s_tready),
        .m_axis_tdata(m_tdata), .m_axis_tvalid(m_tvalid), .m_axis_tready(m_tready),
        .rxd(rxd), .txd(txd), .tx_busy(tx_busy), .rx_busy(rx_busy),
        .rx_overrun_error(rx_overrun_error), .rx_frame_error(rx_frame_error),
        .prescale(PRESCALE));

    always #5 clk = ~clk;

    // capture stream output and watch error flags
    always @(posedge clk) begin
        if (m_tvalid && m_tready) begin got = got + 1; got_data = m_tdata; end
        if (rx_frame_error)   begin errors = errors + 1; $display("FAIL: unexpected frame error"); end
        if (rx_overrun_error) begin errors = errors + 1; $display("FAIL: unexpected overrun error"); end
    end

    task drive_frame(input [7:0] b);
        integer k;
    begin
        rxd = 0; #(BT);                          // start
        for (k = 0; k < 8; k = k + 1) begin rxd = b[k]; #(BT); end  // LSB first
        rxd = 1; #(BT);                          // stop
    end
    endtask

    task rx_test(input [7:0] b);
        integer before;
    begin
        before = got;
        drive_frame(b);
        repeat (4) @(posedge clk); #1;
        if (got != before + 1) begin errors = errors + 1; $display("FAIL: 0x%02h: %0d bytes received, expected 1", b, got - before); end
        else if (got_data !== b) begin errors = errors + 1; $display("FAIL: sent 0x%02h, received 0x%02h", b, got_data); end
        else $display("  sent 0x%02h, received 0x%02h OK", b, got_data);
        #(BT * 2);                               // idle gap
    end
    endtask

    initial begin
        $dumpfile("tb_f3_rx_one_byte.vcd"); $dumpvars(0, tb_f3_rx_one_byte);
        repeat (4) @(posedge clk); rst = 0; #(BT * 2);
        rx_test(8'hA5);
        rx_test(8'h3C);
        rx_test(8'h01);
        rx_test(8'h80);
        rx_test(8'h00);
        rx_test(8'hFF);

        // tready low: data must be held until read
        m_tready = 0;
        drive_frame(8'h5A); repeat (4) @(posedge clk); #1;
        if (!(m_tvalid === 1'b1 && m_tdata === 8'h5A)) begin errors = errors + 1; $display("FAIL: data not held while tready=0"); end
        repeat (20) @(posedge clk); #1;
        if (!(m_tvalid === 1'b1 && m_tdata === 8'h5A)) begin errors = errors + 1; $display("FAIL: data not stable while tready=0"); end
        m_tready = 1; @(posedge clk); #1 @(posedge clk); #1;
        if (m_tvalid !== 1'b0) begin errors = errors + 1; $display("FAIL: tvalid stuck after read"); end

        if (errors == 0) $display("F3 RECEIVE ONE BYTE: PASS");
        else             $display("F3 RECEIVE ONE BYTE: FAIL (%0d errors)", errors);
        $finish;
    end
    initial begin #2000000; $display("F3 RECEIVE ONE BYTE: FAIL (timeout)"); $finish; end
endmodule
