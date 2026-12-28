`timescale 1ns / 1ps

module tb_dwc;

    localparam int WIDTH       = 112;
    localparam int CHANNELS    = 32;
    localparam int SHIFT_SCALE = 8;
    localparam int IN_BYTES    = CHANNELS * (13 + WIDTH * WIDTH);
    localparam int OUT_BYTES   = CHANNELS * (WIDTH * WIDTH);

    logic        axi_clk;
    logic        axi_reset_n;
    logic [7:0]  s_axis_tdata;
    logic        s_axis_tvalid;
    logic        s_axis_tready;
    logic [7:0]  m_axis_tdata;
    logic        m_axis_tvalid;
    logic        m_axis_tready;
    logic        o_intr;

    logic [7:0] mem_in     [0:IN_BYTES-1];
    logic [7:0] mem_golden [0:OUT_BYTES-1];

    dwc_top #(
        .WIDTH       (WIDTH),
        .CHANNELS    (CHANNELS),
        .SHIFT_SCALE (SHIFT_SCALE)
    ) dut (
        .axi_clk       (axi_clk),
        .axi_reset_n   (axi_reset_n),
        .s_axis_tdata  (s_axis_tdata),
        .s_axis_tvalid (s_axis_tvalid),
        .s_axis_tready (s_axis_tready),
        .m_axis_tdata  (m_axis_tdata),
        .m_axis_tvalid (m_axis_tvalid),
        .m_axis_tready (m_axis_tready),
        .o_intr        (o_intr)
    );

    initial axi_clk = 1'b0;
    always #5 axi_clk = ~axi_clk;

    int   in_idx    = 0;
    int   out_idx   = 0;
    int   err_cnt   = 0;
    int   cycle_cnt = 0;
    logic counting  = 1'b0;

    always_ff @(posedge axi_clk) begin
        if (counting) cycle_cnt <= cycle_cnt + 1;
    end

    initial begin
        $readmemh("input_stream.hex", mem_in);
        $readmemh("golden_output.hex", mem_golden);

        axi_reset_n   = 1'b0;
        s_axis_tdata  = 8'd0;
        s_axis_tvalid = 1'b0;
        m_axis_tready = 1'b1;

        #120;
        axi_reset_n   = 1'b1;
        s_axis_tvalid = 1'b1;
        s_axis_tdata  = mem_in[0];
        counting      = 1'b1;

        $display("[INFO] Starting simulation: streaming %0d bytes across %0d channels...", IN_BYTES, CHANNELS);

        while (in_idx < IN_BYTES) begin
            @(posedge axi_clk);
            if (s_axis_tvalid && s_axis_tready) begin
                if (in_idx + 1 < IN_BYTES) begin
                    s_axis_tdata <= mem_in[in_idx + 1];
                    in_idx       <= in_idx + 1;
                end else begin
                    s_axis_tvalid <= 1'b0;
                    in_idx        <= in_idx + 1;
                end
            end
        end
    end

    always_ff @(posedge axi_clk) begin
        if (axi_reset_n && m_axis_tvalid && m_axis_tready) begin
            if (m_axis_tdata !== mem_golden[out_idx]) begin
                if (err_cnt < 15) begin
                    $display("[ERROR] Mismatch at pixel %0d (Channel %0d): RTL = 0x%02h (%0d), Golden = 0x%02h (%0d)",
                             out_idx, out_idx / (WIDTH * WIDTH),
                             m_axis_tdata, $signed(m_axis_tdata),
                             mem_golden[out_idx], $signed(mem_golden[out_idx]));
                end
                err_cnt <= err_cnt + 1;
            end
            out_idx <= out_idx + 1;
        end
    end

    initial begin
        wait (axi_reset_n == 1'b1);
        wait (o_intr == 1'b1);
        counting = 1'b0;

        repeat (10) @(posedge axi_clk);

        $display("=================================================================");
        $display("   DWC SIMULATION VERIFICATION REPORT (112x112x32, K=3x3, Pad=1) ");
        $display("=================================================================");
        $display(" - Input bytes sent:        %0d / %0d bytes", in_idx, IN_BYTES);
        $display(" - Output pixels received:  %0d / %0d pixels", out_idx, OUT_BYTES);
        $display(" - Total bit mismatches:    %0d errors", err_cnt);
        $display(" - Total clock cycles:      %0d cycles", cycle_cnt);
        $display(" - Execution time (@100MHz): %0.4f ms", (cycle_cnt * 10.0) / 1_000_000.0);
        $display("-----------------------------------------------------------------");
        if (err_cnt == 0 && out_idx == OUT_BYTES)
            $display(" => RESULT: PASS 100%% (BIT-EXACT MATCH WITH GOLDEN MODEL)");
        else
            $display(" => RESULT: FAIL (SYNCHRONIZATION MISMATCH DETECTED)");
        $display("=================================================================");
        $finish;
    end

endmodule
