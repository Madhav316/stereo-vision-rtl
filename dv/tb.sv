module tb #(parameter N=4);
localparam W=37,H=8,F=W*H,T=20*F;
reg [47:0] v[0:T-1];
integer i=0,j=0,o=0,t=0;
reg clk=0,aresetn=0,l_valid=0,r_valid=0,m_ready=0;
wire [7:0] l_data=v[i%T][47:40],r_data=v[j%T][39:32];
wire l_user=i%F==0,r_user=j%F==0,l_last=i%W==W-1,r_last=j%W==W-1;
wire l_ready,r_ready,m_valid,m_last,m_user,fault;
wire [15:0] m_data;
wire [12:0] debug_cost;
stereo #(W,H,N) u(.*);
reg blocked=0;
reg [30:0] saved;
reg al,ar,am;
initial begin
 $readmemh("vectors",v);
 #1 clk=1; #1 clk=0; aresetn=1;
 $display("cycle,index,expected,actual,accepted");
 repeat(100000) begin
   if(!l_valid) l_valid=i<T && t%5!=0;
   if(!r_valid) r_valid=j<T && t%7>1;
   m_ready=t%11>=4;
   #1;
   assert(fault===0) else $fatal;
   if(blocked) assert(m_valid===1 && saved==={m_data,debug_cost,m_user,m_last}) else $fatal;
   blocked=m_valid&&!m_ready;
   saved={m_data,debug_cost,m_user,m_last};
   if(m_valid) begin
     $display("%0d,%0d,%h,%h,%b",t,o,v[o][31:0],{m_data,3'b0,debug_cost},m_ready);
     assert(o<T && {m_data,3'b0,debug_cost}===v[o][31:0] && m_user===(o%F==0) && m_last===(o%W==W-1)) else $fatal;
   end
   al=l_ready&&l_valid; ar=r_ready&&r_valid; am=m_ready&&m_valid;
   clk=1; #1 clk=0;
   if(al) begin i=i+1;l_valid=0;end
   if(ar) begin j=j+1;r_valid=0;end
   if(am) o=o+1;
   t=t+1;
   if(o==T) begin
     assert(i==T && j==T) else $fatal;
     $display("PASS %0d outputs lanes %0d cycles %0d",o,N,t); $finish;
   end
 end
 $fatal;
end
endmodule
