# xsct: program/reset the whole design and select its microblaze target first.
# reserve application memory to 0x80000000..0x81ffffff in the linker script.
proc video_u32 {bytes offset} {
    binary scan [string range $bytes $offset [expr {$offset + 3}]] cu* octets
    if {[llength $octets] != 4} { error "truncated video metadata" }
    lassign $octets a b c d
    return [expr {$a | ($b << 8) | ($c << 16) | ($d << 24)}]
}

proc validate_video_file {path capacity} {
    if {![file isfile $path] || ![file readable $path]} { error "missing video: $path" }
    set size [file size $path]
    if {$size < 16 || $size > $capacity} { error "video exceeds its ddr slot or is truncated: $path" }
    set handle [open $path rb]
    set status [catch {
        set header [read $handle 16]
        set frames [video_u32 $header 4]
        if {[video_u32 $header 0] != 0x31525453 || $frames < 1 || $frames > 65536 ||
            [video_u32 $header 8] != $size || [video_u32 $header 12] != 16 ||
            16 + 16*$frames > $size} { error "invalid video header: $path" }
        set directory [read $handle [expr {16*$frames}]]
        for {set i 0} {$i < $frames} {incr i} {
            set entry [expr {16*$i}]
            set offset [video_u32 $directory $entry]
            set count [video_u32 $directory [expr {$entry+4}]]
            set nonzero [video_u32 $directory [expr {$entry+12}]]
            if {($offset & 15) || $offset < 16+16*$frames || $offset > $size ||
                $count > 1000 || $count > ($size-$offset)/16 || $nonzero > 76800} {
                error "invalid directory or more than 1000 triangles at frame $i: $path"
            }
        }
    } message options]
    close $handle
    if {$status} { return -options $options $message }
    return $header
}

proc video_read_word {address} {
    set value [string trim [mrd -value $address]]
    if {![string is wideinteger -strict $value]} { error "unexpected mrd value: $value" }
    return [expr {$value & 0xffffffff}]
}

foreach variable {video1_file video2_file application_elf} {
    if {![info exists $variable]} { error "set $variable to an absolute path first" }
}
if {![file isfile $application_elf]} { error "missing application elf" }
# validate both inputs before touching the board or downloading anything.
set header1 [validate_video_file $video1_file 0x02000000]
set header2 [validate_video_file $video2_file 0x03fffff0]
set calibrated 0
for {set attempt 0} {$attempt < 100} {incr attempt} {
    if {![catch {
        mwr 0x87fffff0 0x13579bdf
        if {[video_read_word 0x87fffff0] == 0x13579bdf} { set calibrated 1 }
    }]} {
        if {$calibrated} { break }
    }
    after 100
}
if {!$calibrated} { error "ddr scratch test failed; check calibration and selected target" }
# a reset-stalled processor may reject stop; dow must still succeed before con.
catch {stop}
dow $application_elf
dow -data $video1_file 0x82000000
dow -data $video2_file 0x84000000
foreach base {0x82000000 0x84000000} header [list $header1 $header2] {
    for {set offset 0} {$offset < 16} {incr offset 4} {
        if {[video_read_word [expr {$base+$offset}]] != [video_u32 $header $offset]} {
            error "video header readback failed at [format 0x%08x $base]"
        }
    }
}
puts "both videos loaded and headers verified; starting video 1"
con
