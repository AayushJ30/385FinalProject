//Copyright 1986-2022 Xilinx, Inc. All Rights Reserved.
//Copyright 2022-2025 Advanced Micro Devices, Inc. All Rights Reserved.
//--------------------------------------------------------------------------------
//Tool Version: Vivado v.2025.2 (win64) Build 6299465 Fri Nov 14 19:35:11 GMT 2025
//Date        : Fri Dec 11 16:13:01 2026
//Host        : AAOmnibook running 64-bit major release  (build 9200)
//Command     : generate_target mb_block_wrapper.bd
//Design      : mb_block_wrapper
//Purpose     : IP block netlist
//--------------------------------------------------------------------------------
`timescale 1 ps / 1 ps

module mb_block_wrapper
   (BRAM_PORTA_addr,
    BRAM_PORTA_clk,
    BRAM_PORTA_din,
    BRAM_PORTA_dout,
    BRAM_PORTA_en,
    BRAM_PORTA_rst,
    BRAM_PORTA_we,
    DDR3_1_addr,
    DDR3_1_ba,
    DDR3_1_cas_n,
    DDR3_1_ck_n,
    DDR3_1_ck_p,
    DDR3_1_cke,
    DDR3_1_dm,
    DDR3_1_dq,
    DDR3_1_dqs_n,
    DDR3_1_dqs_p,
    DDR3_1_odt,
    DDR3_1_ras_n,
    DDR3_1_reset_n,
    DDR3_1_we_n,
    diff_clock_rtl_0_clk_n,
    diff_clock_rtl_0_clk_p,
    gpio_rtl_0_tri_o,
    gpio_rtl_1_tri_i,
    gpio_rtl_2_tri_i,
    reset_rtl_0,
    uart_rtl_0_rxd,
    uart_rtl_0_txd);
  output [17:0]BRAM_PORTA_addr;
  output BRAM_PORTA_clk;
  output [31:0]BRAM_PORTA_din;
  input [31:0]BRAM_PORTA_dout;
  output BRAM_PORTA_en;
  output BRAM_PORTA_rst;
  output [3:0]BRAM_PORTA_we;
  output [12:0]DDR3_1_addr;
  output [2:0]DDR3_1_ba;
  output DDR3_1_cas_n;
  output [0:0]DDR3_1_ck_n;
  output [0:0]DDR3_1_ck_p;
  output [0:0]DDR3_1_cke;
  output [1:0]DDR3_1_dm;
  inout [15:0]DDR3_1_dq;
  inout [1:0]DDR3_1_dqs_n;
  inout [1:0]DDR3_1_dqs_p;
  output [0:0]DDR3_1_odt;
  output DDR3_1_ras_n;
  output DDR3_1_reset_n;
  output DDR3_1_we_n;
  input diff_clock_rtl_0_clk_n;
  input diff_clock_rtl_0_clk_p;
  output [31:0]gpio_rtl_0_tri_o;
  input [31:0]gpio_rtl_1_tri_i;
  input [31:0]gpio_rtl_2_tri_i;
  input reset_rtl_0;
  input uart_rtl_0_rxd;
  output uart_rtl_0_txd;

  wire [17:0]BRAM_PORTA_addr;
  wire BRAM_PORTA_clk;
  wire [31:0]BRAM_PORTA_din;
  wire [31:0]BRAM_PORTA_dout;
  wire BRAM_PORTA_en;
  wire BRAM_PORTA_rst;
  wire [3:0]BRAM_PORTA_we;
  wire [12:0]DDR3_1_addr;
  wire [2:0]DDR3_1_ba;
  wire DDR3_1_cas_n;
  wire [0:0]DDR3_1_ck_n;
  wire [0:0]DDR3_1_ck_p;
  wire [0:0]DDR3_1_cke;
  wire [1:0]DDR3_1_dm;
  wire [15:0]DDR3_1_dq;
  wire [1:0]DDR3_1_dqs_n;
  wire [1:0]DDR3_1_dqs_p;
  wire [0:0]DDR3_1_odt;
  wire DDR3_1_ras_n;
  wire DDR3_1_reset_n;
  wire DDR3_1_we_n;
  wire diff_clock_rtl_0_clk_n;
  wire diff_clock_rtl_0_clk_p;
  wire [31:0]gpio_rtl_0_tri_o;
  wire [31:0]gpio_rtl_1_tri_i;
  wire [31:0]gpio_rtl_2_tri_i;
  wire reset_rtl_0;
  wire uart_rtl_0_rxd;
  wire uart_rtl_0_txd;

  mb_block mb_block_i
       (.BRAM_PORTA_addr(BRAM_PORTA_addr),
        .BRAM_PORTA_clk(BRAM_PORTA_clk),
        .BRAM_PORTA_din(BRAM_PORTA_din),
        .BRAM_PORTA_dout(BRAM_PORTA_dout),
        .BRAM_PORTA_en(BRAM_PORTA_en),
        .BRAM_PORTA_rst(BRAM_PORTA_rst),
        .BRAM_PORTA_we(BRAM_PORTA_we),
        .DDR3_1_addr(DDR3_1_addr),
        .DDR3_1_ba(DDR3_1_ba),
        .DDR3_1_cas_n(DDR3_1_cas_n),
        .DDR3_1_ck_n(DDR3_1_ck_n),
        .DDR3_1_ck_p(DDR3_1_ck_p),
        .DDR3_1_cke(DDR3_1_cke),
        .DDR3_1_dm(DDR3_1_dm),
        .DDR3_1_dq(DDR3_1_dq),
        .DDR3_1_dqs_n(DDR3_1_dqs_n),
        .DDR3_1_dqs_p(DDR3_1_dqs_p),
        .DDR3_1_odt(DDR3_1_odt),
        .DDR3_1_ras_n(DDR3_1_ras_n),
        .DDR3_1_reset_n(DDR3_1_reset_n),
        .DDR3_1_we_n(DDR3_1_we_n),
        .diff_clock_rtl_0_clk_n(diff_clock_rtl_0_clk_n),
        .diff_clock_rtl_0_clk_p(diff_clock_rtl_0_clk_p),
        .gpio_rtl_0_tri_o(gpio_rtl_0_tri_o),
        .gpio_rtl_1_tri_i(gpio_rtl_1_tri_i),
        .gpio_rtl_2_tri_i(gpio_rtl_2_tri_i),
        .reset_rtl_0(reset_rtl_0),
        .uart_rtl_0_rxd(uart_rtl_0_rxd),
        .uart_rtl_0_txd(uart_rtl_0_txd));
endmodule
