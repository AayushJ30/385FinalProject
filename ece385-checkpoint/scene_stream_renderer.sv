module scene_stream_renderer #(
    parameter logic [31:0] ASSET_BASE = 32'h82000000,
    parameter logic [31:0] ASSET_CAPACITY = 32'h02000000,
    parameter logic [31:0] VIDEO2_BASE = 32'h84000000,
    parameter logic [31:0] VIDEO2_CAPACITY = 32'h03fffff0
) (
    input logic clk, reset, enable,
    input logic requested_video,
    output logic active_video,
    output logic request_valid,
    input logic request_ready,
    output logic [31:0] request_addr,
    input logic record_valid,
    output logic record_ready,
    input logic [127:0] record_data,
    input logic reader_error,
    input logic swap_ack_toggle,
    output logic ready, frame_done_toggle, render_buffer, error,
    output logic write_enable,
    output logic [16:0] write_addr,
    output logic [7:0] write_pixel,
    output logic [31:0] frame_index,
    output logic [63:0] render_cycles, display_wait_cycles,
    output logic [31:0] tested_pixels, covered_pixels, triangle_count,
    output logic [31:0] expected_checksum, expected_nonzero
);
    localparam logic [31:0] SCENE_MAGIC = 32'h31525453;
    localparam integer SCENE_HEADER_BYTES = 16;
    localparam integer SCENE_ENTRY_BYTES = 16;
    localparam integer SCENE_RECORD_BYTES = 16;
    localparam integer FRAMEBUFFER_PIXELS = 320 * 240;
    localparam integer MAX_FRAMES = 65536;
    localparam integer MAX_TRIANGLES_PER_FRAME = 1000;

    typedef enum logic [3:0] {IDLE, HEADER_REQ, HEADER, CLEAR,
        DIRECTORY_REQ, DIRECTORY, TRI_REQ, TRIANGLE, LAUNCH, DRAW,
        ADVANCE, COMPLETE, WAIT_SWAP, FAILED} State;
    State state;
    logic [31:0] frames, asset_bytes, triangle_index;
    logic [31:0] asset_base, asset_capacity;
    assign asset_base = active_video ? VIDEO2_BASE : ASSET_BASE;
    assign asset_capacity = active_video ? VIDEO2_CAPACITY : ASSET_CAPACITY;
    logic [16:0] clear_addr;
    logic [127:0] triangle;
    logic [63:0] cycles, wait_cycles;
    (* ASYNC_REG = "TRUE" *) logic ack_meta, ack_sync;
    logic ack_seen;
    logic raster_done, raster_write, candidate_valid;
    logic [16:0] raster_addr;
    logic [7:0] raster_pixel;
    logic [31:0] field0, field1, field2, field3;
    assign field0 = record_data[31:0];
    assign field1 = record_data[63:32];
    assign field2 = record_data[95:64];
    assign field3 = record_data[127:96];
    logic coordinates_ok;
    always_comb begin
        coordinates_ok = 1;
        for (integer i = 0; i < 6; i = i+1)
            if ($signed(record_data[16*i +: 16]) < -8192 ||
                $signed(record_data[16*i +: 16]) > 8191) coordinates_ok = 0;
    end
    assign request_valid = state == HEADER_REQ || state == DIRECTORY_REQ || state == TRI_REQ;
    assign record_ready = state == HEADER || state == DIRECTORY || state == TRIANGLE;
    assign write_enable = !reset && !error && (state == CLEAR || raster_write);
    assign write_addr = state == CLEAR ? clear_addr : raster_addr;
    assign write_pixel = state == CLEAR ? 8'd0 : raster_pixel;
    rasterizer draw (
        .clk(clk), .reset(reset), .start(state == LAUNCH),
        .x0(triangle[15:0]), .y0(triangle[31:16]),
        .x1(triangle[47:32]), .y1(triangle[63:48]),
        .x2(triangle[79:64]), .y2(triangle[95:80]),
        .color(triangle[103:96]), .busy(), .done(raster_done),
        .wr(raster_write), .addr(raster_addr), .pixel(raster_pixel),
        .candidate_valid(candidate_valid)
    );
    always_ff @(posedge clk) begin
        if (reset) begin
            ack_meta <= 0; ack_sync <= 0;
        end else begin
            ack_meta <= swap_ack_toggle; ack_sync <= ack_meta;
        end
    end
    always_ff @(posedge clk) begin
        if (reset) begin
            state <= IDLE;
            active_video <= 0;
            ready <= 0; frame_done_toggle <= 0; render_buffer <= 1;
            error <= 0; frame_index <= 0; ack_seen <= 0;
            render_cycles <= 0; display_wait_cycles <= 0;
            tested_pixels <= 0; covered_pixels <= 0; triangle_count <= 0;
            expected_checksum <= 0; expected_nonzero <= 0;
            cycles <= 0; wait_cycles <= 0; clear_addr <= 0;
            frames <= 0; asset_bytes <= 0;
            triangle_index <= 0; triangle <= 0; request_addr <= ASSET_BASE;
        end else begin
            if (state >= CLEAR && state <= COMPLETE) cycles <= cycles + 1;
            if (candidate_valid) tested_pixels <= tested_pixels + 1;
            if (raster_write) covered_pixels <= covered_pixels + 1;
            case (state)
                IDLE: if (enable) state <= HEADER_REQ;
                HEADER_REQ: if (request_ready) state <= HEADER;
                HEADER: if (record_valid) begin
                    if (field0 != SCENE_MAGIC || field1 == 0 || field1 > MAX_FRAMES ||
                        field2 > asset_capacity ||
                        field2 < SCENE_HEADER_BYTES + field1 * SCENE_ENTRY_BYTES ||
                        field3 != SCENE_HEADER_BYTES) begin
                        error <= 1; state <= FAILED;
                    end else begin
                        frames <= field1; asset_bytes <= field2; state <= CLEAR;
                    end
                end
                CLEAR: if (clear_addr == FRAMEBUFFER_PIXELS - 1) begin
                    request_addr <= asset_base + SCENE_HEADER_BYTES +
                                    frame_index * SCENE_ENTRY_BYTES;
                    state <= DIRECTORY_REQ;
                end else clear_addr <= clear_addr + 1;
                DIRECTORY_REQ: if (request_ready) state <= DIRECTORY;
                DIRECTORY: if (record_valid) begin
                    if (field0[3:0] != 0 || field1 > MAX_TRIANGLES_PER_FRAME ||
                        field3 > FRAMEBUFFER_PIXELS ||
                        field0 < SCENE_HEADER_BYTES + frames * SCENE_ENTRY_BYTES ||
                        field0 > asset_bytes ||
                        field1 > (asset_bytes-field0) / SCENE_RECORD_BYTES) begin
                        error <= 1; state <= FAILED;
                    end else begin
                        triangle_count <= field1;
                        expected_checksum <= field2; expected_nonzero <= field3;
                        request_addr <= asset_base + field0;
                        if (field1 == 0) state <= COMPLETE;
                        else state <= TRI_REQ;
                    end
                end
                TRI_REQ: if (request_ready) state <= TRIANGLE;
                TRIANGLE: if (record_valid) begin
                    if (!coordinates_ok || record_data[127:105] != 0) begin
                        error <= 1; state <= FAILED;
                    end else begin
                        triangle <= record_data;
                        if (record_data[104]) state <= LAUNCH;
                        else state <= ADVANCE;
                    end
                end
                LAUNCH: state <= DRAW;
                DRAW: if (raster_done) state <= ADVANCE;
                ADVANCE: if (triangle_index + 1 == triangle_count) state <= COMPLETE;
                    else begin
                        triangle_index <= triangle_index + 1;
                        request_addr <= request_addr + SCENE_RECORD_BYTES;
                        state <= TRI_REQ;
                    end
                COMPLETE: begin
                    render_cycles <= cycles + 1;
                    frame_done_toggle <= ~frame_done_toggle;
                    ready <= 1;
                    wait_cycles <= 0;
                    state <= WAIT_SWAP;
                end
                WAIT_SWAP: begin
                    wait_cycles <= wait_cycles + 1;
                    if (ack_sync != ack_seen) begin
                        display_wait_cycles <= wait_cycles + 1;
                        ack_seen <= ack_sync;
                        render_buffer <= ~render_buffer;
                        frame_index <= frame_index + 1 == frames ? 0 : frame_index + 1;
                        triangle_index <= 0; clear_addr <= 0; cycles <= 0;
                        tested_pixels <= 0; covered_pixels <= 0;
                        state <= CLEAR;
                        // switch only after the completed frame has been presented.
                        // no transaction or rasterizer operation is outstanding here.
                        if (requested_video != active_video) begin
                            active_video <= requested_video;
                            frame_index <= 0;
                            request_addr <= requested_video ? VIDEO2_BASE : ASSET_BASE;
                            state <= HEADER_REQ;
                        end
                    end
                end
                default: state <= FAILED;
            endcase
            if (reader_error) begin error <= 1; state <= FAILED; end
        end
    end
endmodule
