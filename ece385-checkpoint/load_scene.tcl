# xsdb: select the intended board's microblaze target before sourcing.
# program the bitstream and reset the entire design first; do not reset mig
# between the asset download and con. the elf must reserve 0x82000000..0x85ffffff.
if {![info exists scene_file] || ![info exists application_elf]} {
    error "set scene_file and application_elf to absolute paths first"
}
if {![file exists $scene_file] || ![file exists $application_elf]} { error "missing asset or elf" }
set size [file size $scene_file]
if {$size < 16 || $size > 0x04000000} { error "invalid asset size" }
# poll a scratch word outside the asset and application regions until ddr works.
# reserve 0x87fffff0..0x87ffffff in the linker memory map.
set calibrated 0
for {set attempt 0} {$attempt < 100} {incr attempt} {
    if {![catch {
        mwr 0x87fffff0 0x13579bdf
        set value [mrd -value 0x87fffff0]
        # xsct mrd -value reports this target's value in decimal.
        if {[scan [string trim $value] %d number] == 1 && $number == 324508639} { set calibrated 1 }
    }]} {
        if {$calibrated} { break }
    }
    after 100
}
if {!$calibrated} { error "ddr scratch test failed; check mig calibration and address map" }
# after btn0, microblaze can be stalled on its first ddr fetch. that is
# acceptable here; the download below replaces the stale program image.
catch {stop}
dow $application_elf
dow -data $scene_file 0x82000000
set magic [string trim [mrd -value 0x82000000]]
if {[scan $magic %d number] != 1 || $number != 827479123} { error "asset readback failed" }
con
