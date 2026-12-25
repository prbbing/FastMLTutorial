set here [file dirname [file normalize [info script]]]
cd $here
set fw $here/generated/firmware
if {![file exists $fw/fastml_dnn.cpp]} {error "Run python prepare.py first"}
# Put C++ string literals in a header, avoiding Tcl -> make -> shell
# escaping of -D macro quotes/backslashes.
set weights_dir [file normalize [file join $fw weights]]
set vector_dir [file normalize [file join $here .. vectors]]
set config_header [file join $here simulation_paths.h]
foreach path [list $fw $weights_dir $vector_dir $config_header] {
    if {[regexp {[[:space:]"\\]} $path]} {
        error "Use a Linux project path without whitespace, quotes or backslashes: $path"
    }
}
set config_file [open $config_header w]
puts $config_file {#pragma once}
puts $config_file [format {#define WEIGHTS_DIR "%s"} $weights_dir]
puts $config_file [format {#define VECTOR_DIR "%s"} $vector_dir]
close $config_file
set flags "-I$fw -include $config_header -std=c++14"
puts "HLS compiler flags: $flags"
open_project -reset dnn_stream_project
set_top dnn_stream
add_files dnn_stream.cpp -cflags $flags
add_files $fw/fastml_dnn.cpp -cflags $flags
add_files -tb test_dnn_stream.cpp -cflags $flags
open_solution -reset solution1 -flow_target vivado
set_part {xc7z020clg400-1}
create_clock -period 10 -name default
csim_design
csynth_design
cosim_design -rtl verilog
export_design -format ip_catalog -rtl verilog -vendor fastml.org -library tutorial -version 1.0
exit
