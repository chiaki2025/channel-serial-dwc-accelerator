`timescale 1ns / 1ps
module conv_dwc#(
    parameter int SHIFT_SCALE=8
)(
    input logic i_clk,
    input logic [71:0] i_pixel_data,
    input logic [71:0] i_weight_bus,
    input logic signed [31:0] i_bias,
    output logic signed [7:0] o_feature_data
);
    logic signed [7:0] pixel_arr [0:8];
    logic signed [7:0] weight_arr [0:8];

    always_ff @(posedge i_clk) begin
        for (int i=0; i<9 ;i++ ) begin
            pixel_arr[i]<=signed'(i_pixel_data[i*8+:8]);
            weight_arr[i]<=signed'(i_weight_bus[i*8+:8]);
        end
    end

    (* use_dsp = "yes" *)logic signed [15:0] mult_reg [0:8];
    (* use_dsp = "no" *) logic signed [31:0] acc_reg;
    logic signed [7:0] out_reg;

    always_ff @( posedge i_clk ) begin
        for (int i = 0; i < 9; i++) begin
            mult_reg[i] <= pixel_arr[i]*weight_arr[i];
        end
    end

    logic signed [16:0] s1_0, s1_1, s1_2, s1_3;
    logic signed [17:0] s2_0, s2_1;
    logic signed [31:0] s2_2;
    logic signed [31:0] sum_comb;

    always_comb begin
        s1_0 = mult_reg[0] + mult_reg[1];
        s1_1 = mult_reg[2] + mult_reg[3];
        s1_2 = mult_reg[4] + mult_reg[5];
        s1_3 = mult_reg[6] + mult_reg[7];    

        s2_0 = s1_0 + s1_1;
        s2_1 = s1_2 + s1_3;
        s2_2 = 32'(mult_reg[8]) + i_bias;

        sum_comb = 32'(s2_0) + 32'(s2_1) + s2_2;
    end

    always_ff @( posedge i_clk ) begin
        acc_reg <= sum_comb;
    end

    logic signed [31:0] val_quant;
    assign val_quant = acc_reg >>> SHIFT_SCALE;

    always_ff @( posedge i_clk ) begin
        if (val_quant < 32'sd0)
            out_reg <= 8'sd0;
        else if (val_quant > 32'sd127)
            out_reg <= 8'sd127;
        else
            out_reg <= signed'(val_quant[7:0]);
        end
    assign o_feature_data=out_reg;
endmodule
