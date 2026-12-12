`timescale 1ns / 1ps
// F2 - Transmit one byte: txd shows a start bit, 8 data bits LSB first and a
// stop bit, each lasting prescale*8 clocks.
module tb_f2_tx_one_byte;
    localparam PRESCALE = 2;
    localparam BIT_CLKS = PRESCALE * 8;      // clocks per bit
    localparam CLK_PER  = 10;                // ns
    localparam BT       = BIT_CLKS * CLK_PER;
    reg clk = 0, rst = 1;
    reg  [7:0] s_tdata = 0;  reg s_tvalid = 0;  wire s_tready;
    wire [7:0] m_tdata;      wire m_tvalid;
    reg rxd = 1;             wire txd;
    wire tx_busy, rx_busy, rx_overrun_error, rx_frame_error;
    integer errors = 0;

    uart dut (.clk(clk), .rst(rst),
        .s_axis_tdata(s_tdata), .s_axis_tvalid(s_tvalid), .s_axis_tready(s_tready),
        .m_axis_tdata(m_tdata), .m_axis_tvalid(m_tvalid), .m_axis_tready(1'b1),
        .rxd(rxd), .txd(txd), .tx_busy(tx_busy), .rx_busy(rx_busy),
        .rx_overrun_error(rx_overrun_error), .rx_frame_error(rx_frame_error),
        .prescale(PRESCALE));

    always #(CLK_PER/2) clk = ~clk;

    // Send one byte over the AXI-stream input
    task send(input [7:0] b);
    begin
        @(posedge clk); #1 s_tdata = b; s_tvalid = 1;
        @(posedge clk);
        while (!s_tready) @(posedge clk);
        #1 s_tvalid = 0;
    end
    endtask

    // Watch txd: find start bit, check every bit's value and exact duration
    task expect_frame(input [7:0] b);
        integer k, bad, n;
        time t0;
        reg exp;
    begin
        bad = 0;
        // wait for start-bit falling edge (with timeout)
        n = 0;
        while (txd !== 1'b0 && n < 1000) begin @(posedge clk); n = n + 1; end
        if (txd !== 1'b0) begin errors = errors + 1; $display("FAIL: no start bit for 0x%02h", b); end
        else begin
            t0 = $time;
            for (k = 0; k < 10; k = k + 1) begin
                exp = (k == 0) ? 1'b0 : (k == 9) ? 1'b1 : b[k-1];
                // 1 clock after the bit begins and 1 clock before it ends
                #(t0 + k*BT + CLK_PER - $time);
                if (txd !== exp) begin bad = bad + 1;
                    $display("FAIL: 0x%02h bit slot %0d start: txd=%b exp=%b", b, k, txd, exp); end
                #(t0 + (k+1)*BT - CLK_PER - $time);
                if (txd !== exp) begin bad = bad + 1;
                    $display("FAIL: 0x%02h bit slot %0d end: txd=%b exp=%b", b, k, txd, exp); end
                if (tx_busy !== 1'b1 && k < 9) begin bad = bad + 1; $display("FAIL: tx_busy low mid-frame"); end
            end
            errors = errors + bad;
            if (bad == 0) $display("  byte 0x%02h: start/8 data (LSB first)/stop OK, %0d clocks per bit", b, BIT_CLKS);
        end
    end
    endtask

    // Precise edge-interval check: 0x55 toggles on every bit boundary
    time last_edge; integer edges; reg track = 0;
    always @(txd) if (track) begin
        if (edges > 0 && ($time - last_edge) != BT) begin
            errors = errors + 1;
            $display("FAIL: txd interval %0t ns, expected %0d ns", $time - last_edge, BT);
        end
        last_edge = $time; edges = edges + 1;
    end

    initial begin
        $dumpfile("tb_f2_tx_one_byte.vcd"); $dumpvars(0, tb_f2_tx_one_byte);
        repeat (4) @(posedge clk); rst = 0; repeat (4) @(posedge clk);

        // exact-interval check using 0x55 (edge on every boundary, start..bit7 and stop)
        edges = 0; track = 1;
        fork send(8'h55); expect_frame(8'h55); join
        repeat (BIT_CLKS * 3) @(posedge clk);
        track = 0;
        if (edges != 10) begin errors = errors + 1; $display("FAIL: expected 10 txd edges for 0x55, saw %0d", edges); end

        fork send(8'hA5); expect_frame(8'hA5); join
        repeat (BIT_CLKS * 3) @(posedge clk);
        fork send(8'h01); expect_frame(8'h01); join
        repeat (BIT_CLKS * 3) @(posedge clk);
        fork send(8'h80); expect_frame(8'h80); join
        repeat (BIT_CLKS * 3) @(posedge clk);
        fork send(8'h00); expect_frame(8'h00); join
        repeat (BIT_CLKS * 3) @(posedge clk);
        fork send(8'hFF); expect_frame(8'hFF); join
        repeat (BIT_CLKS * 3) @(posedge clk);

        if (txd !== 1'b1 || tx_busy !== 1'b0) begin errors = errors + 1; $display("FAIL: line not idle after frame"); end

        if (errors == 0) $display("F2 TRANSMIT ONE BYTE: PASS");
        else             $display("F2 TRANSMIT ONE BYTE: FAIL (%0d errors)", errors);
        $finish;
    end
    initial begin #2000000; $display("F2 TRANSMIT ONE BYTE: FAIL (timeout)"); $finish; end
endmodule
