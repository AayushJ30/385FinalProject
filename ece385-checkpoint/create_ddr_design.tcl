# usage: create a fresh xc7s50csga324-1IL project, import hdmi_tx_0.xci,
# set renderer_kind cpu or hardware, then source this script.
set root [file dirname [file normalize [info script]]]
if {![info exists renderer_kind] || $renderer_kind ni {cpu hardware}} {
    error "set renderer_kind to cpu or hardware before sourcing"
}
if {[get_projects -quiet] eq "" || ![string equal -nocase [get_property PART [current_project]] "xc7s50csga324-1IL"]} {
    error "create a fresh xc7s50csga324-1IL project first"
}
if {[llength [get_ips -quiet hdmi_tx_0]] != 1} {
    error "import the working hdmi_tx_0.xci and its ip repository first"
}
set vendor [file join $root build vendor UrbanaDDRtest.tcl]
if {![file exists $vendor]} { error "run python prepare_urbana_ddr.py first" }
set handle [open $vendor r]
set source_text [read $handle]
close $handle
# adapt the tool version, ip versions and fpga target. mig memory timings,
# voltage and pins stay exactly as supplied by the board manufacturer.
set replacements [list {set scripts_vivado_version 2022.1} {set scripts_vivado_version [version -short]} \
    {set script_folder [_tcl::get_script_folder]} "set script_folder [list [file dirname $vendor]]" \
    {xc7s50csga324-1} {xc7s50csga324-1IL} \
    {<TargetFPGA>xc7s50-csga324/-1</TargetFPGA>} {<TargetFPGA>xc7s50-csga324/-1IL</TargetFPGA>} \
    {<selected>7s/xc7s25-csga324</selected>} {<selected>7s/xc7s50-csga324</selected>}]
foreach old [lsort -unique [regexp -all -inline {xilinx\.com:ip:[a-zA-Z0-9_]+:[0-9.]+} $source_text]] {
    set prefix [join [lrange [split $old :] 0 2] :]
    set available [lsort -dictionary [get_ipdefs -all -quiet ${prefix}:*]]
    if {[llength $available] == 0} { error "missing ip $prefix" }
    lappend replacements $old [lindex $available end]
}
set previous_directory [pwd]
try {
    eval [string map $replacements $source_text]
} finally {
    cd $previous_directory
}
if {[get_bd_cells -quiet mig_7series_0] eq ""} { error "vendor ddr import failed" }
foreach name {rasterizer.sv framebuffer.sv urbana.sv scanout.sv axi_scene_reader.sv scene_stream_renderer.sv ddr_gpu_framebuffer.sv scanout_status.sv bd_wrappers.v hw_stats_mux.v video_selector.v} {
    add_files -norecurse [file join $root $name]
}
# module references require included headers to be registered project sources.
add_files -norecurse [file join $root scene.svh]
set_property file_type {Verilog Header} [get_files [file join $root scene.svh]]
set_property include_dirs [list $root] [get_filesets sources_1]
if {[get_ips -quiet clk_wiz_0] eq ""} {
    create_ip -name clk_wiz -vendor xilinx.com -library ip -module_name clk_wiz_0
    set_property -dict [list CONFIG.PRIM_IN_FREQ {100.000} CONFIG.PRIM_SOURCE {No_buffer} \
        CONFIG.CLKOUT1_REQUESTED_OUT_FREQ {25.200} CONFIG.CLKOUT2_USED {true} \
        CONFIG.CLKOUT2_REQUESTED_OUT_FREQ {126.000} CONFIG.NUM_OUT_CLKS {2} \
        CONFIG.RESET_TYPE {ACTIVE_HIGH}] [get_ips clk_wiz_0]
}
generate_target all [get_ips {clk_wiz_0 hdmi_tx_0}]
update_compile_order -fileset sources_1
create_bd_cell -type module -reference urbana_video_bd video
connect_bd_net [get_bd_pins clk_wiz_1/clk_out1] [get_bd_pins video/Clk]
connect_bd_net [get_bd_ports sys_rst] [get_bd_pins video/reset_rtl_0]
foreach port {hdmi_tmds_clk_p hdmi_tmds_clk_n hdmi_tmds_data_p hdmi_tmds_data_n} {
    set pin [get_bd_pins video/$port]
    make_bd_pins_external $pin
    set_property name $port [get_bd_ports ${port}_0]
}
set num_mi [expr {$renderer_kind eq "cpu" ? 7 : 5}]
set num_si [expr {$renderer_kind eq "cpu" ? 3 : 4}]
set_property -dict [list CONFIG.NUM_MI $num_mi CONFIG.NUM_SI $num_si] [get_bd_cells axi_smc]
create_bd_cell -type ip -vlnv xilinx.com:ip:axi_gpio:2.0 axi_gpio_0
set_property -dict [list CONFIG.C_GPIO_WIDTH [expr {$renderer_kind eq "cpu" ? 2 : 4}] \
    CONFIG.C_ALL_OUTPUTS {1}] [get_bd_cells axi_gpio_0]
