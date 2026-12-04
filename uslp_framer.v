`timescale 1ns/1ps

// Verilog-2001. USLP bench profile / USLP 台架配置
// Non-truncated, expedited user data, source SCID, one VC/MAP.
// 非截短头、加急用户数据、源航天器 ID、单 VC/MAP。
// No insert zone, OCF or SDLS. One-byte count, four payload bytes, CRC-16.
// 无插入区、OCF、安全字段；1 字节帧计数、4 字节载荷、2 字节 CRC。
module uslp_framer #(
    parameter [15:0] SCID   = 16'h1234,
    parameter [5:0]  VCID   = 6'd1,
    parameter [3:0]  MAP_ID = 4'd0
) (
    input  wire       clk,
    input  wire       rst,           // 同步高有效复位 / synchronous active-high reset
    input  wire [7:0] payload_data,  // 原始载荷字节 / raw payload byte
    input  wire       payload_valid,
    output wire       payload_ready,
    output reg  [7:0] frame_data,    // 按传输顺序，每次一个字节 / one byte in wire order
    output wire       frame_valid,
    input  wire       frame_ready,
    output wire       frame_last      // 最后一个 CRC 字节 / final CRC byte
);
    reg [7:0] payload [0:3];
    reg [1:0] input_index;
    reg [3:0] output_index;
    reg       sending;
    reg [7:0] frame_count;
    reg [15:0] crc;

    // A transfer occurs only on a rising edge with valid AND ready high.
    // 上升沿 valid 和 ready 同时为 1 才传输；发送本帧期间暂停接收下帧。
    assign payload_ready = !rst && !sending;
    assign frame_valid   = !rst && sending;
    assign frame_last    = frame_valid && (output_index == 4'd14);

    // CRC-16: init FFFF, poly 1021, MSB first, no reflection/final XOR.
    // 每次处理一个已交付字节；第一个移入的是 byte_in[7]。
    function [15:0] crc16_byte;
        input [15:0] prior;
        input [7:0] byte_in;
        reg [15:0] remainder;
        integer k;
        begin
            remainder = prior ^ {byte_in, 8'h00};
            for (k = 0; k < 8; k = k + 1) begin
                if (remainder[15])
                    remainder = (remainder << 1) ^ 16'h1021;
                else
                    remainder = remainder << 1;
            end
            crc16_byte = remainder;
        end
    endfunction

    // Primary header 0..7, data-field header 8, payload 9..12, FECF 13..14.
    // 偏移 0..7 为主帧头，8 为数据域头，9..12 为载荷，13..14 为 FECF。
    always @* begin
        case (output_index)
            4'd0:  frame_data = {4'hC, SCID[15:12]};
            4'd1:  frame_data = SCID[11:4];
            4'd2:  frame_data = {SCID[3:0], 1'b0, VCID[5:3]};
            4'd3:  frame_data = {VCID[2:0], MAP_ID, 1'b0};
            4'd4:  frame_data = 8'h00;
            4'd5:  frame_data = 8'h0E; // 15 字节减一 / total length minus one
            4'd6:  frame_data = 8'h81; // expedited user data, no OCF, 1-byte count
            4'd7:  frame_data = frame_count;
            4'd8:  frame_data = 8'hE5; // 完整 SDU / unsegmented, UPID 5
            4'd9:  frame_data = payload[0];
            4'd10: frame_data = payload[1];
            4'd11: frame_data = payload[2];
            4'd12: frame_data = payload[3];
            4'd13: frame_data = crc[15:8];
            4'd14: frame_data = crc[7:0];
            default: frame_data = 8'h00;
        endcase
    end

    always @(posedge clk) begin
        if (rst) begin
            sending      <= 1'b0;
            input_index  <= 0;
            output_index <= 0;
            frame_count  <= 0;
            crc          <= 16'hFFFF;
        end else if (payload_valid && payload_ready) begin
            // All four slots are overwritten before sending, including after reset.
            // 复位后收齐四个新字节才开始输出，旧载荷不会进入新帧。
            payload[input_index] <= payload_data;
            input_index <= input_index + 1'b1;
            if (input_index == 2'd3) begin
                sending      <= 1'b1;
                output_index <= 0;
                crc          <= 16'hFFFF;
            end
        end else if (frame_valid && frame_ready) begin
            // Freeze CRC after payload; stalls never count the same byte twice.
            // 载荷末尾之后保持 CRC；下游暂停时索引和 CRC 均保持。
            if (output_index <= 4'd12)
                crc <= crc16_byte(crc, frame_data);

            if (frame_last) begin
                sending      <= 1'b0;
                output_index <= 0;
                frame_count  <= frame_count + 1'b1; // 8 位自然回绕 / modulo 256
            end else begin
                output_index <= output_index + 1'b1;
            end
        end
    end
endmodule
