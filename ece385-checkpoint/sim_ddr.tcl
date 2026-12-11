# locate the generated simulation fixture
set root [file dirname [file normalize [info script]]]
set fixture [file join $root build fixture]

if {![file exists "$fixture/scene_asset.hex"]} {
    error "run python test_scene_asset.py --fixture-only build/fixture first"
}

# create the simulation project
create_project -in_memory -part xc7s50csga324-1
set_property include_dirs [list $root] [get_filesets sources_1]

foreach name {
    rasterizer.sv
    framebuffer.sv
    axi_scene_reader.sv
    scene_stream_renderer.sv
    ddr_gpu_framebuffer.sv
    scanout.sv
    ddr_scene_tb.sv
} {
    add_files [file join $root $name]
}

set_property top ddr_scene_tb [get_filesets sim_1]

# pass fixture paths to the testbench
set sim_options "-testplusarg ASSET=$fixture/scene_asset.hex"
append sim_options " -testplusarg PIXELS=$fixture/pixels.hex"
append sim_options " -testplusarg STATS=$fixture/stats.hex"

set_property -dict [list xsim.simulate.xsim.more_options $sim_options] [get_filesets sim_1]

set_property xsim.simulate.runtime all [get_filesets sim_1]

launch_simulation