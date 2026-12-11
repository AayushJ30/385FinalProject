`timescale 1ns/1ps
module packed_framebuffer_tb;
    logic bram_clk = 0, pixel_clk = 0;
    always #5 bram_clk = ~bram_clk;
    always #7 pixel_clk = ~pixel_clk;
    logic bram_en = 0;
    logic [17:0] bram_addr = 0;
    logic [3:0] bram_we = 0;
    logic [31:0] bram_wrdata = 0;
    wire [31:0] bram_rddata;
    logic [16:0] scan_addr = 0;
    logic scan_buffer_select = 0;
    wire [7:0] scan_pixel;
    logic [31:0] expected [0:38399];
    cpu_framebuffer dut (.*);

    task automatic access_word(input integer index, input logic [3:0] mask,
                               input logic [31:0] data, input bit check_old);
        @(negedge bram_clk);
        bram_en = 1;
        bram_addr = index * 4;
        bram_we = mask;
        bram_wrdata = data;
        @(posedge bram_clk);
        #1;
        if (check_old) begin
            if (index < 38400) begin
                if (bram_rddata !== expected[index])
                    $fatal(1, "cpu read-first mismatch word=%0d", index);
            end else if (bram_rddata !== 0)
                $fatal(1, "invalid cpu address did not read zero");
        end
        if (index < 38400)
            for (integer lane = 0; lane < 4; lane = lane + 1)
                if (mask[lane]) expected[index][lane*8 +: 8] = data[lane*8 +: 8];
        @(negedge bram_clk);
        bram_en = 0;
        bram_we = 0;
    endtask

    initial begin : tests
        reg [31:0] held;
        integer index;
        // populate both buffers with distinct words, then verify every cpu read.
        for (integer w = 0; w < 38400; w = w + 1)
            access_word(w, 4'hf, 32'h91ab37cd ^ (w * 32'h01030507), 0);
        for (integer w = 0; w < 38400; w = w + 1)
            access_word(w, 0, 0, 1);

        // exercise all byte-enable combinations across bank and buffer boundaries.
        for (integer bank = 0; bank < 38; bank = bank + 1)
            for (integer edge_word = 0; edge_word < 2; edge_word = edge_word + 1) begin
                index = bank * 1024 + (edge_word ? 1023 : 0);
                if (index >= 38400) index = 38399;
                for (integer mask = 0; mask < 16; mask = mask + 1)
                    access_word(index, mask, 32'hf0c35a69 ^ mask, 1);
            end
        access_word(19199, 4'h5, 32'h12345678, 1);
        access_word(19200, 4'ha, 32'habcdef01, 1);
        access_word(38400, 4'hf, 32'hffffffff, 1);
        access_word(65535, 4'hf, 32'hffffffff, 1);
        access_word(38399, 0, 0, 1);
        held = bram_rddata;
        bram_addr = 0;
        bram_we = 4'hf;
        repeat (3) @(posedge bram_clk);
        #1;
        if (bram_rddata !== held) $fatal(1, "disabled cpu read did not hold");
        bram_we = 0;
        access_word(0, 0, 0, 1);

        // check every pixel through the real synchronous scan port on both buffers.
        for (integer buffer_index = 0; buffer_index < 2; buffer_index = buffer_index + 1)
            for (integer pixel_index = 0; pixel_index < 76800; pixel_index = pixel_index + 1) begin
                @(negedge pixel_clk);
                scan_buffer_select = buffer_index;
                scan_addr = pixel_index;
                @(posedge pixel_clk);
                #1;
                index = buffer_index * 19200 + pixel_index / 4;
                if (scan_pixel !== expected[index][8*(pixel_index%4) +: 8])
                    $fatal(1, "scan mismatch buffer=%0d pixel=%0d", buffer_index, pixel_index);
            end
        $display("packed framebuffer: all words, byte enables, bank boundaries and both scan buffers PASS");
        $finish;
    end
    initial begin #10000000; $fatal(1, "framebuffer watchdog timeout"); end
endmodule
