// One descriptor at a time. 128-byte aligned base, W*H divisible by 64.
// AXI4 read subset, 64-bit little-endian, fixed ID, 16-beat INCR bursts.
module reader #(parameter integer W=640, H=480)(
 input wire clk, aresetn,
 input wire start, input wire [31:0] base_addr,
 output wire idle, output reg done, error,
 output reg [31:0] araddr, output reg arvalid, input wire arready,
 output wire [7:0] arlen, output wire [2:0] arsize, output wire [1:0] arburst,
 input wire [63:0] rdata, input wire rvalid, rlast,
 input wire [1:0] rresp, output wire rready,
 output wire [7:0] l_data, r_data, output wire l_valid,r_valid,
 output wire l_user,r_user,l_last,r_last, input wire l_ready,r_ready,
 output wire [7:0] pending_pairs
);
 localparam integer FRAME_BYTES=2*W*H;
 localparam integer BURSTS=FRAME_BYTES/128;
 reg running, outstanding;
 reg [$clog2(BURSTS+1)-1:0] remaining;
 reg [3:0] beat;
 reg [63:0] fifo[0:31];
 reg [4:0] rd,wr;
 reg [5:0] count;
 reg [1:0] slot;
 reg [$clog2(W)-1:0] x;
 reg [$clog2(H)-1:0] y;
 reg left_sent,right_sent;
 wire [15:0] pair_word=fifo[rd][slot*16+:16];
 assign idle=aresetn && !running && !error;
 assign arlen=15;
 assign arsize=3;
 assign arburst=1;
 assign rready=outstanding && aresetn;
 wire receive=rvalid && rready;
 wire good=(rresp==0) && (rlast==(beat==15));
 wire push=receive && good && !error;
 assign l_data=pair_word[7:0];
 assign r_data=pair_word[15:8];
 assign l_user=(x==0 && y==0);
 assign r_user=l_user;
 assign l_last=(x==W-1);
 assign r_last=l_last;
 assign l_valid=aresetn && count!=0 && !left_sent;
 assign r_valid=aresetn && count!=0 && !right_sent;
 wire take_l=l_ready && l_valid;
 wire take_r=r_ready && r_valid;
 wire advance=(left_sent || take_l) && (right_sent || take_r);
 wire pop=advance && slot==3;
 assign pending_pairs={count,2'b00}-{6'd0,slot};
 always @(posedge clk) begin
   if(!aresetn) begin
     running<=0; error<=0; done<=0; arvalid<=0; outstanding<=0;
     rd<=0; wr<=0; count<=0; slot<=0; x<=0; y<=0;
     left_sent<=0; right_sent<=0;
   end else begin
     done<=0;
     if(start && idle) begin
       if(base_addr[6:0]!=0 || base_addr>32'hffffffff-(FRAME_BYTES-1))
         error<=1;
       else begin
         running<=1;
         araddr<=base_addr;
         remaining<=BURSTS;
       end
     end
     // Reserve all sixteen FIFO words before presenting the address.
     if(running && !error && !arvalid && !outstanding && remaining!=0 && count<=16)
       arvalid<=1;
     if(arvalid && arready) begin
       arvalid<=0;
       outstanding<=1;
       beat<=0;
       araddr<=araddr+128;
       remaining<=remaining-1'b1;
     end
     if(receive) begin
       if(!good) error<=1;
       if(rlast) outstanding<=0;
       beat<=beat+1'b1;
     end
     if(push) begin fifo[wr]<=rdata; wr<=wr+1'b1; end
     if(pop) rd<=rd+1'b1;
     case({push,pop})
       2'b10: count<=count+1'b1;
       2'b01: count<=count-1'b1;
       default: count<=count;
     endcase
     if(take_l) left_sent<=1;
     if(take_r) right_sent<=1;
     if(advance) begin
       left_sent<=0; right_sent<=0; slot<=slot+1'b1;
       if(l_last) begin
         x<=0;
         if(y==H-1) begin y<=0; running<=0; done<=1; end
         else y<=y+1'b1;
       end else x<=x+1'b1;
     end
   end
 end
endmodule
