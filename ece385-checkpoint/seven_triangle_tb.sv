// use ns for time and ps for precision
`timescale 1ns/1ps

module tb;
    // constants for the seven-triangle animation and display
    localparam integer WIDTH = 320;
    localparam integer HEIGHT = 240;
    localparam integer PIXELS = WIDTH * HEIGHT;
    localparam integer TRIANGLES = 7;
    localparam integer FRAME_COUNT = 4;
    localparam integer DISPLAY_FRAMES = 5;

    // the testbench clock period is 10 ns
    logic clk = 0;
    always #5 clk = ~clk;

    // rasterizer tests check writes. an independent model makes the expected
    // frame images
    logic [7:0] actual [0:PIXELS-1];
    logic [7:0] expected_frames [0:FRAME_COUNT-1][0:PIXELS-1];

    // return the fixed-point x shift for one frame
    function automatic integer frame_offset(input integer frame);
        case (frame)
            0: frame_offset = -384;
            1: frame_offset = -128;
            2: frame_offset = 128;
            default: frame_offset = 384;
        endcase
    endfunction

    // return one fixed-point coordinate from the seven-triangle scene
    // the ground stays fixed while the tree moves
    function automatic integer scene_coord(
        input integer frame, input integer triangle, input integer coordinate
    );
        integer base;
        begin
            case (triangle)
                0: case (coordinate)
                    0: base = 0;    1: base = 3184;
                    2: base = 5120; 3: base = 3184;
                    4: base = 0;    default: base = 3840;
                endcase
                1: case (coordinate)
                    0: base = 5120; 1: base = 3184;
                    2: base = 5120; 3: base = 3840;
                    4: base = 0;    default: base = 3840;
                endcase
                2: case (coordinate)
                    0: base = 2416; 1: base = 2416;
                    2: base = 2704; 3: base = 2416;
                    4: base = 2416; default: base = 3408;
                endcase
                3: case (coordinate)
                    0: base = 2704; 1: base = 2416;
                    2: base = 2704; 3: base = 3408;
                    4: base = 2416; default: base = 3408;
                endcase
                4: case (coordinate)
                    0: base = 2560; 1: base = 1200;
                    2: base = 3632; 3: base = 2944;
                    4: base = 1488; default: base = 2944;
                endcase
                5: case (coordinate)
                    0: base = 2560; 1: base = 800;
                    2: base = 3424; 3: base = 2416;
                    4: base = 1696; default: base = 2416;
                endcase
                default: case (coordinate)
                    0: base = 2560; 1: base = 400;
                    2: base = 3184; 3: base = 1840;
                    4: base = 1936; default: base = 1840;
                endcase
            endcase

            // only x coordinates move with the tree
            scene_coord = (triangle >= 2 && (coordinate == 0 ||
                                             coordinate == 2 ||
                                             coordinate == 4))
                          ? base + frame_offset(frame) : base;
        end
    endfunction

    // return the rgb332 color for one triangle
    function automatic [7:0] scene_color(input integer triangle);
        begin
            case (triangle)
                0, 1: scene_color = 8'h29;
                2, 3: scene_color = 8'h88;
                4: scene_color = 8'h0c;
                5: scene_color = 8'h30;
                default: scene_color = 8'h38;
            endcase
        end
    endfunction

    // calculate the signed edge function for point-in-triangle tests
    function automatic integer edge_value(
        input integer ax, input integer ay, input integer bx, input integer by,
        input integer px, input integer py
    );
        edge_value = (bx - ax) * (py - ay) - (by - ay) * (px - ax);
    endfunction

    // convert a fixed-point coordinate to its pixel
    function automatic integer pixel_floor(input integer value);
        begin
            pixel_floor = (value - (value < 0 ? 15 : 0)) / 16;
        end
    endfunction

    // render one triangle into an expected frame with direct edge math
    // this is separate from the rtl edge stepping
    task automatic reference_triangle(
        input integer frame, input integer triangle, input bit clear_first,
        output integer tested, output integer covered
    );
        integer x0, y0, x1, y1, x2, y2, color;
        integer left, right, top, bottom, area;
        integer x, y, e0, e1, e2, covered_pixel;
        begin
            if (clear_first)
                for (integer i = 0; i < PIXELS; ++i)
                    expected_frames[frame][i] = 0;

            x0 = scene_coord(frame, triangle, 0);
            y0 = scene_coord(frame, triangle, 1);
            x1 = scene_coord(frame, triangle, 2);
            y1 = scene_coord(frame, triangle, 3);
            x2 = scene_coord(frame, triangle, 4);
            y2 = scene_coord(frame, triangle, 5);
            color = scene_color(triangle);
            area = edge_value(x0, y0, x1, y1, x2, y2);

            left = pixel_floor(x0);
            right = left;
            top = pixel_floor(y0);
            bottom = top;
            if (pixel_floor(x1) < left) left = pixel_floor(x1);
            if (pixel_floor(x2) < left) left = pixel_floor(x2);
            if (pixel_floor(x1) > right) right = pixel_floor(x1);
            if (pixel_floor(x2) > right) right = pixel_floor(x2);
            if (pixel_floor(y1) < top) top = pixel_floor(y1);
            if (pixel_floor(y2) < top) top = pixel_floor(y2);
            if (pixel_floor(y1) > bottom) bottom = pixel_floor(y1);
            if (pixel_floor(y2) > bottom) bottom = pixel_floor(y2);
            if (left < 0) left = 0;
            if (top < 0) top = 0;
            if (right >= WIDTH) right = WIDTH - 1;
            if (bottom >= HEIGHT) bottom = HEIGHT - 1;

            tested = 0;
            covered = 0;
            if (!area || left > right || top > bottom)
                return;

            for (y = top; y <= bottom; ++y) begin
                for (x = left; x <= right; ++x) begin
                    ++tested;
                    e0 = edge_value(x0, y0, x1, y1, 16*x + 8, 16*y + 8);
                    e1 = edge_value(x1, y1, x2, y2, 16*x + 8, 16*y + 8);
                    e2 = edge_value(x2, y2, x0, y0, 16*x + 8, 16*y + 8);
                    covered_pixel = area > 0 ? (e0 >= 0 && e1 >= 0 && e2 >= 0) :
                                               (e0 <= 0 && e1 <= 0 && e2 <= 0);
                    if (covered_pixel) begin
                        expected_frames[frame][y*WIDTH + x] = color;
                        ++covered;
                    end
                end
            end
        end
    endtask

    // signals for the standalone rasterizer test
    logic signed [15:0] ux0, uy0, ux1, uy1, ux2, uy2;
    logic [7:0] ucolor, upixel;
    logic unit_reset = 1, unit_start = 0;
    logic unit_busy, unit_done, unit_wr;
    logic [16:0] uaddr;

    // test this instance once per triangle before the framebuffer test
    rasterizer unit_dut (
        .clk(clk), .reset(unit_reset), .start(unit_start),
        .x0(ux0), .y0(uy0), .x1(ux1), .y1(uy1), .x2(ux2), .y2(uy2),
        .color(ucolor), .busy(unit_busy), .done(unit_done), .wr(unit_wr),
        .addr(uaddr), .pixel(upixel)
    );

    // check one rasterizer run, handshake, cycles, addresses, pixels, and
    // final framebuffer contents
    task automatic check_unit(input integer triangle);
        integer tested, covered, ticks, writes;
        begin
            reference_triangle(0, triangle, 1'b1, tested, covered);
            ux0 = scene_coord(0, triangle, 0);
            uy0 = scene_coord(0, triangle, 1);
            ux1 = scene_coord(0, triangle, 2);
            uy1 = scene_coord(0, triangle, 3);
            ux2 = scene_coord(0, triangle, 4);
            uy2 = scene_coord(0, triangle, 5);
            ucolor = scene_color(triangle);
            for (integer i = 0; i < PIXELS; ++i) actual[i] = 0;
            ticks = 0;
            writes = 0;
            unit_start = 1;
            @(negedge clk);
            unit_start = 0;
            while (!unit_done) begin
                if (!unit_busy || ticks > PIXELS + 1)
                    $fatal(1, "unit handshake failed for triangle %0d", triangle);
                if (unit_wr) begin
                    if (uaddr >= PIXELS || actual[uaddr] != 0)
                        $fatal(1, "unit write address failed for triangle %0d", triangle);
                    if (expected_frames[0][uaddr] !== upixel)
                        $fatal(1, "unit pixel failed for triangle %0d at %0d", triangle, uaddr);
                    actual[uaddr] = upixel;
                    ++writes;
                end
                ++ticks;
                @(negedge clk);
            end
            if (unit_busy || ticks != tested + 1 || writes != covered)
                $fatal(1, "unit statistics failed for triangle %0d", triangle);
            for (integer i = 0; i < PIXELS; ++i)
                if (actual[i] !== expected_frames[0][i])
                    $fatal(1, "unit framebuffer failed for triangle %0d at %0d", triangle, i);
            $display("UNIT triangle=%0d cycles=%0d tested=%0d covered=%0d writes=%0d",
                     triangle, ticks, tested, covered, writes);
        end
    endtask

    // signals between the renderer and scanout timing generator
    logic fb_reset = 1;
    logic [16:0] scan_addr;
    logic [7:0] scan_pixel;
    logic fb_ready;
    logic frame_done_toggle;
    logic swap_ack_toggle;
    logic scan_buffer_select;
    logic [3:0] scan_red, scan_green, scan_blue;
    logic scan_hsync, scan_vsync, scan_active;

    // this instance supplies the 800 by 525 frame events used to show a
    // completed buffer
    scanout scan_dut (
        .pixel_clk(clk), .reset(fb_reset), .ready(fb_ready),
        .frame_done_toggle(frame_done_toggle), .scan_pixel(scan_pixel),
        .scan_addr(scan_addr), .scan_buffer_select(scan_buffer_select),
        .swap_ack_toggle(swap_ack_toggle), .red(scan_red), .green(scan_green),
        .blue(scan_blue), .hsync(scan_hsync), .vsync(scan_vsync),
        .active(scan_active)
    );

    // this instance clears, launches seven triangles, writes the back buffer,
    // and sends frame-done handshakes
    gpu_framebuffer frame_dut (
        .clk(clk), .reset(fb_reset), .pixel_clk(clk), .scan_addr(scan_addr),
        .scan_buffer_select(scan_buffer_select),
        .swap_ack_toggle(swap_ack_toggle), .scan_pixel(scan_pixel),
        .ready(fb_ready), .frame_done_toggle(frame_done_toggle)
    );

    // counters use render order. render and display order match because the
    // renderer waits for each swap
    integer cycle_count = 0;
    integer frame_clear_writes [0:DISPLAY_FRAMES-1];
    integer frame_first_clear [0:DISPLAY_FRAMES-1];
    integer frame_final_done [0:DISPLAY_FRAMES-1];
    integer frame_swap_cycle [0:DISPLAY_FRAMES-1];
    integer triangle_start [0:DISPLAY_FRAMES-1][0:TRIANGLES-1];
    integer triangle_done [0:DISPLAY_FRAMES-1][0:TRIANGLES-1];
    integer triangle_tested [0:DISPLAY_FRAMES-1][0:TRIANGLES-1];
    integer triangle_writes [0:DISPLAY_FRAMES-1][0:TRIANGLES-1];
    integer ref_tested [0:FRAME_COUNT-1][0:TRIANGLES-1];
    integer ref_covered [0:FRAME_COUNT-1][0:TRIANGLES-1];
    integer render_index = 0;
    integer displayed_frames = 0;
    logic last_swap_ack = 0;

    // compare the new front buffer with the expected image after the swap
    task automatic check_display_frame(input integer display_index, input integer frame);
        integer checksum, expected_checksum, nonzero, expected_nonzero;
        logic [7:0] observed_pixel;
        begin
            checksum = 0;
            expected_checksum = 0;
            nonzero = 0;
            expected_nonzero = 0;
            for (integer i = 0; i < PIXELS; ++i) begin
                if (scan_buffer_select)
                    observed_pixel = frame_dut.memory1[i];
                else
                    observed_pixel = frame_dut.memory0[i];
                if (observed_pixel !== expected_frames[frame][i])
                    $fatal(1, "display frame %0d failed at pixel %0d: observed=0x%02x expected=0x%02x memory0=0x%02x memory1=0x%02x scan_buffer=%0d render_buffer=%0d",
                           display_index, i, observed_pixel, expected_frames[frame][i],
                           frame_dut.memory0[i], frame_dut.memory1[i],
                           scan_buffer_select, frame_dut.render_buffer);
                checksum = checksum * 33 + observed_pixel;
                expected_checksum = expected_checksum * 33 + expected_frames[frame][i];
                if (observed_pixel != 0) ++nonzero;
                if (expected_frames[frame][i] != 0) ++expected_nonzero;
            end
            if (checksum != expected_checksum || nonzero != expected_nonzero)
                $fatal(1, "display summary failed for frame %0d", display_index);
            $display("DISPLAY index=%0d scene=%0d buffer=%0d nonzero=%0d checksum=0x%08x",
                     display_index, frame, scan_buffer_select, nonzero, checksum);
        end
    endtask

    // count clear writes, candidate pixels, rasterizer writes, and timing
    // markers from the integration instance
    always @(posedge clk) begin
        if (!fb_reset) begin
            ++cycle_count;
            if (render_index < DISPLAY_FRAMES) begin
                if (frame_dut.write_enable && frame_dut.state == 0) begin
                    ++frame_clear_writes[render_index];
                    if (frame_first_clear[render_index] < 0)
                        frame_first_clear[render_index] = cycle_count;
                end
                if (frame_dut.draw.state == 2)
                    ++triangle_tested[render_index][frame_dut.triangle_idx];
                if (frame_dut.write_enable && frame_dut.state != 0 && frame_dut.draw.wr)
                    ++triangle_writes[render_index][frame_dut.triangle_idx];

                // a write to the front buffer could cause tearing
                if (frame_dut.write_enable &&
                    frame_dut.render_buffer == scan_buffer_select)
                    $fatal(1, "renderer wrote the selected front buffer");
            end
        end

        // sample state after nonblocking assignments settle
        #1;
        if (!fb_reset) begin
            if (render_index < DISPLAY_FRAMES) begin
                if (frame_dut.state == 1)
                    triangle_start[render_index][frame_dut.triangle_idx] = cycle_count;
                if (frame_dut.draw.done) begin
                    triangle_done[render_index][frame_dut.triangle_idx] = cycle_count;
                    if (frame_dut.triangle_idx == TRIANGLES - 1)
                        frame_final_done[render_index] = cycle_count;
                end
            end

            // a swap ack means the completed frame is now the scanout front
            // buffer
            if (swap_ack_toggle != last_swap_ack) begin
                last_swap_ack = swap_ack_toggle;
                if (displayed_frames < DISPLAY_FRAMES) begin
                    check_display_frame(displayed_frames,
                                        displayed_frames % FRAME_COUNT);
                    frame_swap_cycle[displayed_frames] = cycle_count;
                    ++displayed_frames;
                    ++render_index;
                end
            end
        end
    end

    initial begin
        // build expected images and stats for all frames
        for (integer frame = 0; frame < FRAME_COUNT; ++frame) begin
            reference_triangle(frame, 0, 1'b1,
                               ref_tested[frame][0], ref_covered[frame][0]);
            for (integer triangle = 1; triangle < TRIANGLES; ++triangle)
                reference_triangle(frame, triangle, 1'b0,
                                   ref_tested[frame][triangle],
                                   ref_covered[frame][triangle]);
        end

        // clear integration counters before reset is released
        for (integer frame = 0; frame < DISPLAY_FRAMES; ++frame) begin
            frame_clear_writes[frame] = 0;
            frame_first_clear[frame] = -1;
            frame_final_done[frame] = -1;
            frame_swap_cycle[frame] = -1;
            for (integer triangle = 0; triangle < TRIANGLES; ++triangle) begin
                triangle_start[frame][triangle] = -1;
                triangle_done[frame][triangle] = -1;
                triangle_tested[frame][triangle] = 0;
                triangle_writes[frame][triangle] = 0;
            end
        end

        // let the rasterizer see reset before its tests
        repeat (2) @(negedge clk);
        unit_reset = 0;
        for (integer triangle = 0; triangle < TRIANGLES; ++triangle)
            check_unit(triangle);

        // rebuild expected images before the integration render
        for (integer frame = 0; frame < FRAME_COUNT; ++frame) begin
            reference_triangle(frame, 0, 1'b1,
                               ref_tested[frame][0], ref_covered[frame][0]);
            for (integer triangle = 1; triangle < TRIANGLES; ++triangle)
                reference_triangle(frame, triangle, 1'b0,
                                   ref_tested[frame][triangle],
                                   ref_covered[frame][triangle]);
        end

        // release renderer and scanout together. the first frame appears after
        // the first back-buffer swap
        fb_reset = 0;
        while (displayed_frames < DISPLAY_FRAMES) begin
            @(negedge clk);
            if (cycle_count > 5000000)
                $fatal(1, "animation did not display five frames");
        end
        #2;

        // check every frame, including the loop back to frame zero
        for (integer frame = 0; frame < DISPLAY_FRAMES; ++frame) begin
            if (frame_clear_writes[frame] != PIXELS)
                $fatal(1, "frame %0d clear writes=%0d expected=%0d",
                       frame, frame_clear_writes[frame], PIXELS);
            if (frame_first_clear[frame] < 0 || frame_final_done[frame] < 0 ||
                frame_swap_cycle[frame] < 0)
                $fatal(1, "missing timing marker for frame %0d", frame);

            $display("FRAME index=%0d scene=%0d clear_cycles=%0d render_cycles=%0d display_wait_cycles=%0d",
                     frame, frame % FRAME_COUNT, frame_clear_writes[frame],
                     frame_final_done[frame] - frame_first_clear[frame] + 1,
                     frame_swap_cycle[frame] - frame_final_done[frame]);

            for (integer triangle = 0; triangle < TRIANGLES; ++triangle) begin
                if (triangle_start[frame][triangle] < 0 ||
                    triangle_done[frame][triangle] < 0)
                    $fatal(1, "missing triangle timing for frame %0d triangle %0d",
                           frame, triangle);
                if (triangle_tested[frame][triangle] !=
                        ref_tested[frame % FRAME_COUNT][triangle] ||
                    triangle_writes[frame][triangle] !=
                        ref_covered[frame % FRAME_COUNT][triangle])
                    $fatal(1, "triangle statistics failed for frame %0d triangle %0d",
                           frame, triangle);
                $display("FRAME triangle=%0d index=%0d launch_to_done_cycles=%0d tested=%0d covered=%0d writes=%0d",
                         triangle, frame,
                         triangle_done[frame][triangle] -
                         triangle_start[frame][triangle] + 1,
                         triangle_tested[frame][triangle],
                         ref_covered[frame % FRAME_COUNT][triangle],
                         triangle_writes[frame][triangle]);
            end
        end

        $display("FIVE DISPLAYED FRAMES PASSED");
        $finish;
    end
endmodule
