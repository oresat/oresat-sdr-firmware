`timescale 1ns/1ps
// Symbol-rate receiver. Present one aligned I/Q pair per iq_valid edge.
// 每个有效上升沿输入一对已对齐的 I/Q。采样定时和载波相位由上游恢复。
module qpsk_frame_rx #(
    parameter [15:0] PREAMBLE = 16'h1B1B,
    parameter [15:0] SFD = 16'hD391
)(
    input  wire clk, rst,
    input  wire signed [15:0] iq_i, iq_q,
    input  wire iq_valid,
    output wire [7:0] frame_data,
    output wire frame_valid, frame_last,
    input  wire frame_ready,
    output reg  sync_found,       // One-clock pulse / 检出同步字时脉冲一拍
    output reg  copy_disagreement,// Pulse for a non-unanimous triplet / 三份不全一致
    output reg  overrun           // Sticky until reset / 输出积压丢帧，复位清除
);
    reg receiving;
    reg [31:0] sync_window;
    reg [4:0] sync_count;
    reg [1:0] copy_index, first_copy, second_copy;
    reg [5:0] pair_index;
    reg [119:0] assembly, output_frame;
    reg [3:0] bytes_left;

    // Zero is assigned to the positive half-plane / 恰好为零按正半轴判决。
    wire [1:0] decision = {~iq_i[15], ~iq_q[15]};
    wire [31:0] next_window = {sync_window[29:0], decision};
    // Vote I and Q separately / I、Q 两个位分别取多数值。
    wire [1:0] voted = (first_copy & second_copy) |
                       (first_copy & decision) | (second_copy & decision);
    wire [119:0] next_assembly = {assembly[117:0], voted};
    assign frame_valid = !rst && bytes_left != 0;
    assign frame_last  = frame_valid && bytes_left == 1;
    assign frame_data  = output_frame[119:112];
    wire output_available = bytes_left == 0 || (frame_last && frame_ready);

    always @(posedge clk) begin
        if (rst) begin
            receiving <= 0;
            sync_window <= 0;
            sync_count <= 0;
            copy_index <= 0;
            pair_index <= 0;
            first_copy <= 0;
            second_copy <= 0;
            assembly <= 0;
            output_frame <= 0;
            bytes_left <= 0;
            sync_found <= 0;
            copy_disagreement <= 0;
            overrun <= 0;
        end else begin
            sync_found <= 0;
            copy_disagreement <= 0;
            if (frame_valid && frame_ready) begin
                output_frame <= output_frame << 8;
                bytes_left <= bytes_left - 1'b1;
            end
            if (iq_valid) begin
                if (!receiving) begin
                    // Slide by one dibit; require 16 fresh symbols after a frame.
                    // 每次移动两位，每帧之后重新积满 16 个符号再判定同步。
                    sync_window <= next_window;
                    if (sync_count < 16)
                        sync_count <= sync_count + 1'b1;
                    if (sync_count >= 15 && next_window == {PREAMBLE, SFD}) begin
                        receiving <= 1;
                        sync_found <= 1;
                        copy_index <= 0;
                        pair_index <= 0;
                    end
                end else begin
                    case (copy_index)
                        0: begin
                            first_copy <= decision;
                            copy_index <= 1;
                        end
                        1: begin
                            second_copy <= decision;
                            copy_index <= 2;
                        end
                        2: begin
                            copy_index <= 0;
                            copy_disagreement <= (first_copy != second_copy) ||
                                                 (first_copy != decision);
                            assembly <= next_assembly;
                            if (pair_index == 59) begin
                                receiving <= 0;
                                sync_count <= 0;
                                // Preserve the older unread frame when full.
                                // 若旧帧还未读完，保留旧帧并丢弃整份新帧。
                                if (output_available) begin
                                    output_frame <= next_assembly;
                                    bytes_left <= 15;
                                end else overrun <= 1;
                            end else pair_index <= pair_index + 1'b1;
                        end
                        default: copy_index <= 0;
                    endcase
                end
            end
        end
    end
endmodule
