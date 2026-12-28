`timescale 1ns / 1ps
module spatialControl #(
    parameter int WIDTH       = 112,
    parameter int SHIFT_SCALE = 8
)(
    input  logic               i_clk,
    input  logic               i_rst,
    input  logic               i_start_ch,
    output logic               o_ch_done,
    input  logic [71:0]        i_weight_bus,
    input  logic signed [31:0] i_bias,
    input  logic signed [7:0]  i_pixel_data,
    input  logic               i_valid,
    output logic               o_stream_en,
    output logic signed [7:0]  o_feature_data,
    output logic               o_feature_valid
);

    localparam int TOTAL_PIXELS = WIDTH * WIDTH;
    localparam int PREFILL_CNT  = 2 * WIDTH;

    typedef enum logic [1:0] {
        I0_IDLE      = 2'b00,
        I1_STREAM    = 2'b01,
        I2_FLUSH_PAD = 2'b10
    } state_t;

    state_t state, next_state;

    logic [13:0] in_cnt, out_cnt;
    logic [6:0]  col_cnt, row_cnt;
    logic        clr_all, lb_wr_en, mac_en;

    always_ff @(posedge i_clk) begin
        if (i_rst) state <= I0_IDLE;
        else       state <= next_state;
    end

    always_comb begin
        next_state  = state;
        clr_all     = 1'b0;
        lb_wr_en    = 1'b0;
        mac_en      = 1'b0;
        o_stream_en = 1'b0;
        o_ch_done   = 1'b0;

        case (state)
            I0_IDLE: begin
                clr_all = 1'b1;
                if (i_start_ch) next_state = I1_STREAM;
            end

            I1_STREAM: begin
                o_stream_en = 1'b1;
                lb_wr_en    = i_valid;
                mac_en      = (in_cnt >= PREFILL_CNT) && i_valid;
                if ((in_cnt == TOTAL_PIXELS - 1) && i_valid)
                    next_state = I2_FLUSH_PAD;
            end

            I2_FLUSH_PAD: begin
                o_stream_en = 1'b0;
                lb_wr_en    = 1'b0;
                mac_en      = 1'b1;
                if (out_cnt == TOTAL_PIXELS - 1) begin
                    o_ch_done  = 1'b1;
                    next_state = I0_IDLE;
                end
            end

            default: next_state = I0_IDLE;
        endcase
    end

    always_ff @(posedge i_clk) begin
        if (i_rst || clr_all) begin
            in_cnt  <= 14'd0;
            out_cnt <= 14'd0;
            col_cnt <= 7'd0;
            row_cnt <= 7'd0;
        end else begin
            if (lb_wr_en) in_cnt <= in_cnt + 14'd1;
            if (mac_en) begin
                out_cnt <= out_cnt + 14'd1;
                if (col_cnt == WIDTH - 1) begin
                    col_cnt <= 7'd0;
                    row_cnt <= row_cnt + 7'd1;
                end else begin
                    col_cnt <= col_cnt + 7'd1;
                end
            end
        end
    end

    logic [1:0]  wr_lb_sel, rd_lb_sel;
    logic [6:0]  wr_col_cnt;
    logic [3:0]  lb_wr_valid, lb_rd_en;
    logic signed [23:0] lb_out [0:3];

    always_ff @(posedge i_clk) begin
        if (i_rst || clr_all) begin
            wr_lb_sel  <= 2'd0;
            wr_col_cnt <= 7'd0;
        end else if (lb_wr_en) begin
            if (wr_col_cnt == WIDTH - 1) begin
                wr_col_cnt <= 7'd0;
                wr_lb_sel  <= wr_lb_sel + 2'd1;
            end else begin
                wr_col_cnt <= wr_col_cnt + 7'd1;
            end
        end
    end

    always_ff @(posedge i_clk) begin
        if (i_rst || clr_all)
            rd_lb_sel <= 2'd0;
        else if (mac_en && (col_cnt == WIDTH - 1))
            rd_lb_sel <= rd_lb_sel + 2'd1;
    end

    always_comb begin
        lb_wr_valid = 4'b0000;
        if (lb_wr_en) lb_wr_valid[wr_lb_sel] = 1'b1;

        lb_rd_en = 4'b0000;
        if (mac_en) begin
            case (rd_lb_sel)
                2'd0: lb_rd_en = 4'b1011;
                2'd1: lb_rd_en = 4'b0111;
                2'd2: lb_rd_en = 4'b1110;
                2'd3: lb_rd_en = 4'b1101;
            endcase
        end
    end

    genvar k;
    generate
        for (k = 0; k < 4; k++) begin : gen_lb
            lineBuffer #(.WIDTH(WIDTH)) u_lb (
                .i_clk        (i_clk),
                .i_rst        (i_rst || clr_all),
                .i_data       (i_pixel_data),
                .i_data_valid (lb_wr_valid[k]),
                .i_rd_data    (lb_rd_en[k]),
                .o_data       (lb_out[k])
            );
        end
    endgenerate

    logic [71:0] win_raw;
    always_comb begin
        case (rd_lb_sel)
            2'd0: win_raw = {lb_out[3], lb_out[0], lb_out[1]};
            2'd1: win_raw = {lb_out[0], lb_out[1], lb_out[2]};
            2'd2: win_raw = {lb_out[1], lb_out[2], lb_out[3]};
            2'd3: win_raw = {lb_out[2], lb_out[3], lb_out[0]};
        endcase
    end

    logic pad_top, pad_bot, pad_left, pad_right;
    assign pad_top   = (row_cnt == 7'd0);
    assign pad_bot   = (row_cnt == WIDTH - 1);
    assign pad_left  = (col_cnt == 7'd0);
    assign pad_right = (col_cnt == WIDTH - 1);

    logic [7:0] w_raw [0:8];
    logic [7:0] w_pad [0:8];

    always_comb begin
        w_raw[0] = win_raw[71:64]; w_raw[1] = win_raw[63:56]; w_raw[2] = win_raw[55:48];
        w_raw[3] = win_raw[47:40]; w_raw[4] = win_raw[39:32]; w_raw[5] = win_raw[31:24];
        w_raw[6] = win_raw[23:16]; w_raw[7] = win_raw[15:8];  w_raw[8] = win_raw[7:0];

        w_pad[0] = (pad_top || pad_left)  ? 8'd0 : w_raw[0];
        w_pad[1] = (pad_top)              ? 8'd0 : w_raw[1];
        w_pad[2] = (pad_top || pad_right) ? 8'd0 : w_raw[2];
        w_pad[3] = (pad_left)             ? 8'd0 : w_raw[3];
        w_pad[4] = w_raw[4];
        w_pad[5] = (pad_right)            ? 8'd0 : w_raw[5];
        w_pad[6] = (pad_bot || pad_left)  ? 8'd0 : w_raw[6];
        w_pad[7] = (pad_bot)              ? 8'd0 : w_raw[7];
        w_pad[8] = (pad_bot || pad_right) ? 8'd0 : w_raw[8];
    end

    logic [71:0] pad_win_bus;
    assign pad_win_bus = {w_pad[8], w_pad[7], w_pad[6],
                          w_pad[5], w_pad[4], w_pad[3],
                          w_pad[2], w_pad[1], w_pad[0]};

    conv_dwc #(.SHIFT_SCALE(SHIFT_SCALE)) u_conv (
        .i_clk          (i_clk),
        .i_pixel_data   (pad_win_bus),
        .i_weight_bus   (i_weight_bus),
        .i_bias         (i_bias),
        .o_feature_data (o_feature_data)
    );

    logic v1, v2, v3;
    always_ff @(posedge i_clk) begin
        if (i_rst) begin
            v1              <= 1'b0;
            v2              <= 1'b0;
            v3 <= 1'b0;
            o_feature_valid <= 1'b0;
        end else begin
            v1              <= mac_en;
            v2              <= v1;
            v3 <= v2;
            o_feature_valid <= v3;
        end
    end

endmodule
