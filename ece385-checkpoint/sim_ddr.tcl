# locate the generated simulation fixture
set root [file dirname [file normalize [info script]]]
set fixture [file join $root build fixture]

if {[llength [get_projects -quiet]] != 0} {
    error "open a fresh vivado session or close the current project before sourcing sim_ddr.tcl"
}

# validate the complete fixture before creating any project files.
foreach {name count width} {scene_asset.hex 20000 8 pixels.hex 307200 2 stats.hex 8 8} {
    set path [file join $fixture $name]
    if {![file isfile $path] || ![file readable $path]} {
        error "missing or unreadable fixture: $path; run python test_scene_asset.py --fixture-only build/fixture"
    }
    set handle [open $path r]
    set words [regexp -all -inline {\S+} [read $handle]]
    close $handle
    if {[llength $words] != $count} {
        error "invalid fixture size in $name: expected $count hex words; regenerate build/fixture (not build/scene)"
    }
    foreach word $words {
        if {![regexp "^\[0-9a-fA-F\]{$width}\$" $word]} {
            error "invalid hex word in $name; regenerate the fixture"
        }
    }
    if {$name eq "scene_asset.hex"} {
        scan [lindex $words 0] %x magic
        scan [lindex $words 1] %x frames
        scan [lindex $words 2] %x asset_bytes
        if {$magic != 0x31525453 || $frames != 4 || $asset_bytes < 80 || $asset_bytes > 80000} {
            error "this testbench requires the four-frame simulation fixture, not the full animation asset"
        }
    }
}
unset words

set rtl_sources {
    rasterizer.sv
    framebuffer.sv
    axi_scene_reader.sv
    scene_stream_renderer.sv
    ddr_gpu_framebuffer.sv
    scanout.sv
    ddr_scene_tb.sv
}
foreach name [concat $rtl_sources {scene.svh}] {
    if {![file isfile [file join $root $name]]} {
        error "missing source: $name; keep the complete source directory together"
    }
}

# use a unique disk-backed project; never overwrite an existing project.
set sim_project_dir [file join $root build "xsim_ddr_[clock microseconds]"]
create_project ddr_sim $sim_project_dir -part xc7s50csga324-1IL
set_property include_dirs [list $root] [get_filesets sources_1]
set_property include_dirs [list $root] [get_filesets sim_1]
foreach name $rtl_sources {
    add_files [file join $root $name]
}

set_property top ddr_scene_tb [get_filesets sim_1]

# pass fixture paths to the testbench
set sim_options "-testplusarg \"ASSET=$fixture/scene_asset.hex\""
append sim_options " -testplusarg \"PIXELS=$fixture/pixels.hex\""
append sim_options " -testplusarg \"STATS=$fixture/stats.hex\""

set_property -dict [list xsim.simulate.xsim.more_options $sim_options] [get_filesets sim_1]

set_property xsim.simulate.runtime all [get_filesets sim_1]
set_property xsim.simulate.log_all_signals false [get_filesets sim_1]
update_compile_order -fileset sim_1

puts "simulation project: $sim_project_dir"
launch_simulation
