set here [file dirname [file normalize [info script]]]
cd $here
open_project -reset stream_add_project
set_top stream_add
add_files stream_add.cpp
add_files -tb test_stream_add.cpp -cflags "-std=c++14"
open_solution -reset solution1 -flow_target vivado
set_part {xc7z020clg400-1}
create_clock -period 10 -name default
csim_design
csynth_design
cosim_design -rtl verilog
export_design -format ip_catalog -rtl verilog -vendor fastml.org -library tutorial -version 1.0
exit
