//Copyright 1986-2022 Xilinx, Inc. All Rights Reserved.
//Copyright 2022-2025 Advanced Micro Devices, Inc. All Rights Reserved.
//--------------------------------------------------------------------------------
//Tool Version: Vivado v.2025.2 (win64) Build 6299465 Fri Nov 14 19:35:11 GMT 2025
//Date        : Fri Dec 11 13:10:35 2026
//Host        : AAOmnibook running 64-bit major release  (build 9200)
//Command     : generate_target mb_block_wrapper.bd
//Design      : mb_block_wrapper
//Purpose     : IP block netlist
//--------------------------------------------------------------------------------
`timescale 1 ps / 1 ps

module mb_block_wrapper
   (DDR3_0_addr,
    DDR3_0_ba,
    DDR3_0_cas_n,
    DDR3_0_ck_n,
    DDR3_0_ck_p,
    DDR3_0_cke,
    DDR3_0_cs_n,
    DDR3_0_dm,
    DDR3_0_dq,
    DDR3_0_dqs_n,
    DDR3_0_dqs_p,
    DDR3_0_odt,
    DDR3_0_ras_n,
    DDR3_0_reset_n,
    DDR3_0_we_n,
    S01_AXI_0_araddr,
    S01_AXI_0_arprot,
    S01_AXI_0_arready,
    S01_AXI_0_arvalid,
    S01_AXI_0_awaddr,
    S01_AXI_0_awprot,
    S01_AXI_0_awready,
    S01_AXI_0_awvalid,
    S01_AXI_0_bready,
    S01_AXI_0_bresp,
    S01_AXI_0_bvalid,
    S01_AXI_0_rdata,
    S01_AXI_0_rready,
    S01_AXI_0_rresp,
    S01_AXI_0_rvalid,
    S01_AXI_0_wdata,
    S01_AXI_0_wready,
    S01_AXI_0_wstrb,
    S01_AXI_0_wvalid,
    diff_clock_rtl_0_clk_n,
    diff_clock_rtl_0_clk_p,
    gpio_rtl_0_tri_o,
    gpio_rtl_1_tri_i,
    gpio_rtl_2_tri_i,
    reset_rtl_0,
    uart_rtl_0_rxd,
    uart_rtl_0_txd);
  output [13:0]DDR3_0_addr;
  output [2:0]DDR3_0_ba;
  output DDR3_0_cas_n;
  output [0:0]DDR3_0_ck_n;
  output [0:0]DDR3_0_ck_p;
  output [0:0]DDR3_0_cke;
  output [0:0]DDR3_0_cs_n;
  output [0:0]DDR3_0_dm;
  inout [7:0]DDR3_0_dq;
  inout [0:0]DDR3_0_dqs_n;
  inout [0:0]DDR3_0_dqs_p;
  output [0:0]DDR3_0_odt;
  output DDR3_0_ras_n;
  output DDR3_0_reset_n;
  output DDR3_0_we_n;
  input [31:0]S01_AXI_0_araddr;
  input [2:0]S01_AXI_0_arprot;
  output [0:0]S01_AXI_0_arready;
  input [0:0]S01_AXI_0_arvalid;
  input [31:0]S01_AXI_0_awaddr;
  input [2:0]S01_AXI_0_awprot;
  output [0:0]S01_AXI_0_awready;
  input [0:0]S01_AXI_0_awvalid;
  input [0:0]S01_AXI_0_bready;
  output [1:0]S01_AXI_0_bresp;
  output [0:0]S01_AXI_0_bvalid;
  output [31:0]S01_AXI_0_rdata;
  input [0:0]S01_AXI_0_rready;
  output [1:0]S01_AXI_0_rresp;
  output [0:0]S01_AXI_0_rvalid;
  input [31:0]S01_AXI_0_wdata;
  output [0:0]S01_AXI_0_wready;
  input [3:0]S01_AXI_0_wstrb;
  input [0:0]S01_AXI_0_wvalid;
  input diff_clock_rtl_0_clk_n;
  input diff_clock_rtl_0_clk_p;
  output [3:0]gpio_rtl_0_tri_o;
  input [31:0]gpio_rtl_1_tri_i;
  input [1:0]gpio_rtl_2_tri_i;
  input reset_rtl_0;
  input uart_rtl_0_rxd;
  output uart_rtl_0_txd;

  wire [13:0]DDR3_0_addr;
  wire [2:0]DDR3_0_ba;
  wire DDR3_0_cas_n;
  wire [0:0]DDR3_0_ck_n;
  wire [0:0]DDR3_0_ck_p;
  wire [0:0]DDR3_0_cke;
  wire [0:0]DDR3_0_cs_n;
  wire [0:0]DDR3_0_dm;
  wire [7:0]DDR3_0_dq;
  wire [0:0]DDR3_0_dqs_n;
  wire [0:0]DDR3_0_dqs_p;
  wire [0:0]DDR3_0_odt;
  wire DDR3_0_ras_n;
  wire DDR3_0_reset_n;
  wire DDR3_0_we_n;
  wire [31:0]S01_AXI_0_araddr;
  wire [2:0]S01_AXI_0_arprot;
  wire [0:0]S01_AXI_0_arready;
  wire [0:0]S01_AXI_0_arvalid;
  wire [31:0]S01_AXI_0_awaddr;
  wire [2:0]S01_AXI_0_awprot;
  wire [0:0]S01_AXI_0_awready;
  wire [0:0]S01_AXI_0_awvalid;
  wire [0:0]S01_AXI_0_bready;
  wire [1:0]S01_AXI_0_bresp;
  wire [0:0]S01_AXI_0_bvalid;
  wire [31:0]S01_AXI_0_rdata;
  wire [0:0]S01_AXI_0_rready;
  wire [1:0]S01_AXI_0_rresp;
  wire [0:0]S01_AXI_0_rvalid;
  wire [31:0]S01_AXI_0_wdata;
  wire [0:0]S01_AXI_0_wready;
  wire [3:0]S01_AXI_0_wstrb;
  wire [0:0]S01_AXI_0_wvalid;
  wire diff_clock_rtl_0_clk_n;
  wire diff_clock_rtl_0_clk_p;
  wire [3:0]gpio_rtl_0_tri_o;
  wire [31:0]gpio_rtl_1_tri_i;
  wire [1:0]gpio_rtl_2_tri_i;
  wire reset_rtl_0;
  wire uart_rtl_0_rxd;
  wire uart_rtl_0_txd;

  mb_block mb_block_i
       (.DDR3_0_addr(DDR3_0_addr),
        .DDR3_0_ba(DDR3_0_ba),
        .DDR3_0_cas_n(DDR3_0_cas_n),
        .DDR3_0_ck_n(DDR3_0_ck_n),
        .DDR3_0_ck_p(DDR3_0_ck_p),
        .DDR3_0_cke(DDR3_0_cke),
        .DDR3_0_cs_n(DDR3_0_cs_n),
        .DDR3_0_dm(DDR3_0_dm),
        .DDR3_0_dq(DDR3_0_dq),
        .DDR3_0_dqs_n(DDR3_0_dqs_n),
        .DDR3_0_dqs_p(DDR3_0_dqs_p),
        .DDR3_0_odt(DDR3_0_odt),
        .DDR3_0_ras_n(DDR3_0_ras_n),
        .DDR3_0_reset_n(DDR3_0_reset_n),
        .DDR3_0_we_n(DDR3_0_we_n),
        .S01_AXI_0_araddr(S01_AXI_0_araddr),
        .S01_AXI_0_arprot(S01_AXI_0_arprot),
        .S01_AXI_0_arready(S01_AXI_0_arready),
        .S01_AXI_0_arvalid(S01_AXI_0_arvalid),
        .S01_AXI_0_awaddr(S01_AXI_0_awaddr),
        .S01_AXI_0_awprot(S01_AXI_0_awprot),
        .S01_AXI_0_awready(S01_AXI_0_awready),
        .S01_AXI_0_awvalid(S01_AXI_0_awvalid),
        .S01_AXI_0_bready(S01_AXI_0_bready),
        .S01_AXI_0_bresp(S01_AXI_0_bresp),
        .S01_AXI_0_bvalid(S01_AXI_0_bvalid),
        .S01_AXI_0_rdata(S01_AXI_0_rdata),
        .S01_AXI_0_rready(S01_AXI_0_rready),
        .S01_AXI_0_rresp(S01_AXI_0_rresp),
        .S01_AXI_0_rvalid(S01_AXI_0_rvalid),
        .S01_AXI_0_wdata(S01_AXI_0_wdata),
        .S01_AXI_0_wready(S01_AXI_0_wready),
        .S01_AXI_0_wstrb(S01_AXI_0_wstrb),
        .S01_AXI_0_wvalid(S01_AXI_0_wvalid),
        .diff_clock_rtl_0_clk_n(diff_clock_rtl_0_clk_n),
        .diff_clock_rtl_0_clk_p(diff_clock_rtl_0_clk_p),
        .gpio_rtl_0_tri_o(gpio_rtl_0_tri_o),
        .gpio_rtl_1_tri_i(gpio_rtl_1_tri_i),
        .gpio_rtl_2_tri_i(gpio_rtl_2_tri_i),
        .reset_rtl_0(reset_rtl_0),
        .uart_rtl_0_rxd(uart_rtl_0_rxd),
        .uart_rtl_0_txd(uart_rtl_0_txd));
endmodule
