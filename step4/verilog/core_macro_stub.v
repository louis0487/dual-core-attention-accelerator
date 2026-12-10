module core (clk, tx_data, tx_req, tx_ack, rx_data, rx_req, rx_ack, mem_in, out, inst, reset);

output [159:0] out;
input  [63:0] mem_in;
input  clk;
input  [20:0] inst; 
input  reset;
input  tx_ack, rx_req;
output tx_req, rx_ack;
input  [23:0] rx_data;
output [23:0] tx_data;

endmodule

