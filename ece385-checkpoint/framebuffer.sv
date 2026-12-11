module gpu_framebuffer (
    input logic clk, reset, pixel_clk,
    input logic [16:0] scan_addr,
    input logic scan_buffer_select,
    input logic swap_ack_toggle,
    output logic [7:0] scan_pixel,
    output logic ready,
    output logic frame_done_toggle
);
    `include "scene.svh"

    // render one buffer while scanout reads the other.
    typedef enum logic [1:0] {CLEAR, LAUNCH, RENDER, WAIT_SWAP} State;
    State state;
    logic [16:0] clear_addr, draw_addr;
    logic [7:0] draw_pixel;
    logic start, done, wr;
    logic render_buffer;
    logic frame_valid;
    logic swap_ack_meta, swap_ack_sync, swap_ack_seen;


    logic [7:0] memory0_scan_pixel, memory1_scan_pixel;


    logic [7:0] memory0[0:76799];
    logic [7:0] memory1[0:76799];
    // synthesis translate_on

    assign ready = frame_valid;
    assign start = state == LAUNCH;
    rasterizer draw (
        .clk(clk),
        .reset(reset),
        .start(start),
        .x0(x0), .y0(y0),
        .x1(x1), .y1(y1),
        .x2(x2), .y2(y2),
        .color(triangle_color),
        .busy(),
        .done(done),
        .wr(wr),
        .addr(draw_addr),
        .pixel(draw_pixel)
    );

logic write_enable;
logic [16:0] write_addr;
logic [7:0] write_data;

assign write_enable = !reset && ((state == CLEAR) || wr);
assign write_addr   = (state == CLEAR) ? clear_addr : draw_addr;
assign write_data   = (state == CLEAR) ? 8'h00 : draw_pixel;

    // independent-clock xpm memories keep both framebuffers in block ram.
    xpm_memory_sdpram #(
        .ADDR_WIDTH_A(17),
        .ADDR_WIDTH_B(17),
        .AUTO_SLEEP_TIME(0),
        .BYTE_WRITE_WIDTH_A(8),
        .CASCADE_HEIGHT(0),
        .CLOCKING_MODE("independent_clock"),
        .ECC_MODE("no_ecc"),
        .MEMORY_OPTIMIZATION("true"),
        .MEMORY_PRIMITIVE("block"),
        .MEMORY_SIZE(614400),
        .MESSAGE_CONTROL(0),
        .READ_DATA_WIDTH_B(8),
        .READ_LATENCY_B(1),
        .READ_RESET_VALUE_B("0"),
        .RST_MODE_B("SYNC"),
        .SIM_ASSERT_CHK(0),
        .USE_EMBEDDED_CONSTRAINT(0),
        .WAKEUP_TIME("disable_sleep"),
        .WRITE_DATA_WIDTH_A(8),
        .WRITE_MODE_B("read_first"),
        .WRITE_PROTECT(1)
    ) memory0_bram (
        .clka(clk),
        .ena(write_enable && !render_buffer),
        .wea(1'b1),
        .addra(write_addr),
        .dina(write_data),
        .clkb(pixel_clk),
        .enb(1'b1),
        .regceb(1'b1),
        .addrb(scan_addr),
        .doutb(memory0_scan_pixel),
        .rstb(1'b0),
        .sleep(1'b0),
        .injectsbiterra(1'b0),
        .injectdbiterra(1'b0),
        .sbiterrb(),
        .dbiterrb()
    );

    xpm_memory_sdpram #(
        .ADDR_WIDTH_A(17),
        .ADDR_WIDTH_B(17),
        .AUTO_SLEEP_TIME(0),
        .BYTE_WRITE_WIDTH_A(8),
        .CASCADE_HEIGHT(0),
        .CLOCKING_MODE("independent_clock"),
        .ECC_MODE("no_ecc"),
        .MEMORY_OPTIMIZATION("true"),
        .MEMORY_PRIMITIVE("block"),
        .MEMORY_SIZE(614400),
        .MESSAGE_CONTROL(0),
        .READ_DATA_WIDTH_B(8),
        .READ_LATENCY_B(1),
        .READ_RESET_VALUE_B("0"),
        .RST_MODE_B("SYNC"),
        .SIM_ASSERT_CHK(0),
        .USE_EMBEDDED_CONSTRAINT(0),
        .WAKEUP_TIME("disable_sleep"),
        .WRITE_DATA_WIDTH_A(8),
        .WRITE_MODE_B("read_first"),
        .WRITE_PROTECT(1)
    ) memory1_bram (
        .clka(clk),
        .ena(write_enable && render_buffer),
        .wea(1'b1),
        .addra(write_addr),
        .dina(write_data),
        .clkb(pixel_clk),
        .enb(1'b1),
        .regceb(1'b1),
        .addrb(scan_addr),
        .doutb(memory1_scan_pixel),
        .rstb(1'b0),
        .sleep(1'b0),
        .injectsbiterra(1'b0),
        .injectdbiterra(1'b0),
        .sbiterrb(),
        .dbiterrb()
    );

    assign scan_pixel = scan_buffer_select ? memory1_scan_pixel : memory0_scan_pixel;

    // simulation-only mirrors let the testbench inspect the framebuffer.
    // synthesis translate_off
    always_ff @(posedge clk)
        if (write_enable) begin
            if (render_buffer)
                memory1[write_addr] <= write_data;
            else
                memory0[write_addr] <= write_data;
        end
    // synthesis translate_on

// synchronize the display-side swap toggle into the render clock domain.
always_ff @(posedge clk)
    if (reset) begin
        swap_ack_meta <= 1'b0;
        swap_ack_sync <= 1'b0;
    end else begin
        swap_ack_meta <= swap_ack_toggle;
        swap_ack_sync <= swap_ack_meta;
    end

// clear, render, publish, then reuse the old front buffer after the swap.
always_ff @(posedge clk)
    if (reset) begin
        state <= CLEAR;
        frame_idx <= 2'd0;
        triangle_idx <= 3'd0;
        clear_addr <= 0;
        render_buffer <= 1'b1;
        frame_valid <= 1'b0;
        frame_done_toggle <= 1'b0;
        swap_ack_seen <= 1'b0;
    end else case (state)
        CLEAR: if (clear_addr == 76799) begin
                   state <= LAUNCH;
               end else begin
                   clear_addr <= clear_addr + 1'b1;
               end
        LAUNCH: state <= RENDER;
        RENDER: if (done) begin
                    if (triangle_idx == LAST_TRIANGLE) begin
                        frame_valid <= 1'b1;
                        frame_done_toggle <= ~frame_done_toggle;
                        state <= WAIT_SWAP;
                    end else begin
                        triangle_idx <= triangle_idx + 3'd1;
                        state <= LAUNCH;
                    end
                end
        WAIT_SWAP: if (swap_ack_sync != swap_ack_seen) begin
                        swap_ack_seen <= swap_ack_sync;
                        render_buffer <= ~render_buffer;
                        frame_idx <= frame_idx == LAST_FRAME
                                       ? 2'd0 : frame_idx + 2'd1;
                        triangle_idx <= 3'd0;
                        clear_addr <= 0;
                        state <= CLEAR;
                    end
        default: state <= CLEAR;
    endcase
endmodule

module cpu_framebuffer (
    // 32-bit axi bram interface for the microblaze framebuffer.
    (* X_INTERFACE_INFO = "xilinx.com:interface:bram:1.0 BRAM_PORTA CLK" *)
    input logic bram_clk,
    (* X_INTERFACE_INFO = "xilinx.com:interface:bram:1.0 BRAM_PORTA EN" *)
    input logic bram_en,
    (* X_INTERFACE_INFO = "xilinx.com:interface:bram:1.0 BRAM_PORTA ADDR" *)
    (* X_INTERFACE_PARAMETER = "MEM_SIZE 262144, MEM_WIDTH 32, MEM_ECC NONE, MASTER_TYPE OTHER, READ_LATENCY 1" *)
    input logic [17:0] bram_addr,
    (* X_INTERFACE_INFO = "xilinx.com:interface:bram:1.0 BRAM_PORTA WE" *)
    input logic [3:0] bram_we,
    (* X_INTERFACE_INFO = "xilinx.com:interface:bram:1.0 BRAM_PORTA DIN" *)
    input logic [31:0] bram_wrdata,
    (* X_INTERFACE_INFO = "xilinx.com:interface:bram:1.0 BRAM_PORTA DOUT" *)
    output logic [31:0] bram_rddata,
    input logic pixel_clk,
    input logic [16:0] scan_addr,
    input logic scan_buffer_select,
    output logic [7:0] scan_pixel
);
    localparam integer WORDS_PER_BUFFER = 19200;
    localparam integer TOTAL_WORDS = 2 * WORDS_PER_BUFFER;

    // 38 banks of 1024 words keep the packed framebuffer in block ram.
    localparam integer BANK_WORDS = 1024;
    localparam integer BANK_COUNT = (TOTAL_WORDS + BANK_WORDS - 1) / BANK_WORDS;
    logic [31:0] cpu_bank_data [0:BANK_COUNT-1];
    logic [31:0] scan_bank_data [0:BANK_COUNT-1];

    // bram addresses are bytes; the arrays are indexed by words.
    logic [15:0] word_addr, scan_word_addr;
    logic [31:0] scan_word;
    assign word_addr = bram_addr[17:2];
    assign scan_word_addr = scan_buffer_select
                          ? WORDS_PER_BUFFER + scan_addr[16:2]
                          : scan_addr[16:2];
    logic [1:0] scan_lane;
    logic [5:0] cpu_bank, scan_bank;
    logic cpu_read_valid, scan_read_valid;

    // align bank selects with the synchronous ram reads.
    always_ff @(posedge bram_clk)
        if (bram_en) begin
            cpu_bank <= word_addr[15:10];
            cpu_read_valid <= word_addr < TOTAL_WORDS;
        end

    always_ff @(posedge pixel_clk) begin
        scan_bank <= scan_word_addr[15:10];
        scan_read_valid <= scan_addr < 76800;
        scan_lane <= scan_addr[1:0];
    end

    for (genvar bank = 0; bank < BANK_COUNT; bank = bank + 1) begin : banks
        (* ram_style = "block" *) logic [31:0] memory [0:BANK_WORDS-1];
        logic [31:0] cpu_data, scan_data;
        assign cpu_bank_data[bank] = cpu_data;
        assign scan_bank_data[bank] = scan_data;

        // read-first cpu port with byte write enables.
        always_ff @(posedge bram_clk)
            if (bram_en && word_addr < TOTAL_WORDS && word_addr[15:10] == bank) begin
                for (int lane = 0; lane < 4; lane = lane + 1)
                    if (bram_we[lane])
                        memory[word_addr[9:0]][8*lane +: 8] <= bram_wrdata[8*lane +: 8];
                cpu_data <= memory[word_addr[9:0]];
            end

        // one-cycle independent-clock scanout read.
        always_ff @(posedge pixel_clk)
            if (scan_addr < 76800 && scan_word_addr[15:10] == bank)
                scan_data <= memory[scan_word_addr[9:0]];
    end

    assign bram_rddata = cpu_read_valid ? cpu_bank_data[cpu_bank] : 32'd0;
    assign scan_word = scan_read_valid ? scan_bank_data[scan_bank] : 32'd0;
    assign scan_pixel = scan_word[8*scan_lane +: 8];
endmodule
