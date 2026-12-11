module ddr_gpu_framebuffer (
    (* X_INTERFACE_INFO = "xilinx.com:signal:clock:1.0 clk CLK" *)
    (* X_INTERFACE_PARAMETER = "ASSOCIATED_BUSIF M_AXI, ASSOCIATED_RESET reset, FREQ_HZ 100000000" *)
    input logic clk,
    (* X_INTERFACE_INFO = "xilinx.com:signal:reset:1.0 reset RST" *)
    (* X_INTERFACE_PARAMETER = "POLARITY ACTIVE_HIGH" *)
    input logic reset,
    input logic pixel_clk, enable, init_calib_complete,
    input logic requested_video,
    output logic active_video,
    input logic [16:0] scan_addr,
    input logic scan_buffer_select, swap_ack_toggle,
    output logic [7:0] scan_pixel,
    output logic ready, frame_done_toggle, error,
    output logic [31:0] frame_index,
    output logic [63:0] render_cycles, display_wait_cycles,
    output logic [31:0] tested_pixels, covered_pixels, triangle_count,
    output logic [31:0] expected_checksum, expected_nonzero,
    (* X_INTERFACE_INFO = "xilinx.com:interface:aximm:1.0 M_AXI ARADDR" *)
    (* X_INTERFACE_PARAMETER = "PROTOCOL AXI4, DATA_WIDTH 32, ADDR_WIDTH 32, READ_WRITE_MODE READ_ONLY, MAX_BURST_LENGTH 4, NUM_READ_OUTSTANDING 1" *)
    output logic [31:0] m_axi_araddr,
    (* X_INTERFACE_INFO = "xilinx.com:interface:aximm:1.0 M_AXI ARLEN" *)
    output logic [7:0] m_axi_arlen,
    (* X_INTERFACE_INFO = "xilinx.com:interface:aximm:1.0 M_AXI ARSIZE" *)
    output logic [2:0] m_axi_arsize,
    (* X_INTERFACE_INFO = "xilinx.com:interface:aximm:1.0 M_AXI ARBURST" *)
    output logic [1:0] m_axi_arburst,
    (* X_INTERFACE_INFO = "xilinx.com:interface:aximm:1.0 M_AXI ARLOCK" *)
    output logic m_axi_arlock,
    (* X_INTERFACE_INFO = "xilinx.com:interface:aximm:1.0 M_AXI ARCACHE" *)
    output logic [3:0] m_axi_arcache,
    (* X_INTERFACE_INFO = "xilinx.com:interface:aximm:1.0 M_AXI ARPROT" *)
    output logic [2:0] m_axi_arprot,
    (* X_INTERFACE_INFO = "xilinx.com:interface:aximm:1.0 M_AXI ARQOS" *)
    output logic [3:0] m_axi_arqos,
    (* X_INTERFACE_INFO = "xilinx.com:interface:aximm:1.0 M_AXI ARVALID" *)
    output logic m_axi_arvalid,
    (* X_INTERFACE_INFO = "xilinx.com:interface:aximm:1.0 M_AXI ARREADY" *)
    input logic m_axi_arready,
    (* X_INTERFACE_INFO = "xilinx.com:interface:aximm:1.0 M_AXI RDATA" *)
    input logic [31:0] m_axi_rdata,
    (* X_INTERFACE_INFO = "xilinx.com:interface:aximm:1.0 M_AXI RRESP" *)
    input logic [1:0] m_axi_rresp,
    (* X_INTERFACE_INFO = "xilinx.com:interface:aximm:1.0 M_AXI RLAST" *)
    input logic m_axi_rlast,
    (* X_INTERFACE_INFO = "xilinx.com:interface:aximm:1.0 M_AXI RVALID" *)
    input logic m_axi_rvalid,
    (* X_INTERFACE_INFO = "xilinx.com:interface:aximm:1.0 M_AXI RREADY" *)
    output logic m_axi_rready
);
    localparam logic [17:0] FRAMEBUFFER_BYTES = 18'd76800;

    logic request_valid, request_ready, record_valid, record_ready, reader_error;
    logic [31:0] request_addr;
    logic [127:0] record_data;
    logic render_buffer, write_enable;
    logic [16:0] write_addr;
    logic [7:0] write_pixel;

    // connect the ddr framebuffer to the video path
    (* ASYNC_REG = "TRUE" *) logic calibrated_meta, calibrated;
    
    always_ff @(posedge clk) begin
        if (reset) begin calibrated_meta <= 0; calibrated <= 0; end
        else begin calibrated_meta <= init_calib_complete; calibrated <= calibrated_meta; end
    end

    axi_scene_reader reader (.error(reader_error), .*);
    scene_stream_renderer renderer (
        .clk(clk), .reset(reset), .enable(enable && calibrated),
        .requested_video(requested_video), .active_video(active_video),
        .request_valid(request_valid), .request_ready(request_ready), .request_addr(request_addr),
        .record_valid(record_valid), .record_ready(record_ready), .record_data(record_data),
        .reader_error(reader_error), .swap_ack_toggle(swap_ack_toggle),
        .ready(ready), .frame_done_toggle(frame_done_toggle), .render_buffer(render_buffer),
        .error(error), .write_enable(write_enable), .write_addr(write_addr), .write_pixel(write_pixel),
        .frame_index(frame_index), .render_cycles(render_cycles), .display_wait_cycles(display_wait_cycles),
        .tested_pixels(tested_pixels), .covered_pixels(covered_pixels), .triangle_count(triangle_count),
        .expected_checksum(expected_checksum), .expected_nonzero(expected_nonzero)
    );
    // use the same packed two-buffer layout as the cpu board
    logic [17:0] byte_address;
    assign byte_address = (render_buffer ? FRAMEBUFFER_BYTES : 18'd0) +
                          {1'b0, write_addr};
    cpu_framebuffer buffers (
        .bram_clk(clk), .bram_en(write_enable), .bram_addr(byte_address),
        .bram_we(4'b0001 << byte_address[1:0]), .bram_wrdata({4{write_pixel}}),
        .bram_rddata(), .pixel_clk(pixel_clk), .scan_addr(scan_addr),
        .scan_buffer_select(scan_buffer_select), .scan_pixel(scan_pixel)
    );
endmodule
