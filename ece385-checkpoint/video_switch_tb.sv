`timescale 1ns/1ps
module video_switch_tb;
    logic clk = 0, pixel_clk = 0, reset = 1;
    always #5 clk = ~clk;
    always #1 pixel_clk = ~pixel_clk;
    wire [31:0] m_axi_araddr;
    wire [7:0] m_axi_arlen;
    wire [2:0] m_axi_arsize, m_axi_arprot;
    wire [1:0] m_axi_arburst;
    wire m_axi_arlock, m_axi_arvalid, m_axi_rready;
    wire [3:0] m_axi_arcache, m_axi_arqos;
    logic m_axi_arready = 0, m_axi_rvalid = 0, m_axi_rlast = 0;
    logic [31:0] m_axi_rdata = 0;
    logic [1:0] m_axi_rresp = 0;
    wire [16:0] scan_addr;
    wire [7:0] scan_pixel;
    wire ready, frame_done_toggle, scan_buffer_select, swap_ack_toggle, error;
    wire [31:0] frame_index, tested_pixels, covered_pixels, triangle_count;
    wire [31:0] expected_checksum, expected_nonzero;
    wire [63:0] render_cycles, display_wait_cycles;
    wire [3:0] red, green, blue;
    wire hsync, vsync, active;
    logic btn1 = 0, btn2 = 0;
    wire requested_video;
    video_selector selector (.clk(clk), .reset(reset), .btn1(btn1), .btn2(btn2), .requested_video(requested_video));
    wire active_video;
    ddr_gpu_framebuffer dut (.enable(1'b1), .init_calib_complete(1'b1), .*);
    // snapshot actual bank contents at each swap, before the delayed image check.
    // avoid continuously tracing every memory word during framebuffer writes.
    logic [31:0] framebuffer_words [0:38399];
    for (genvar bank = 0; bank < 38; bank = bank + 1) begin : framebuffer_view
        always @(scan_buffer_select)
            for (integer offset = 0; offset < 1024; offset = offset + 1)
                if (bank*1024 + offset < 38400)
                    framebuffer_words[bank*1024 + offset] = dut.buffers.banks[bank].memory[offset];
    end
    scanout scan (.*);
    logic [31:0] memory [0:19999];
    logic [31:0] expected_stats [0:9];
    logic [31:0] memory2 [0:19999];
    integer expected_video [0:10];
    integer expected_index [0:10];
    logic [7:0] expected_pixels [0:383999];
    string asset_file, asset2_file, pixel_file, stats_file;
    integer fault = 0, cycle = 0, beat = 0, word_base = 0;
    integer displayed = 0, completed = 0, clears = 0, writes = 0;
    logic pending = 0, done_seen = 0, ack_seen = 0;
    logic transaction_video = 0;
    time render_complete_time;

    // axi model stalls address and data channels independently and holds
    // response payloads until accepted. all records are fetched from this model.
    always @(posedge clk) begin
        if (reset) begin
            cycle <= 0; pending <= 0; m_axi_arready <= 0; m_axi_rvalid <= 0;
            done_seen <= 0; completed = 0; clears = 0; writes = 0;
        end else begin
            if (pending && active_video != transaction_video)
                $fatal(1, "video changed during outstanding axi read");
            cycle <= cycle + 1;
            m_axi_arready <= !pending && cycle % 5 != 0 && fault != 6;
            if (m_axi_arvalid && m_axi_arready) begin
                if (pending || m_axi_araddr < (active_video ? 32'h84000000 : 32'h82000000) ||
                    m_axi_araddr >= (active_video ? 32'h84000000 + memory2[2] : 32'h82000000 + memory[2]) ||
                    m_axi_araddr[3:0] != 0 || m_axi_arlen != 3 ||
                    m_axi_arsize != 2 || m_axi_arburst != 1)
                    $fatal(1, "invalid axi request");
                word_base <= (m_axi_araddr - (active_video ? 32'h84000000 : 32'h82000000)) / 4;
                transaction_video <= active_video;
                pending <= 1; beat <= 0; m_axi_arready <= 0;
            end
            if (m_axi_rvalid && m_axi_rready) begin
                m_axi_rvalid <= 0;
                if (beat == 3) pending <= 0;
                else beat <= beat + 1;
            end
            if (pending && !m_axi_rvalid && cycle % 7 != 0) begin
                m_axi_rdata <= active_video ? memory2[word_base+beat] : memory[word_base+beat];
                m_axi_rresp <= fault == 4 ? 2'b10 : 0;
                m_axi_rlast <= fault == 5 ? (beat == 1) : (beat == 3);
                m_axi_rvalid <= 1;
            end
            if (dut.write_enable) begin
                if (dut.render_buffer == scan_buffer_select)
                    $fatal(1, "front buffer write");
                if (dut.write_addr >= 76800) $fatal(1, "bad pixel address");
                if (dut.renderer.state == 3) clears = clears + 1;
                else writes = writes + 1;
            end
            if (frame_done_toggle != done_seen) begin
                done_seen <= frame_done_toggle;
                if (clears != 76800 || writes != covered_pixels ||
                    tested_pixels != expected_stats[(active_video*3+frame_index)*2] ||
                    covered_pixels != expected_stats[(active_video*3+frame_index)*2+1] ||
                    render_cycles < 76800 + tested_pixels)
                    $fatal(1, "render statistics mismatch frame=%0d", frame_index);
                $display("DDR frame=%0d triangles=%0d clear_writes=%0d tested=%0d covered=%0d writes=%0d render_cycles=%0d render_time_ns=%0d",
                    frame_index, triangle_count, clears, tested_pixels, covered_pixels,
                    writes, render_cycles, render_cycles*10);
                if (completed >= 11 || active_video != expected_video[completed] || frame_index != expected_index[completed])
                    $fatal(1, "unexpected video/frame completed=%0d video=%0d frame=%0d", completed, active_video, frame_index);
                completed = completed + 1; clears = 0; writes = 0;
                render_complete_time = $time;
            end
            if (error) begin
                if (!fault) $fatal(1, "unexpected renderer error");
                if (frame_done_toggle || ready) $fatal(1, "published invalid frame");
                $display("fault=%0d correctly rejected", fault);
                $finish;
            end
        end
    end

    // inspect actual packed memory, not the legacy framebuffer's shadow arrays.
    task automatic check_frame(input integer index);
        reg [7:0] pixel;
        reg [31:0] hash;
        integer nonzero, base;
        begin
            base = scan_buffer_select ? 19200 : 0;
            hash = 0; nonzero = 0;
            for (integer p = 0; p < 76800; p = p+1) begin
                pixel = framebuffer_words[base+p/4][8*(p%4) +: 8];
                if (pixel !== expected_pixels[index*76800+p])
                    $fatal(1, "frame=%0d pixel=%0d actual=%x expected=%x", index, p, pixel, expected_pixels[index*76800+p]);
                hash = hash*33 + pixel;
                if (pixel != 0) nonzero = nonzero + 1;
            end
            if (hash != expected_checksum || nonzero != expected_nonzero)
                $fatal(1, "checksum mismatch");
            $display("DISPLAY frame=%0d checksum=%08x nonzero=%0d PASS", index, hash, nonzero);
        end
    endtask
    always @(posedge pixel_clk) begin : display_checks
        reg boundary;
        reg [16:0] address;
        boundary = scan.x == 799 && scan.y == 524;
        address = scan_addr;
        #1;
        if (reset) begin ack_seen = 0; displayed = 0; end
        else begin
            if (swap_ack_toggle != ack_seen) begin
                if (!boundary) $fatal(1, "swap outside frame boundary");
                ack_seen = swap_ack_toggle;
                if (active_video != expected_video[displayed] || frame_index != expected_index[displayed])
                    $fatal(1, "unexpected displayed video/frame");
                check_frame(active_video*3+frame_index);
                $display("DISPLAY video=%0d frame=%0d display_wait_ns=%0d", active_video+1, frame_index, $time-render_complete_time);
                displayed = displayed + 1;
                if (displayed == 11) begin
                    if (completed != 11) $fatal(1, "missing renders");
                    $display("eleven displayed frames: both videos, loops, restarts and button switching PASS");
                    $finish;
                end
            end
            if (active && scan.show_frame && displayed != 0 &&
                scan_pixel !== expected_pixels[(expected_video[displayed-1]*3+expected_index[displayed-1])*76800+address])
                $fatal(1, "scanout read path mismatch");
        end
    end
    initial begin
        if (!$value$plusargs("ASSET=%s", asset_file) ||
            !$value$plusargs("ASSET2=%s", asset2_file) ||
            !$value$plusargs("PIXELS=%s", pixel_file) ||
            !$value$plusargs("STATS=%s", stats_file)) $fatal(1, "missing fixture paths");
        if (!$value$plusargs("FAULT=%d", fault)) fault = 0;
        $readmemh(asset_file, memory);
        $readmemh(asset2_file, memory2);
        $readmemh(pixel_file, expected_pixels);
        $readmemh(stats_file, expected_stats);
        case (fault)
            1: memory[0] = 0;
            2: memory[4] = 32'hfffffff0;
            3: memory[memory[4]/4] = 32'h00007fff;
            7: memory[memory[4]/4+3] = 32'h00000201;
        endcase
        expected_video[0]=0; expected_index[0]=0;
        expected_video[1]=0; expected_index[1]=1;
        expected_video[2]=0; expected_index[2]=2;
        expected_video[3]=0; expected_index[3]=0;
        expected_video[4]=1; expected_index[4]=0;
        expected_video[5]=1; expected_index[5]=1;
        expected_video[6]=1; expected_index[6]=0;
        expected_video[7]=0; expected_index[7]=0;
        expected_video[8]=1; expected_index[8]=0;
        expected_video[9]=0; expected_index[9]=0;
        expected_video[10]=0; expected_index[10]=1;
        #101; reset = 0;
        if ($test$plusargs("RESET_MID")) begin
            repeat (300) @(negedge clk);
            reset = 1;
            repeat (8) @(negedge clk);
            reset = 0;
        end
    end
    task automatic buttons(input logic one, two);
        @(negedge clk); btn1 = one; btn2 = two;
        repeat (6) @(negedge clk);
    endtask
    initial begin
        wait (!reset);
        // holding and bouncing the current choice must not restart its loop.
        buttons(1,0); buttons(0,0); buttons(1,0); buttons(0,0);
        buttons(1,1);
        if (requested_video !== 0) $fatal(1, "simultaneous buttons changed selection");
        buttons(0,0);
        wait (completed == 3 && dut.renderer.state == 3);
        buttons(0,1);
        if (requested_video !== 1) $fatal(1, "btn2 did not latch");
        // a held request spans multiple frames and a complete video-two loop.
        wait (completed == 5 && dut.renderer.state == 3);
        buttons(1,1);
        if (requested_video !== 1) $fatal(1, "simultaneous buttons lost video two");
        buttons(0,1);
        wait (completed == 6 && dut.renderer.state == 6);
        buttons(1,0); buttons(0,0);
        wait (completed == 7 && dut.renderer.state == 9);
        buttons(0,1); buttons(0,0);
        wait (completed == 9 && dut.renderer.state == 12);
        buttons(1,0); buttons(0,0);
        wait (completed == 9 && dut.renderer.state == 3);
        // latest exclusive request wins; both asserted retains that request.
        buttons(0,1); buttons(0,0); buttons(1,0); buttons(1,1); buttons(0,0);
        if (requested_video !== 0) $fatal(1, "latest request was not retained");
    end
    initial begin #100000000; $fatal(1, "watchdog timeout"); end
endmodule