connect_bd_intf_net [get_bd_intf_pins axi_smc/M02_AXI] [get_bd_intf_pins axi_gpio_0/S_AXI]
# all new peripherals and renderer logic run at the same 100 mhz clock.
connect_bd_net [get_bd_pins clk_wiz_1/clk_out1] [get_bd_pins axi_gpio_0/s_axi_aclk]
connect_bd_net [get_bd_pins rst_clk_wiz_1_100M/peripheral_aresetn] [get_bd_pins axi_gpio_0/s_axi_aresetn]
assign_bd_address -offset 0x40000000 -range 64K [get_bd_addr_segs axi_gpio_0/S_AXI/Reg]
# both boards latch synchronized button requests independently of uart polling.
create_bd_cell -type module -reference video_selector video_select
connect_bd_net [get_bd_pins clk_wiz_1/clk_out1] [get_bd_pins video_select/clk]
connect_bd_net [get_bd_pins rst_clk_wiz_1_100M/peripheral_reset] [get_bd_pins video_select/reset]
foreach button {btn1 btn2} {
    create_bd_port -dir I $button
    connect_bd_net [get_bd_ports $button] [get_bd_pins video_select/$button]
}
create_bd_cell -type ip -vlnv xilinx.com:ip:axi_gpio:2.0 axi_gpio_2
set_property -dict [list CONFIG.C_GPIO_WIDTH [expr {$renderer_kind eq "cpu" ? 1 : 2}] CONFIG.C_ALL_INPUTS {1}] [get_bd_cells axi_gpio_2]
set video_gpio_port [expr {$renderer_kind eq "cpu" ? "M06_AXI" : "M03_AXI"}]
connect_bd_intf_net [get_bd_intf_pins axi_smc/$video_gpio_port] [get_bd_intf_pins axi_gpio_2/S_AXI]
connect_bd_net [get_bd_pins clk_wiz_1/clk_out1] [get_bd_pins axi_gpio_2/s_axi_aclk]
connect_bd_net [get_bd_pins rst_clk_wiz_1_100M/peripheral_aresetn] [get_bd_pins axi_gpio_2/s_axi_aresetn]
assign_bd_address -offset 0x40020000 -range 64K [get_bd_addr_segs axi_gpio_2/S_AXI/Reg]
if {$renderer_kind eq "hardware"} {
    create_bd_cell -type ip -vlnv xilinx.com:ip:axi_gpio:2.0 axi_gpio_1
    set_property -dict [list CONFIG.C_GPIO_WIDTH {32} CONFIG.C_ALL_INPUTS {1} CONFIG.C_ALL_OUTPUTS {0}] [get_bd_cells axi_gpio_1]
    connect_bd_intf_net [get_bd_intf_pins axi_smc/M04_AXI] [get_bd_intf_pins axi_gpio_1/S_AXI]
    connect_bd_net [get_bd_pins clk_wiz_1/clk_out1] [get_bd_pins axi_gpio_1/s_axi_aclk]
    connect_bd_net [get_bd_pins rst_clk_wiz_1_100M/peripheral_aresetn] [get_bd_pins axi_gpio_1/s_axi_aresetn]
    assign_bd_address -offset 0x40010000 -range 64K [get_bd_addr_segs axi_gpio_1/S_AXI/Reg]
    create_bd_cell -type module -reference ddr_gpu_framebuffer_bd fb
    create_bd_cell -type module -reference hw_stats_mux stats_mux
    connect_bd_net [get_bd_pins clk_wiz_1/clk_out1] [get_bd_pins fb/clk]
    connect_bd_net [get_bd_pins rst_clk_wiz_1_100M/peripheral_reset] [get_bd_pins fb/reset]
    create_bd_cell -type ip -vlnv xilinx.com:ip:xlslice:1.0 render_enable
    set_property -dict [list CONFIG.DIN_WIDTH {4} CONFIG.DIN_FROM {0} CONFIG.DIN_TO {0} CONFIG.DOUT_WIDTH {1}] [get_bd_cells render_enable]
    connect_bd_net [get_bd_pins axi_gpio_0/gpio_io_o] [get_bd_pins render_enable/Din]
    connect_bd_net [get_bd_pins render_enable/Dout] [get_bd_pins fb/enable]
    create_bd_cell -type ip -vlnv xilinx.com:ip:xlconcat:2.1 video_status
    set_property CONFIG.NUM_PORTS 2 [get_bd_cells video_status]
    connect_bd_net [get_bd_pins video_select/requested_video] [get_bd_pins fb/requested_video] [get_bd_pins video_status/In0]
    connect_bd_net [get_bd_pins fb/active_video] [get_bd_pins video_status/In1]
    connect_bd_net [get_bd_pins video_status/dout] [get_bd_pins axi_gpio_2/gpio_io_i]
    connect_bd_net [get_bd_pins mig_7series_0/init_calib_complete] [get_bd_pins fb/init_calib_complete]
    connect_bd_intf_net [get_bd_intf_pins fb/M_AXI] [get_bd_intf_pins axi_smc/S03_AXI]
    assign_bd_address -target_address_space [get_bd_addr_spaces fb/M_AXI] \
        -offset 0x80000000 -range 128M [get_bd_addr_segs mig_7series_0/memmap/memaddr]
    foreach signal {ready frame_done_toggle swap_ack_toggle} {
        connect_bd_net [get_bd_pins fb/$signal] [get_bd_pins video/$signal]
    }
    create_bd_cell -type ip -vlnv xilinx.com:ip:xlslice:1.0 stats_select
    set_property -dict [list CONFIG.DIN_WIDTH {4} CONFIG.DIN_FROM {3} CONFIG.DIN_TO {1} CONFIG.DOUT_WIDTH {3}] [get_bd_cells stats_select]
    connect_bd_net [get_bd_pins axi_gpio_0/gpio_io_o] [get_bd_pins stats_select/Din]
    connect_bd_net [get_bd_pins stats_select/Dout] [get_bd_pins stats_mux/select]
    foreach signal {frame_done_toggle frame_index tested_pixels covered_pixels render_cycles display_wait_cycles expected_checksum} {
        connect_bd_net [get_bd_pins fb/$signal] [get_bd_pins stats_mux/$signal]
    }
    connect_bd_net [get_bd_pins stats_mux/status] [get_bd_pins axi_gpio_1/gpio_io_i]
} else {
    connect_bd_net [get_bd_pins video_select/requested_video] [get_bd_pins axi_gpio_2/gpio_io_i]
    create_bd_cell -type module -reference cpu_framebuffer_bd fb
    create_bd_cell -type module -reference scanout_status_bd status_sync
    create_bd_cell -type ip -vlnv xilinx.com:ip:axi_gpio:2.0 axi_gpio_1
    set_property -dict [list CONFIG.C_GPIO_WIDTH {1} CONFIG.C_ALL_INPUTS {1}] [get_bd_cells axi_gpio_1]
    create_bd_cell -type ip -vlnv xilinx.com:ip:axi_timer:2.0 axi_timer_0
    create_bd_cell -type ip -vlnv xilinx.com:ip:axi_bram_ctrl:4.1 axi_bram_ctrl_0
    set_property -dict [list CONFIG.DATA_WIDTH {32} CONFIG.SINGLE_PORT_BRAM {1} CONFIG.USE_ECC {0} CONFIG.READ_LATENCY {1}] [get_bd_cells axi_bram_ctrl_0]
    foreach cell {axi_gpio_1 axi_timer_0 axi_bram_ctrl_0} port {M03_AXI M04_AXI M05_AXI} {
        connect_bd_intf_net [get_bd_intf_pins axi_smc/$port] [get_bd_intf_pins $cell/S_AXI]
        connect_bd_net [get_bd_pins clk_wiz_1/clk_out1] [get_bd_pins $cell/s_axi_aclk]
        connect_bd_net [get_bd_pins rst_clk_wiz_1_100M/peripheral_aresetn] [get_bd_pins $cell/s_axi_aresetn]
    }
    assign_bd_address -offset 0x40010000 -range 64K [get_bd_addr_segs axi_gpio_1/S_AXI/Reg]
    assign_bd_address -offset 0x41C00000 -range 64K [get_bd_addr_segs axi_timer_0/S_AXI/Reg]
    assign_bd_address -offset 0xC0000000 -range 256K [get_bd_addr_segs axi_bram_ctrl_0/S_AXI/Mem0]
    # the annotated native interface propagates the framebuffer's 18-bit byte
    # address width and one-cycle read latency to the controller.
    connect_bd_intf_net [get_bd_intf_pins axi_bram_ctrl_0/BRAM_PORTA] [get_bd_intf_pins fb/BRAM_PORTA]
    foreach signal {ready frame_done_toggle} bit {0 1} {
        create_bd_cell -type ip -vlnv xilinx.com:ip:xlslice:1.0 slice_$signal
        set_property -dict [list CONFIG.DIN_WIDTH {2} CONFIG.DIN_FROM $bit CONFIG.DIN_TO $bit CONFIG.DOUT_WIDTH {1}] [get_bd_cells slice_$signal]
        connect_bd_net [get_bd_pins axi_gpio_0/gpio_io_o] [get_bd_pins slice_$signal/Din]
        connect_bd_net [get_bd_pins slice_$signal/Dout] [get_bd_pins video/$signal]
    }
    connect_bd_net [get_bd_pins clk_wiz_1/clk_out1] [get_bd_pins status_sync/clk]
    connect_bd_net [get_bd_pins rst_clk_wiz_1_100M/peripheral_reset] [get_bd_pins status_sync/reset]
    connect_bd_net [get_bd_pins video/swap_ack_toggle] [get_bd_pins status_sync/swap_ack_toggle]
    connect_bd_net [get_bd_pins status_sync/swap_ack_sync] [get_bd_pins axi_gpio_1/gpio_io_i]
}
foreach signal {pixel_clk scan_addr scan_pixel scan_buffer_select} {
    connect_bd_net [get_bd_pins fb/$signal] [get_bd_pins video/$signal]
}
add_files -fileset constrs_1 -norecurse [file join $root ddr_video.xdc]
regenerate_bd_layout
validate_bd_design
save_bd_design
set bd_file [get_property FILE_NAME [current_bd_design]]
set wrapper [make_wrapper -files [get_files $bd_file] -top]
add_files -norecurse $wrapper
set_property top bd_wrapper [get_filesets sources_1]
update_compile_order -fileset sources_1
puts "created $renderer_kind ddr renderer; run synthesis, implementation and timing checks"
