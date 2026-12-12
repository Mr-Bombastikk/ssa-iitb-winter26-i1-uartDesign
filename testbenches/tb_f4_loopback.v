`timescale 1ns / 1ps
// F4 - Loopback: txd wired to rxd; 256 random bytes sent and received with
// 0 mismatches.
module tb_f4_loopback;
    localparam PRESCALE = 3;
    localparam N = 256;
    reg clk = 0, rst = 1;
    reg  [7:0] s_tdata = 0;  reg s_tvalid = 0;  wire s_tready;
    wire [7:0] m_tdata;      wire m_tvalid;
    wire line;                                   // txd looped back into rxd
    wire tx_busy, rx_busy, rx_overrun_error, rx_frame_error;

    uart dut (.clk(clk), .rst(rst),
        .s_axis_tdata(s_tdata), .s_axis_tvalid(s_tvalid), .s_axis_tready(s_tready),
        .m_axis_tdata(m_tdata), .m_axis_tvalid(m_tvalid), .m_axis_tready(1'b1),
        .rxd(line), .txd(line), .tx_busy(tx_busy), .rx_busy(rx_busy),
        .rx_overrun_error(rx_overrun_error), .rx_frame_error(rx_frame_error),
        .prescale(PRESCALE));

    always #5 clk = ~clk;

    reg [7:0] sent [0:N-1];
    integer n_sent = 0, n_recv = 0, mismatches = 0, flag_errors = 0;
    integer seed = 32'hC0FFEE, i;

    // transmitter: back-to-back AXI-stream writes
    initial begin
        for (i = 0; i < N; i = i + 1) sent[i] = $random(seed);
        repeat (4) @(posedge clk); rst = 0; repeat (4) @(posedge clk);
        for (i = 0; i < N; i = i + 1) begin
            #1 s_tdata = sent[i]; s_tvalid = 1;
            @(posedge clk);
            while (!s_tready) @(posedge clk);
            n_sent = n_sent + 1;
        end
        #1 s_tvalid = 0;
    end

    // receiver / scoreboard
    always @(posedge clk) begin
        if (!rst) begin
            if (m_tvalid) begin
                if (n_recv < N && m_tdata !== sent[n_recv]) begin
                    mismatches = mismatches + 1;
                    $display("MISMATCH #%0d: sent 0x%02h, got 0x%02h", n_recv, sent[n_recv], m_tdata);
                end
                n_recv = n_recv + 1;
            end
            if (rx_frame_error || rx_overrun_error) flag_errors = flag_errors + 1;
        end
    end

    initial begin
        $dumpfile("tb_f4_loopback.vcd"); $dumpvars(0, tb_f4_loopback);
        wait (n_recv >= N);
        repeat (200) @(posedge clk);
        $display("sent=%0d received=%0d mismatches=%0d error_flags=%0d", n_sent, n_recv, mismatches, flag_errors);
        if (n_recv == N && n_sent == N && mismatches == 0 && flag_errors == 0)
            $display("F4 LOOPBACK: PASS");
        else $display("F4 LOOPBACK: FAIL");
        $finish;
    end
    initial begin #20000000; $display("F4 LOOPBACK: FAIL (timeout, received %0d/%0d)", n_recv, N); $finish; end
endmodule
