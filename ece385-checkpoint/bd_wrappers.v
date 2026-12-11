// plain verilog boundaries for vivado block-design module references.
// all behavior remains in the existing systemverilog modules.

module urbana_video_bd (
    input wire Clk, reset_rtl_0, ready, frame_done_toggle,
    input wire [7:0] scan_pixel,
    output wire pixel_clk, render_reset, scan_buffer_select, swap_ack_toggle,
    output wire [16:0] scan_addr,
    output wire hdmi_tmds_clk_p, hdmi_tmds_clk_n,
    output wire [2:0] hdmi_tmds_data_p, hdmi_tmds_data_n
);
    urbana_video impl (
        .Clk(Clk),
        .reset_rtl_0(reset_rtl_0),
        .ready(ready),
        .frame_done_toggle(frame_done_toggle),
        .scan_pixel(scan_pixel),
        .pixel_clk(pixel_clk),
        .render_reset(render_reset),
        .scan_buffer_select(scan_buffer_select),
        .swap_ack_toggle(swap_ack_toggle),
        .scan_addr(scan_addr),
        .hdmi_tmds_clk_p(hdmi_tmds_clk_p),
        .hdmi_tmds_clk_n(hdmi_tmds_clk_n),
        .hdmi_tmds_data_p(hdmi_tmds_data_p),
        .hdmi_tmds_data_n(hdmi_tmds_data_n)
    );
endmodule

module ddr_gpu_framebuffer_bd (
    (* X_INTERFACE_INFO = "xilinx.com:signal:clock:1.0 clk CLK" *)
    (* X_INTERFACE_PARAMETER = "ASSOCIATED_BUSIF M_AXI, ASSOCIATED_RESET reset, FREQ_HZ 100000000" *)
    input wire clk,
    (* X_INTERFACE_INFO = "xilinx.com:signal:reset:1.0 reset RST" *)
    (* X_INTERFACE_PARAMETER = "POLARITY ACTIVE_HIGH" *)
    input wire reset,
    input wire pixel_clk, enable, init_calib_complete,
    input wire requested_video,
    output wire active_video,
    input wire [16:0] scan_addr,
    input wire scan_buffer_select, swap_ack_toggle,
    output wire [7:0] scan_pixel,
    output wire ready, frame_done_toggle, error,
    output wire [31:0] frame_index,
    output wire [63:0] render_cycles, display_wait_cycles,
    output wire [31:0] tested_pixels, covered_pixels, triangle_count,
    output wire [31:0] expected_checksum, expected_nonzero,
    (* X_INTERFACE_INFO = "xilinx.com:interface:aximm:1.0 M_AXI ARADDR" *)
    (* X_INTERFACE_PARAMETER = "PROTOCOL AXI4, DATA_WIDTH 32, ADDR_WIDTH 32, READ_WRITE_MODE READ_ONLY, MAX_BURST_LENGTH 4, NUM_READ_OUTSTANDING 1" *)
    output wire [31:0] m_axi_araddr,
    (* X_INTERFACE_INFO = "xilinx.com:interface:aximm:1.0 M_AXI ARLEN" *)
    output wire [7:0] m_axi_arlen,
    (* X_INTERFACE_INFO = "xilinx.com:interface:aximm:1.0 M_AXI ARSIZE" *)
    output wire [2:0] m_axi_arsize,
    (* X_INTERFACE_INFO = "xilinx.com:interface:aximm:1.0 M_AXI ARBURST" *)
    output wire [1:0] m_axi_arburst,
    (* X_INTERFACE_INFO = "xilinx.com:interface:aximm:1.0 M_AXI ARLOCK" *)
    output wire m_axi_arlock,
    (* X_INTERFACE_INFO = "xilinx.com:interface:aximm:1.0 M_AXI ARCACHE" *)
    output wire [3:0] m_axi_arcache,
    (* X_INTERFACE_INFO = "xilinx.com:interface:aximm:1.0 M_AXI ARPROT" *)
    output wire [2:0] m_axi_arprot,
    (* X_INTERFACE_INFO = "xilinx.com:interface:aximm:1.0 M_AXI ARQOS" *)
    output wire [3:0] m_axi_arqos,
    (* X_INTERFACE_INFO = "xilinx.com:interface:aximm:1.0 M_AXI ARVALID" *)
    output wire m_axi_arvalid,
    (* X_INTERFACE_INFO = "xilinx.com:interface:aximm:1.0 M_AXI ARREADY" *)
    input wire m_axi_arready,
    (* X_INTERFACE_INFO = "xilinx.com:interface:aximm:1.0 M_AXI RDATA" *)
    input wire [31:0] m_axi_rdata,
    (* X_INTERFACE_INFO = "xilinx.com:interface:aximm:1.0 M_AXI RRESP" *)
    input wire [1:0] m_axi_rresp,
    (* X_INTERFACE_INFO = "xilinx.com:interface:aximm:1.0 M_AXI RLAST" *)
    input wire m_axi_rlast,
    (* X_INTERFACE_INFO = "xilinx.com:interface:aximm:1.0 M_AXI RVALID" *)
    input wire m_axi_rvalid,
    (* X_INTERFACE_INFO = "xilinx.com:interface:aximm:1.0 M_AXI RREADY" *)
    output wire m_axi_rready
);
    ddr_gpu_framebuffer impl (
        .requested_video(requested_video),
        .active_video(active_video),
        .clk(clk),
        .reset(reset),
        .pixel_clk(pixel_clk),
        .enable(enable),
        .init_calib_complete(init_calib_complete),
        .scan_addr(scan_addr),
        .scan_buffer_select(scan_buffer_select),
        .swap_ack_toggle(swap_ack_toggle),
        .scan_pixel(scan_pixel),
        .ready(ready),
        .frame_done_toggle(frame_done_toggle),
        .error(error),
        .frame_index(frame_index),
        .render_cycles(render_cycles),
        .display_wait_cycles(display_wait_cycles),
        .tested_pixels(tested_pixels),
        .covered_pixels(covered_pixels),
        .triangle_count(triangle_count),
        .expected_checksum(expected_checksum),
        .expected_nonzero(expected_nonzero),
        .m_axi_araddr(m_axi_araddr),
        .m_axi_arlen(m_axi_arlen),
        .m_axi_arsize(m_axi_arsize),
        .m_axi_arburst(m_axi_arburst),
        .m_axi_arlock(m_axi_arlock),
        .m_axi_arcache(m_axi_arcache),
        .m_axi_arprot(m_axi_arprot),
        .m_axi_arqos(m_axi_arqos),
        .m_axi_arvalid(m_axi_arvalid),
        .m_axi_arready(m_axi_arready),
        .m_axi_rdata(m_axi_rdata),
        .m_axi_rresp(m_axi_rresp),
        .m_axi_rlast(m_axi_rlast),
        .m_axi_rvalid(m_axi_rvalid),
        .m_axi_rready(m_axi_rready)
    );
