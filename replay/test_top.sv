// Simulation only. Gates independently delay offers without retracting a held beat.
module test_top #(parameter W=640,H=480)(
 input clk,aresetn,start,input [31:0] base_addr,
 output idle,done,error,output [31:0] araddr, output arvalid,input arready,
 output [7:0] arlen, output [2:0] arsize, output [1:0] arburst,
 input [63:0] rdata,input rvalid,rlast,input [1:0] rresp,output rready,
 output [7:0] l_data,r_data,output l_valid,r_valid,l_user,r_user,l_last,r_last,
 output l_ready,r_ready,output [7:0] pending_pairs,input gate_l,gate_r,
 output [15:0] m_data,output m_valid,m_user,m_last,input m_ready,
 output fault,output [12:0] debug_cost);
 wire cl,cr;
 assign l_ready=cl && gate_l;
 assign r_ready=cr && gate_r;
 reader #(.W(W),.H(H)) source(.*);
 stereo #(.W(W),.H(H),.LANES(4)) core(
   .l_valid(l_valid && gate_l),.r_valid(r_valid && gate_r),
   .l_ready(cl),.r_ready(cr),.*);
endmodule
