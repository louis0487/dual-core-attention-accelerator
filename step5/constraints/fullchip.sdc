set clock_cycle 1.0
set io_delay 0.2

set clock_port1 clk0
set clock_port2 clk1

create_clock -name clk0 -period $clock_cycle [get_ports $clock_port1]
create_clock -name clk1 -period $clock_cycle [get_ports $clock_port2]

set_clock_groups -name cdc_core -asynchronous -allow_paths -group [get_clocks clk0] -group [get_clocks clk1]

set_input_delay -clock [get_clocks clk0] -add_delay -max $io_delay [get_ports {mem_in0 inst0 reset0}]
set_output_delay -clock [get_clocks clk0] -add_delay -max $io_delay [get_ports out0]

set_input_delay -clock [get_clocks clk1] -add_delay -max $io_delay [get_ports {mem_in1 inst1 reset1}]
set_output_delay -clock [get_clocks clk1] -add_delay -max $io_delay [get_ports out1]

set_false_path -from [get_ports reset0]
set_false_path -from [get_ports reset1]

set_max_delay 2.0 -from [get_cells core_instance0] -to [get_cells core_instance1]
set_max_delay 2.0 -from [get_cells core_instance1] -to [get_cells core_instance0]
