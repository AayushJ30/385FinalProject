module gpu_framebuffer (
    input logic clk, reset, pixel_clk,
    input logic [16:0] scan_addr,
    input logic scan_buffer_select,
    input logic swap_ack_toggle,
    output logic [7:0] scan_pixel,
    output logic ready,
    output logic frame_done_toggle
);
    // scene.svh supplies triangle selection and fixed-point scene data.
    `include "scene.svh"

    // clear the back buffer, launch one triangle at a time, render it, and
    // wait for scanout to acknowledge a frame-boundary buffer swap.
    typedef enum logic [1:0] {CLEAR, LAUNCH, RENDER, WAIT_SWAP} State;
    State state;
    logic [16:0] clear_addr, draw_addr;
    logic [7:0] draw_pixel;
    logic start, done, wr;
    logic render_buffer;
    logic frame_valid;
    logic swap_ack_meta, swap_ack_sync, swap_ack_seen;

    // each buffer stores one 320 by 240 rgb332 frame. the scanout reads one
    // buffer while the rasterizer clears or writes the other buffer.
    (* ram_style = "block" *) logic [7:0] memory0[0:76799];
    (* ram_style = "block" *) logic [7:0] memory1[0:76799];

    // ready remains high after the first frame has been rendered so scanout
    // keeps displaying the last complete frame during future renders.
    assign ready = frame_valid;
    assign start = state == LAUNCH;
    // rasterizer instance used by the complete hardware render path.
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

// select whether the framebuffer write is a clear write or a rasterizer write.
logic write_enable;
logic [16:0] write_addr;
logic [7:0] write_data;

assign write_enable = !reset && ((state == CLEAR) || wr);
assign write_addr   = (state == CLEAR) ? clear_addr : draw_addr;
assign write_data   = (state == CLEAR) ? 8'h00 : draw_pixel;

// synchronize the pixel-clock swap acknowledgment into the render clock
// domain. a toggle is used so no short pulse can be missed.
always_ff @(posedge clk)
    if (reset) begin
        swap_ack_meta <= 1'b0;
        swap_ack_sync <= 1'b0;
    end else begin
        swap_ack_meta <= swap_ack_toggle;
        swap_ack_sync <= swap_ack_meta;
    end

// write the selected back buffer on the render clock.
always_ff @(posedge clk)
    if (write_enable) begin
        if (render_buffer)
            memory1[write_addr] <= write_data;
        else
            memory0[write_addr] <= write_data;
    end

// independently read the selected front buffer for the scanout clock domain.
always_ff @(posedge pixel_clk)
    if (scan_buffer_select)
        scan_pixel <= memory1[scan_addr];
    else
        scan_pixel <= memory0[scan_addr];

// control clearing, triangle launches, rendering, frame completion, and
// buffer reuse after a display-side swap.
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
                        // publish the completed back buffer to scanout.
                        frame_valid <= 1'b1;
                        frame_done_toggle <= ~frame_done_toggle;
                        state <= WAIT_SWAP;
                    end else begin
                        triangle_idx <= triangle_idx + 3'd1;
                        state <= LAUNCH;
                    end
                end
        WAIT_SWAP: if (swap_ack_sync != swap_ack_seen) begin
                        // scanout has selected this completed buffer. the old
                        // front buffer is now safe to clear and reuse.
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
    // this version exposes the framebuffer through a 32-bit axi bram
    // controller interface for the microblaze software rasterizer.
    input logic bram_clk, bram_en,
    input logic [16:0] bram_addr,
    input logic [3:0] bram_we,
    input logic [31:0] bram_wrdata,
    output logic [31:0] bram_rddata,
    input logic pixel_clk,
    input logic [16:0] scan_addr,
    output logic [7:0] scan_pixel
);
    // four rgb332 pixels are packed into each 32-bit cpu word.
    (* ram_style = "block" *) logic [31:0] memory[0:19199];

    // the cpu presents byte addresses, while the memory array is indexed by
    // 32-bit words.
    wire [14:0] word_addr = bram_addr[16:2];
    logic [31:0] scan_word;
    logic [1:0] scan_lane;

    // service cpu reads and byte-enabled writes on the axi/bram clock.
    always_ff @(posedge bram_clk)
        if (bram_en) begin
            if (word_addr < 19200) begin
                for (int lane = 0; lane < 4; ++lane)
                    if (bram_we[lane])
                        memory[word_addr][8*lane +: 8] <= bram_wrdata[8*lane +: 8];
                bram_rddata <= memory[word_addr];
            end else bram_rddata <= 0;
        end

    // read one packed word and remember which byte the scanout requested.
    always_ff @(posedge pixel_clk) begin
        scan_word <= memory[scan_addr[16:2]];
        scan_lane <= scan_addr[1:0];
    end
    // select the requested rgb332 byte from the packed scanout word.
    assign scan_pixel = scan_word[8*scan_lane +: 8];
endmodule
