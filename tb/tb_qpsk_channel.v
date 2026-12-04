`timescale 1ns/1ps
module tb_qpsk_channel;
    reg clk = 0;
    always #5 clk = ~clk;
    reg rst = 1;
    reg [7:0] tx_byte = 0;
    reg tx_byte_valid = 0;
    wire tx_byte_ready;
    wire signed [15:0] tx_i, tx_q;
    wire tx_sym_valid;
    integer tick = 0;
    always @(posedge clk) tick <= tick + 1;
    // Periodic IQ stalls exercise valid/ready / 周期性暂停符号传输。
    wire sym_ready = (tick % 7 != 3) && (tick % 7 != 4);
    wire accept_symbol = tx_sym_valid && sym_ready;
    wire [7:0] rx_byte;
    wire rx_valid, rx_last, sync_found, disagreement, overrun;
    reg enable_read = 1;
    wire rx_ready = enable_read && (tick % 4 != 2);
    integer symbols = 0;
    wire [31:0] frame_number = symbols / 196;
    wire [31:0] position = symbols % 196;
    // Frame 0 has a bad SFD. Frame 1 flips I and Q in one body copy.
    // 第 0 帧破坏定界符。第 1 帧对一个信息符号的第二份拷贝翻转 I、Q。
    wire flip_i = (frame_number == 0 && position == 15) ||
                  (frame_number == 1 && position == 17);
    wire flip_q = (frame_number == 1 && position == 17);
    wire signed [15:0] rx_i = flip_i ? -tx_i : tx_i;
    wire signed [15:0] rx_q = flip_q ? -tx_q : tx_q;

    qpsk_frame_tx tx(.clk(clk), .rst(rst), .frame_data(tx_byte),
        .frame_valid(tx_byte_valid), .frame_ready(tx_byte_ready),
        .iq_i(tx_i), .iq_q(tx_q), .iq_valid(tx_sym_valid), .iq_ready(sym_ready));
    qpsk_frame_rx rx(.clk(clk), .rst(rst), .iq_i(rx_i), .iq_q(rx_q),
        .iq_valid(accept_symbol), .frame_data(rx_byte), .frame_valid(rx_valid),
        .frame_last(rx_last), .frame_ready(rx_ready), .sync_found(sync_found),
        .copy_disagreement(disagreement), .overrun(overrun));

    function [7:0] test_byte;
        input integer frame_id, offset;
        begin
            test_byte = 8'h35 + frame_id * 37 + offset * 19;
        end
    endfunction

    // Independent wire-format reference / 用符号序号直接计算预期值。
    function [1:0] reference_pair;
        input integer frame_id, index;
        integer original_pair;
        reg [7:0] data;
        begin
            if (index < 16)
                reference_pair = 32'h1B1BD391 >> (30 - 2*index);
            else begin
                original_pair = (index - 16) / 3;
                data = test_byte(frame_id, original_pair / 4);
                reference_pair = data >> (6 - 2*(original_pair % 4));
            end
        end
    endfunction

    task fail;
        input [8*80-1:0] reason;
        begin
            $display("FAIL at %0t: %0s (frame %0d, symbol %0d)",
                     $time, reason, frame_number, position);
            $finish;
        end
    endtask

    integer bytes_read = 0, sync_events = 0, disagreements = 0;
    integer expected_frame;
    reg [1:0] expected_pair;
    reg tx_stalled = 0, rx_stalled = 0;
    reg [31:0] held_iq;
    reg [8:0] held_byte;
    always @(posedge clk) if (!rst) begin
        if (tx_stalled && ({tx_sym_valid,tx_i,tx_q} !== {1'b1,held_iq}))
            fail("TX changed stalled symbol");
        if (rx_stalled && ({rx_valid,rx_last,rx_byte} !== {1'b1,held_byte}))
            fail("RX changed stalled byte");
        tx_stalled <= tx_sym_valid && !sym_ready;
        rx_stalled <= rx_valid && !rx_ready;
        held_iq <= {tx_i,tx_q};
        held_byte <= {rx_last,rx_byte};
        if (accept_symbol) begin
            expected_pair = reference_pair(frame_number, position);
            if (tx_i !== (expected_pair[1] ? 16'sd8192 : -16'sd8192) ||
                tx_q !== (expected_pair[0] ? 16'sd8192 : -16'sd8192))
                fail("incorrect TX symbol");
            symbols <= symbols + 1;
        end
        if (sync_found) sync_events <= sync_events + 1;
        if (disagreement) disagreements <= disagreements + 1;
        if (rx_valid && rx_ready) begin
            // Only frames 1, 2 and 4 should survive / 只接收这三帧。
            case (bytes_read / 15)
                0: expected_frame = 1;
                1: expected_frame = 2;
                2: expected_frame = 4;
                default: fail("unexpected extra frame");
            endcase
            if (rx_byte !== test_byte(expected_frame, bytes_read % 15))
                fail("decoded byte mismatch");
            if (rx_last !== (bytes_read % 15 == 14))
                fail("incorrect final-byte flag");
            bytes_read <= bytes_read + 1;
        end
    end

    task send_frame;
        input integer id;
        integer n;
        begin
            for (n = 0; n < 15; n = n+1) begin
                @(negedge clk);
                tx_byte = test_byte(id,n);
                tx_byte_valid = 1;
                @(posedge clk);
                while (!tx_byte_ready) @(posedge clk);
            end
            @(negedge clk);
            tx_byte_valid = 0;
        end
    endtask

    initial begin
        repeat (4) @(negedge clk);
        rst = 0;
        send_frame(0);
        wait (symbols == 196);
        repeat (2) @(negedge clk);
        if (sync_events != 0 || rx_valid || bytes_read != 0)
            fail("bad SFD was accepted");
        send_frame(1);
        wait (bytes_read == 15);
        @(negedge clk);
        if (disagreements != 1 || overrun) fail("single-copy error status");
        // Hold frame 2 unread until frame 3 finishes / 故意积压两帧触发溢出。
        enable_read = 0;
        send_frame(2);
        send_frame(3);
        wait (symbols == 4*196);
        @(negedge clk);
        if (overrun !== 1'b1) fail("missing overrun");
        enable_read = 1;
        wait (bytes_read == 30);
        send_frame(4);
        wait (bytes_read == 45);
        repeat (8) @(negedge clk);
        if (symbols != 5*196 || sync_events != 4 || disagreements != 1 ||
            rx_valid || overrun !== 1'b1) fail("final totals");
        rst = 1;
        @(negedge clk);
        if (overrun !== 1'b0) fail("reset did not clear overrun");
        $display("PASS: checked 980 TX symbols, 45 RX bytes and error flags");
        $finish;
    end
    initial begin
        #100000;
        fail("timeout");
    end
endmodule
