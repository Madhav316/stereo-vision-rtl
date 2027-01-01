module tb;
 localparam W=32,H=8,N=W*H;
 reg clk=0,aresetn=0,wr=0,m_ready=0,inject=0;
 reg [3:0] addr=0;
 reg [31:0] wdata=0;
 wire [31:0] csr,base_addr,araddr;
 wire idle,done,error,fault,start,arvalid,rready;
 wire [7:0] l_data,r_data;
 wire l_valid,r_valid,l_user,r_user,l_last,r_last,l_ready,r_ready;
 wire m_user,m_last,m_valid;
 wire [15:0] m_data;
 wire [12:0] debug_cost;
 reg [63:0] rdata;
 reg rvalid=0,rlast=0;
 wire arready=1;
 wire [7:0] arlen,pending_pairs;
 wire [2:0] arsize;
 wire [1:0] arburst,rresp;
 assign rresp=0;
 frame_control #(.W(W),.H(H)) ctl(.m_last(m_last^inject),.*);
 reader #(.W(W),.H(H)) src(.*);
 stereo #(.W(W),.H(H)) dut(.*);
 always #5 clk=~clk;
 initial #500000 $fatal(1,"timeout");
 integer sent,seen,starts,shift,cycle,b,k,x,y;
 reg [15:0] expected;
 always @(posedge clk) begin
   if(!aresetn) begin sent=0; seen=0; starts=0; cycle=0; end
   else begin
     cycle=cycle+1;
     if(start) begin starts=starts+1; sent=0; seen=0; end
     if(arvalid && arready && araddr!==base_addr+2*sent) $fatal(1,"address");
     if(rvalid && rready) sent=sent+4;
     if(m_valid && m_ready) begin
       x=seen%W; y=seen/W;
       expected=(x>=17 && x<W-2 && y>=2 && y<H-2) ? 256+shift : 255;
       if(m_data!==expected || m_user!==(seen==0) || m_last!==(x==W-1) || seen>=N)
         $fatal(1,"pixel %d",seen);
       seen=seen+1;
     end
   end
 end
 // Modulo-256 ramp, unique zero-cost match for the selected shift.
 always @(negedge clk) begin
   rvalid=aresetn && rready && cycle%5!=0;
   rlast=(sent%64==60);
   for(k=0;k<4;k=k+1) begin
     rdata[16*k+:8]=sent+k;
     rdata[16*k+8+:8]=sent+k+shift;
   end
 end
 task write_reg(input [3:0] offset,input [31:0] value);
 begin
   addr=offset; wdata=value; wr=1;
   @(negedge clk); wr=0;
 end endtask
 task check_reg(input [3:0] offset,input [31:0] value);
 begin
   addr=offset; #1;
   if(csr!==value) $fatal(1,"offset %d expected %h actual %h",offset,value,csr);
 end endtask
 task restart;
 begin
   aresetn=0; m_ready=0; inject=0;
   repeat(2) @(negedge clk);
   aresetn=1; check_reg(8,0); check_reg(12,0);
 end endtask
 task frame(input integer d,input integer corrupt);
 begin
   shift=d;
   write_reg(0,4096+1024*d); write_reg(4,1);
   check_reg(8,1); check_reg(12,0);
   while(seen<N-1) begin
     m_ready=(cycle%7!=0); @(negedge clk);
   end
   m_ready=0;
   while(!m_valid) @(negedge clk);
   if(!idle) $fatal(1,"reader should be idle");
   check_reg(8,17); check_reg(12,N-1);
   b=starts;
   write_reg(0,8192); write_reg(4,1);
   repeat(8) @(negedge clk);
   check_reg(0,4096+1024*d); check_reg(8,25); check_reg(12,N-1);
   if(starts!=b || !m_valid) $fatal(1,"busy launch or lost final beat");
   inject=corrupt; m_ready=1; @(negedge clk); inject=0;
   check_reg(8,corrupt?28:26); check_reg(12,N);
   if(seen!=N || sent!=N) $fatal(1,"count");
 end endtask
 initial begin
   shift=0; restart();
   write_reg(0,1); write_reg(4,1); @(negedge clk);
   check_reg(8,4); write_reg(4,1); check_reg(8,12);
   restart(); write_reg(0,4096); write_reg(4,1);
   while(!m_valid) @(negedge clk);
   restart(); frame(3,0); frame(0,0); frame(7,1);
   restart(); frame(15,0);
   $display("PASS 1024 pixel retirements, stalled final beat, busy rejection, fault priority and coordinated restart");
   $finish;
 end
endmodule
