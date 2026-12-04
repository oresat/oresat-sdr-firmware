`timescale 1ns/1ps
// Compare with complete known frames, independent of the RTL CRC function.
// 逐字节和已知帧比对，期望结果不调用被测模块的 CRC 函数。
module tb_uslp_framer;
    reg clk;
    reg rst;
    reg [7:0] payload_data;
    reg payload_valid;
    wire payload_ready;
    wire [7:0] frame_data;
    wire frame_valid;
    reg frame_ready;
    wire frame_last;

    localparam [119:0] FRAME_0 = 120'hC1234020000E8100E5010203040C29;
    localparam [119:0] FRAME_1 = 120'hC1234020000E8101E5010203044989;

    uslp_framer dut (
        .clk(clk), .rst(rst),
        .payload_data(payload_data), .payload_valid(payload_valid),
        .payload_ready(payload_ready), .frame_data(frame_data),
        .frame_valid(frame_valid), .frame_ready(frame_ready),
        .frame_last(frame_last)
    );

    initial clk = 0;
    always #5 clk = ~clk; // 100 MHz

    // Drive on falling edges and sample at rising edges to avoid races.
    // 下降沿驱动输入，上升沿检查握手，避免与 RTL 更新竞争。
    task send_byte;
        input [7:0] value;
        begin
            @(negedge clk);
            payload_data = value;
            payload_valid = 1;
            @(posedge clk);
            while (payload_ready !== 1'b1) @(posedge clk);
            @(negedge clk);
            payload_valid = 0;
        end
    endtask

    task send_payload;
        begin
            send_byte(8'h01);
            send_byte(8'h02);
            send_byte(8'h03);
            send_byte(8'h04);
        end
    endtask

    task reset_dut;
        begin
            @(negedge clk);
            rst = 1;
            frame_ready = 0;
            payload_valid = 0;
            repeat (2) @(posedge clk);
            @(negedge clk);
            rst = 0;
        end
    endtask

    task check_frame;
        input [119:0] expected;
        input stall_each_byte;
        integer i;
        reg [7:0] expected_byte;
        reg expected_last;
        begin
            for (i = 0; i < 15; i = i + 1) begin
                expected_byte = expected[119 - 8*i -: 8];
                expected_last = (i == 14);
                if (stall_each_byte) begin
                    @(negedge clk);
                    frame_ready = 0;
                    // Every byte, including the last, must survive a stall.
                    // 暂停期间本字节、valid 和 last 都必须保持有效值。
                    repeat (3) begin
                        @(posedge clk);
                        if (frame_valid !== 1'b1 || frame_data !== expected_byte ||
                            frame_last !== expected_last) begin
                            $display("FAIL stalled byte %0d expected=%h got=%h valid=%b last=%b",
                                     i, expected_byte, frame_data, frame_valid, frame_last);
                            $finish;
                        end
                    end
                end
                @(negedge clk);
                frame_ready = 1;
                @(posedge clk);
                if (frame_valid !== 1'b1 || frame_data !== expected_byte ||
                    frame_last !== expected_last || payload_ready !== 1'b0) begin
                    $display("FAIL transfer byte %0d expected=%h got=%h valid=%b last=%b",
                             i, expected_byte, frame_data, frame_valid, frame_last);
                    $finish;
                end
            end
            @(negedge clk);
            frame_ready = 0;
            if (frame_valid !== 1'b0 || frame_last !== 1'b0 ||
                payload_ready !== 1'b1) begin
                $display("FAIL idle outputs after frame");
                $finish;
            end
        end
    endtask

    initial begin
        rst = 1;
        payload_valid = 0;
        payload_data = 0;
        frame_ready = 0;
        reset_dut;

        // Reset discards an incomplete input / 复位应丢弃未收齐的载荷。
        send_byte(8'hAA);
        send_byte(8'hBB);
        if (frame_valid !== 1'b0) begin
            $display("FAIL frame emitted for incomplete payload");
            $finish;
        end
        reset_dut;

        send_payload;
        check_frame(FRAME_0, 1'b0);
        $display("PASS first frame, count=00 CRC=0C29");

        send_payload;
        check_frame(FRAME_1, 1'b1);
        $display("PASS second frame with stalls, count=01 CRC=4989");

        // Abort a frame after one output handshake; the next frame restarts at 00.
        // 已发送一个字节后复位，下一帧从计数 00 重新开始。
        send_payload;
        frame_ready = 1;
        @(posedge clk);
        reset_dut;
        send_payload;
        check_frame(FRAME_0, 1'b0);
        $display("PASS reset recovery");
        $display("ALL TESTS PASSED");
        $finish;
    end

    initial begin
        #100000;
        $display("FAIL simulation timeout");
        $finish;
    end
endmodule
