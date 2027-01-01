// Single-clock 32-bit register port. Snoop the stereo sink handshake.
module frame_control #(parameter integer W=640,H=480)(
 input wire clk,aresetn,wr,
 input wire [3:0] addr, input wire [31:0] wdata,
 output reg [31:0] csr,
 input wire idle,done,error,fault,
 output wire start, output reg [31:0] base_addr,
 input wire m_valid,m_ready,m_user,m_last
);
 reg busy,complete,failed,rejected,input_done;
 reg [31:0] retired;
 reg [$clog2(W)-1:0] col;
 wire request=wr && addr==4 && wdata[0];
 wire allowed=!busy && !failed && idle && !error && !fault;
 assign start=aresetn && request && allowed;
 wire fire=m_valid && m_ready;
 wire last_pixel=(retired==W*H-1);
 wire bad_marker=(m_user!=(retired==0)) || (m_last!=(col==W-1));
 always @* begin
   case(addr)
     0: csr=base_addr;
     8: csr={27'b0,input_done,rejected,failed,complete,busy};
     12: csr=retired;
     default: csr=0;
   endcase
 end
 always @(posedge clk) begin
   if(!aresetn) begin
     base_addr<=0; retired<=0; col<=0;
     busy<=0; complete<=0; failed<=0; rejected<=0; input_done<=0;
   end else begin
     if(wr && addr==0 && allowed) base_addr<=wdata;
     if(request && !allowed) rejected<=1;
     if(start) begin
       busy<=1; complete<=0; rejected<=0; input_done<=0;
       retired<=0; col<=0;
     end
     if(busy && done) input_done<=1;
     if(busy && fire) begin
       retired<=retired+1'b1;
       col<=col==W-1 ? 0 : col+1'b1;
       if(last_pixel) begin busy<=0; complete<=1; end
     end
     // Fault dominates completion, even on the last transfer.
     if(error || fault || (busy && fire &&
        (bad_marker || (last_pixel && !(input_done || done))))) begin
       busy<=0; failed<=1; complete<=0;
     end
   end
 end
endmodule
