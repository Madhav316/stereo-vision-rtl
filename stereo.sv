module abs8(input [7:0] a,b, output [7:0] d);
 assign d=a>=b?a-b:b-a;
endmodule

// Compare packed unsigned (cost,disparity) keys, lower wins.
module choose(input [16:0] a,b,output [16:0] z);
 assign z=a<b?a:b;
endmodule

module lane(input clk, en,input [199:0] a,b,output [12:0] cost);
 wire [199:0] delta;
 reg [199:0] q;
 wire [10:0] row[0:4];
 genvar i;
 generate for(i=0;i<25;i=i+1) begin:pix
   abs8 sub(a[8*i+:8],b[8*i+:8],delta[8*i+:8]);
 end
 for(i=0;i<5;i=i+1) begin:rows
   assign row[i]={3'b0,q[i*40+:8]}+q[i*40+8+:8]+q[i*40+16+:8]+q[i*40+24+:8]+q[i*40+32+:8];
 end endgenerate
 always @(posedge clk) if(en) q<=delta;
 assign cost={2'b0,row[0]}+row[1]+row[2]+row[3]+row[4];
endmodule

// AXI4-Stream Video subset. Shared clock, reset both replay sources together.
// Fault halts new work until synchronous reset. Pending output still obeys ready.
module stereo #(parameter W=640,H=480,LANES=4)(
 input clk,aresetn,
 input [7:0] l_data,r_data,input l_valid,r_valid,l_user,r_user,l_last,r_last,
 output l_ready,r_ready,
 output reg [15:0] m_data, output reg m_valid,m_user,m_last,input m_ready,
 output reg fault,output reg [12:0] debug_cost);
 localparam X=$clog2(W),Y=$clog2(H),D=2*W+2;
 localparam WAIT_PAIR=0,LOAD=1,ISSUE=2,FINAL=3,DRAIN=4;
 reg [2:0] state;
 reg lf,rf;
 reg [9:0] l,r;
 reg [X-1:0] x,yout_x;
 reg [Y-1:0] y,yout;
 reg [$clog2(D+1)-1:0] warm;
 reg [15:0] pair_q;
 reg [3:0] base,prev;
 reg [16:0] best;
 wire move=!m_valid||m_ready;
 wire take=state==WAIT_PAIR && move && lf && rf && !fault && aresetn;
 assign l_ready=aresetn && !fault && !lf;
 assign r_ready=aresetn && !fault && !rf;
 wire sof=x==0 && y==0;
 wire eol=x==W-1;
 wire malformed=(l[9]!=sof)||(r[9]!=sof)||(l[8]!=eol)||(r[8]!=eol);
 wire support=x>=19 && y>=4;
 (* ram_style="block" *) reg [63:0] mem [0:W-1];
 reg [63:0] old;
 wire [79:0] col={old,pair_q};
 reg [39:0] left[0:4];
 reg [159:0] right[0:4],work[0:4];
 wire [199:0] patch_l;
 wire [16:0] mins[0:LANES];
 assign mins[0]=prev==0?17'h1ffff:best;
 genvar j,h;
 generate
 for(h=0;h<5;h=h+1) begin:pack
   assign patch_l[h*40+:40]=left[h];
 end
 for(j=0;j<LANES;j=j+1) begin:bank
   wire [199:0] patch_r;
   wire [12:0] sad;
   wire [3:0] disp=prev+j;
   for(h=0;h<5;h=h+1) begin:taps
     assign patch_r[h*40+:40]=work[h][8*j+:40];
   end
   lane u(clk,state==ISSUE,patch_l,patch_r,sad);
   choose cmp(mins[j],{sad,disp},mins[j+1]);
 end endgenerate
 integer k;
 always @(posedge clk) begin
   if(take) old<=mem[x];
   if(state==LOAD && aresetn) begin
     mem[x]<=col[63:0];
     for(k=0;k<5;k=k+1) begin
       left[k]<={left[k][31:0],col[k*16+8+:8]};
       right[k]<={right[k][151:0],col[k*16+:8]};
       work[k]<={right[k][151:0],col[k*16+:8]};
     end
   end else if(state==ISSUE)
     for(k=0;k<5;k=k+1) work[k]<=work[k]>>(LANES*8);
 end
 wire emit=(state==LOAD && !support && warm==0)||state==FINAL||(state==DRAIN && move);
 always @(posedge clk) begin
   if(!aresetn) begin
     lf<=0; rf<=0; x<=0; y<=0; yout_x<=0; yout<=0;
     state<=WAIT_PAIR; fault<=0; warm<=D; m_valid<=0;
   end else begin
     if(l_ready && l_valid) begin lf<=1; l<={l_user,l_last,l_data}; end
     if(r_ready && r_valid) begin rf<=1; r<={r_user,r_last,r_data}; end
     if(move) m_valid<=0;
     if(take) begin
       lf<=0; rf<=0;
       if(malformed) fault<=1;
       else begin state<=LOAD; pair_q<={l[7:0],r[7:0]}; end
     end
     if(state==LOAD) begin
       if(warm!=0) warm<=warm-1'b1;
       base<=0;
       state<=support?ISSUE:WAIT_PAIR;
     end
     if(state==ISSUE) begin
       if(base!=0) best<=mins[LANES];
       prev<=base;
       base<=base+LANES;
       if(base==16-LANES) state<=FINAL;
     end
     if(state==FINAL || (state==LOAD && !support)) begin
       if(eol) begin
         x<=0;
         if(y==H-1) begin y<=0; state<=DRAIN; end
         else y<=y+1'b1;
       end else x<=x+1'b1;
       if(state==FINAL && !(eol && y==H-1)) state<=WAIT_PAIR;
     end
     if(emit) begin
       m_valid<=1; m_user<=yout_x==0 && yout==0; m_last<=yout_x==W-1;
       m_data<=state==FINAL?{8'h01,4'b0,mins[LANES][3:0]}:16'h00ff;
       debug_cost<=state==FINAL?mins[LANES][16:4]:13'h1fff;
       if(yout_x==W-1) begin
         yout_x<=0;
         if(yout==H-1) begin yout<=0; warm<=D; state<=WAIT_PAIR; end
         else yout<=yout+1'b1;
       end else yout_x<=yout_x+1'b1;
     end
   end
 end
endmodule
