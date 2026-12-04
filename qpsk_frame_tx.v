`timescale 1ns/1ps
// Single-channel, symbol-rate bench modem / 单通道、符号速率的台架发送器。
// Air-format example: 16-bit preamble, 16-bit SFD, then 15 encoded bytes.
// 每个载荷比特重复三次，按比特对交织：ab -> ab ab ab。同步字段不编码。
// All byte/bit pairs go MSB first. I carries the first bit; Q the second.
// 每个符号输出一组 IQ；1 对应正电平。valid/ready 同时为高才前进。
module qpsk_frame_tx #(
    parameter [15:0] PREAMBLE = 16'h1B1B,
    parameter [15:0] SFD = 16'hD391
)(
    input wire clk, rst,
    input wire [7:0] frame_data,
    input wire frame_valid,
    output wire frame_ready,
    output wire signed [15:0] iq_i, iq_q,
    output wire iq_valid,
    input wire iq_ready
);
    localparam LOAD=2'd0, SYNC=2'd1, BODY=2'd2;
    reg [1:0] state;
    reg [119:0] frame_bits;
    reg [31:0] sync_bits;
    reg [3:0] byte_index;
    reg [5:0] pair_index;
    reg [1:0] copy_index;
    wire [1:0] pair = (state == SYNC) ? sync_bits[31:30] : frame_bits[119:118];
    assign frame_ready = !rst && state == LOAD;
    assign iq_valid = !rst && (state == SYNC || state == BODY);
    assign iq_i = pair[1] ? 16'sd8192 : -16'sd8192;
    assign iq_q = pair[0] ? 16'sd8192 : -16'sd8192;

    always @(posedge clk) begin
        if (rst) begin
            state <= LOAD;
            byte_index <= 0;
            pair_index <= 0;
            copy_index <= 0;
            sync_bits <= 0;
            frame_bits <= 0;
        end else case (state)
            LOAD: if (frame_valid && frame_ready) begin
                // Buffer a whole frame before sending / 收齐后启动，避免帧中断流。
                frame_bits <= {frame_bits[111:0],frame_data};
                if (byte_index == 14) begin
                    byte_index <= 0;
                    sync_bits <= {PREAMBLE,SFD};
                    state <= SYNC;
                end else byte_index <= byte_index + 1'b1;
            end
            SYNC: if (iq_ready) begin
                sync_bits <= sync_bits << 2;
                if (pair_index == 15) begin
                    pair_index <= 0;
                    state <= BODY;
                end else pair_index <= pair_index + 1'b1;
            end
            BODY: if (iq_ready) begin
                if (copy_index == 2) begin
                    copy_index <= 0;
                    frame_bits <= frame_bits << 2;
                    if (pair_index == 59) begin
                        pair_index <= 0;
                        state <= LOAD;
                    end else pair_index <= pair_index + 1'b1;
                end else copy_index <= copy_index + 1'b1;
            end
            default: state <= LOAD;
        endcase
    end
endmodule
