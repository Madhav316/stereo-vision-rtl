# Run from project directory, no board or PS constraints required for OOC test.
set n [lindex $argv 0]
if {$n ni {2 4}} {error "choose 2 or 4 lanes"}
set out [file normalize "ooc$n"]
file mkdir $out
read_verilog -sv stereo.sv
synth_design -mode out_of_context -top stereo -part xc7z007sclg400-1 -generic LANES=$n
create_clock -period 10.000 -name stream [get_ports clk]
set_input_delay 1.5 -clock stream [get_ports -filter {DIRECTION == IN && NAME != clk}]
set_output_delay 1.5 -clock stream [all_outputs]
opt_design
place_design
phys_opt_design
route_design
report_utilization -file $out/util.rpt
report_route_status -file $out/route.rpt
report_timing_summary -report_unconstrained -delay_type min_max -file $out/timing.rpt
write_checkpoint -force $out/stereo.dcp
