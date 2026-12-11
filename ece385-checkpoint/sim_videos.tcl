# generate fixtures with python test_video_switch.py --fixture-only build/video_fixture.
set root [file dirname [file normalize [info script]]]
set fixture [file join $root build video_fixture]
if {[llength [get_projects -quiet]]} { error "close the current project before running sim_videos.tcl" }
foreach name {video1.hex video2.hex pixels.hex stats.hex} {
    if {![file isfile [file join $fixture $name]]} {
        error "run python test_video_switch.py --fixture-only build/video_fixture first"
    }
}
create_project video_sim [file join $root build "xsim_videos_[clock microseconds]"] -part xc7s50csga324-1IL
foreach name {rasterizer.sv framebuffer.sv axi_scene_reader.sv scene_stream_renderer.sv ddr_gpu_framebuffer.sv scanout.sv video_selector.sv video_switch_tb.sv scene.svh} {
    add_files -norecurse [file join $root $name]
}
set_property file_type {Verilog Header} [get_files [file join $root scene.svh]]
set_property include_dirs [list $root] [get_filesets sources_1]
set_property include_dirs [list $root] [get_filesets sim_1]
set_property top video_switch_tb [get_filesets sim_1]
set options "-testplusarg \"ASSET=$fixture/video1.hex\" -testplusarg \"ASSET2=$fixture/video2.hex\""
append options " -testplusarg \"PIXELS=$fixture/pixels.hex\" -testplusarg \"STATS=$fixture/stats.hex\""
set_property -dict [list xsim.simulate.xsim.more_options $options] [get_filesets sim_1]
set_property xsim.simulate.runtime all [get_filesets sim_1]
set_property xsim.simulate.log_all_signals false [get_filesets sim_1]
update_compile_order -fileset sim_1
launch_simulation
