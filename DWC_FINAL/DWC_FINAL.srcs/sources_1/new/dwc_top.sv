`timescale 1ns / 1ps

module dwc_top #(
    parameter int WIDTH       = 112,
    parameter int CHANNELS    = 32,
    parameter int SHIFT_SCALE = 8
)(
    input  logic        axi_clk,
    input  logic        axi_reset_n,
    input  logic [7:0]  s_axis_tdata,
    input  logic        s_axis_tvalid,
    output logic        s_axis_tready,
    output logic [7:0]  m_axis_tdata,
    output logic        m_axis_tvalid,
    input  logic        m_axis_tready,
    output logic        o_intr
);

    logic rst;
    assign rst = ~axi_reset_n;

    logic               load_w_en;
    logic               stream_en;
    logic               start_ch;
    logic               ch_done;
    logic [71:0]        weight_bus;
    logic signed [31:0] bias_val;

    assign s_axis_tready = (load_w_en || stream_en) && m_axis_tready;

    logic in_handshake;
    assign in_handshake = s_axis_tvalid && s_axis_tready;

    channelControl #(
        .CHANNELS(CHANNELS)
    ) u_top_ctrl (
        .i_clk        (axi_clk),
        .i_rst        (rst),
        .i_bus_valid  (s_axis_tvalid),
        .i_data       (s_axis_tdata),
        .i_valid      (in_handshake),
        .o_load_w_en  (load_w_en),
        .o_start_ch   (start_ch),
        .i_ch_done    (ch_done),
        .o_weight_bus (weight_bus),
        .o_bias       (bias_val),
        .o_intr       (o_intr)
    );

    spatialControl #(
        .WIDTH       (WIDTH),
        .SHIFT_SCALE (SHIFT_SCALE)
    ) u_spatial_ctrl (
        .i_clk           (axi_clk),
        .i_rst           (rst),
        .i_start_ch      (start_ch),
        .o_ch_done       (ch_done),
        .i_weight_bus    (weight_bus),
        .i_bias          (bias_val),
        .i_pixel_data    (signed'(s_axis_tdata)),
        .i_valid         (in_handshake && stream_en),
        .o_stream_en     (stream_en),
        .o_feature_data  (m_axis_tdata),
        .o_feature_valid (m_axis_tvalid)
    );

endmodule