endmodule

module cpu_framebuffer_bd (
    // this version exposes the framebuffer through a 32-bit axi bram
    // controller interface for the microblaze software rasterizer.
    (* X_INTERFACE_INFO = "xilinx.com:interface:bram:1.0 BRAM_PORTA CLK" *)
    input wire bram_clk,
    (* X_INTERFACE_INFO = "xilinx.com:interface:bram:1.0 BRAM_PORTA EN" *)
    input wire bram_en,
    (* X_INTERFACE_INFO = "xilinx.com:interface:bram:1.0 BRAM_PORTA ADDR" *)
    (* X_INTERFACE_PARAMETER = "MEM_SIZE 262144, MEM_WIDTH 32, MEM_ECC NONE, MASTER_TYPE OTHER, READ_LATENCY 1" *)
    input wire [17:0] bram_addr,
    (* X_INTERFACE_INFO = "xilinx.com:interface:bram:1.0 BRAM_PORTA WE" *)
    input wire [3:0] bram_we,
    (* X_INTERFACE_INFO = "xilinx.com:interface:bram:1.0 BRAM_PORTA DIN" *)
    input wire [31:0] bram_wrdata,
    (* X_INTERFACE_INFO = "xilinx.com:interface:bram:1.0 BRAM_PORTA DOUT" *)
    output wire [31:0] bram_rddata,
    input wire pixel_clk,
    input wire [16:0] scan_addr,
    input wire scan_buffer_select,
    output wire [7:0] scan_pixel
);
    cpu_framebuffer impl (
        .bram_clk(bram_clk),
        .bram_en(bram_en),
        .bram_addr(bram_addr),
        .bram_we(bram_we),
        .bram_wrdata(bram_wrdata),
        .bram_rddata(bram_rddata),
        .pixel_clk(pixel_clk),
        .scan_addr(scan_addr),
        .scan_buffer_select(scan_buffer_select),
        .scan_pixel(scan_pixel)
    );
endmodule

module scanout_status_bd (
    input wire clk, reset, swap_ack_toggle,
    output wire swap_ack_sync
);
    scanout_status impl (
        .clk(clk),
        .reset(reset),
        .swap_ack_toggle(swap_ack_toggle),
        .swap_ack_sync(swap_ack_sync)
    );
endmodule
