`timescale 1ns/1ps
// Prototype TX chain: four payload bytes -> USLP bench frame -> QPSK symbols.
// 单通道发送顶层：每次收取 4 个载荷字节，输出一帧对应的 196 组 I/Q。
module tx_baseband (
    input  wire clk, rst,
    input  wire [7:0] payload_data,
    input  wire payload_valid,
    output wire payload_ready,
    output wire signed [15:0] iq_i, iq_q,
    output wire iq_valid,
    input  wire iq_ready
);
    wire [7:0] frame_data;
    wire frame_valid, frame_ready;

    // Both modules use the same fixed frame length of 15 bytes.
    // 两级使用相同的固定 15 字节帧长；最后一字节由各自的计数器定位。
    uslp_framer framer (
        .clk(clk), .rst(rst),
        .payload_data(payload_data), .payload_valid(payload_valid),
        .payload_ready(payload_ready),
        .frame_data(frame_data), .frame_valid(frame_valid),
        .frame_ready(frame_ready), .frame_last()
    );
    qpsk_frame_tx modem (
        .clk(clk), .rst(rst),
        .frame_data(frame_data), .frame_valid(frame_valid),
        .frame_ready(frame_ready), .iq_i(iq_i), .iq_q(iq_q),
        .iq_valid(iq_valid), .iq_ready(iq_ready)
    );
endmodule
