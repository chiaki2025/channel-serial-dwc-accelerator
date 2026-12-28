`timescale 1ns / 1ps

module channelControl #(
    parameter int CHANNELS = 32
)(
    input  logic               i_clk,
    input  logic               i_rst,
    input  logic               i_bus_valid,
    input  logic [7:0]         i_data,
    input  logic               i_valid,
    output logic               o_load_w_en,
    output logic               o_start_ch,
    input  logic               i_ch_done,
    output logic [71:0]        o_weight_bus,
    output logic signed [31:0] o_bias,
    output logic               o_intr
);

    typedef enum logic [1:0] {
        S0_IDLE       = 2'b00,
        S1_LOAD_PARAM = 2'b01,
        S2_PROCESS_CH = 2'b10
    } top_state_t;

    top_state_t state, next_state;

    logic [3:0] param_cnt;
    logic [5:0] ch_cnt;
    logic       clr_all, clr_param, inc_param, inc_ch;

    always_ff @(posedge i_clk) begin
        if (i_rst) state <= S0_IDLE;
        else       state <= next_state;
    end

    always_comb begin
        next_state  = state;
        clr_all     = 1'b0;
        clr_param   = 1'b0;
        inc_param   = 1'b0;
        inc_ch      = 1'b0;
        o_load_w_en = 1'b0;
        o_start_ch  = 1'b0;
        o_intr      = 1'b0;

        case (state)
            S0_IDLE: begin
                clr_all = 1'b1;
                if (i_bus_valid) next_state = S1_LOAD_PARAM;
            end

            S1_LOAD_PARAM: begin
                o_load_w_en = 1'b1;
                if (i_valid) begin
                    if (param_cnt == 4'd12) begin
                        clr_param  = 1'b1;
                        o_start_ch = 1'b1;
                        next_state = S2_PROCESS_CH;
                    end else begin
                        inc_param = 1'b1;
                    end
                end
            end

            S2_PROCESS_CH: begin
                if (i_ch_done) begin
                    if (ch_cnt == CHANNELS - 1) begin
                        o_intr     = 1'b1;
                        next_state = S0_IDLE;
                    end else begin
                        inc_ch     = 1'b1;
                        next_state = S1_LOAD_PARAM;
                    end
                end
            end

            default: next_state = S0_IDLE;
        endcase
    end

    logic signed [7:0] weight_reg [0:8];
    logic [31:0]       bias_raw;

    always_ff @(posedge i_clk) begin
        if (i_rst || clr_all) begin
            param_cnt <= 4'd0;
            ch_cnt    <= 6'd0;
            for (int i = 0; i < 9; i++) weight_reg[i] <= 8'sd0;
            bias_raw  <= 32'd0;
        end else begin
            if (clr_param)      param_cnt <= 4'd0;
            else if (inc_param) param_cnt <= param_cnt + 4'd1;

            if (inc_ch) ch_cnt <= ch_cnt + 6'd1;

            if (o_load_w_en && i_valid) begin
                case (param_cnt)
                    4'd0:  weight_reg[0]   <= signed'(i_data);
                    4'd1:  weight_reg[1]   <= signed'(i_data);
                    4'd2:  weight_reg[2]   <= signed'(i_data);
                    4'd3:  weight_reg[3]   <= signed'(i_data);
                    4'd4:  weight_reg[4]   <= signed'(i_data);
                    4'd5:  weight_reg[5]   <= signed'(i_data);
                    4'd6:  weight_reg[6]   <= signed'(i_data);
                    4'd7:  weight_reg[7]   <= signed'(i_data);
                    4'd8:  weight_reg[8]   <= signed'(i_data);
                    4'd9:  bias_raw[7:0]   <= i_data;
                    4'd10: bias_raw[15:8]  <= i_data;
                    4'd11: bias_raw[23:16] <= i_data;
                    4'd12: bias_raw[31:24] <= i_data;
                    default: ;
                endcase
            end
        end
    end

    assign o_weight_bus = {weight_reg[8], weight_reg[7], weight_reg[6],
                           weight_reg[5], weight_reg[4], weight_reg[3],
                           weight_reg[2], weight_reg[1], weight_reg[0]};
    assign o_bias       = signed'(bias_raw);

endmodule
