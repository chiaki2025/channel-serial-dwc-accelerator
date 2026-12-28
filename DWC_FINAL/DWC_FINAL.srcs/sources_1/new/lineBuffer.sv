`timescale 1ns/1ps
module lineBuffer #(
    parameter int WIDTH = 112
)(
    input logic i_clk,
    input logic i_rst,
    input logic signed [7:0] i_data,
    input logic i_data_valid,
    input logic i_rd_data,
    output logic signed [23:0] o_data
); 
    logic signed [7:0] line[0:WIDTH-1];
    logic [6:0] wrPntr;
    logic [6:0] rdPntr;

    always_ff @( posedge i_clk ) begin
        if (i_rst) begin
            wrPntr <= 7'd0;
        end else if (i_data_valid) begin
            line[wrPntr] <= i_data;
            if (wrPntr == WIDTH-7'd1)
                wrPntr <= 7'd0;
            else
                wrPntr <= wrPntr + 7'd1;
        end 
    end

    // Xử lý biên, tránh đọc tràn mảng
    logic signed [7:0] px_left, px_right;
    assign px_left = (rdPntr == 7'd0) ? 8'sd0 : line[rdPntr-7'd1];
    assign px_right = (rdPntr == WIDTH-7'd1) ? 8'sd0 : line[rdPntr+7'd1];
    assign o_data = {px_left, line[rdPntr], px_right};

    always_ff @( posedge i_clk ) begin
        if (i_rst) begin
            rdPntr <= 7'd0;
        end else if (i_rd_data) begin
            if (rdPntr == WIDTH-7'd1)
                rdPntr <= 7'd0;
            else
                rdPntr <= rdPntr + 7'd1;   
        end
    end
endmodule