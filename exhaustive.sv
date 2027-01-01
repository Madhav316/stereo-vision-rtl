module exhaustive;
 reg [7:0] a,b;
 wire [7:0] d;
 abs8 u(a,b,d);
 reg clk=0;
 reg [199:0] p;
 wire [12:0] sad;
 lane v(clk,1'b1,p,200'b0,sad);
 integer i,j,t,s,x;
 reg [15:0] mask;
 wire [16:0] prefix[0:16];
 assign prefix[0]=17'h1ffff;
 genvar n;
 generate for(n=0;n<16;n=n+1) begin:tie
    localparam [3:0] index=n;
    choose u(prefix[n],{mask[n]?13'd0:13'd6375,index},prefix[n+1]);
 end endgenerate
 initial begin
  for(i=0;i<256;i=i+1) for(j=0;j<256;j=j+1) begin
    a=i;b=j;#1;
    if(d!==((i>j)?i-j:j-i)) $fatal(1,"abs");
  end
  for(i=0;i<=6375;i=i+1) begin
    t=i;
    for(j=0;j<25;j=j+1) begin
      x=t>255?255:t;
      p[j*8+:8]=x;t=t-x;
    end
    #1;clk=1;#1;clk=0;
    if(sad!==i) $fatal(1,"sum");
  end
  for(i=1;i<65536;i=i+1) begin
    mask=i; #1;
    j=0;
    while(!mask[j]) j=j+1;
    if(prefix[16]!==j) $fatal(1,"tie mask");
  end
  $display("PASS 65535 nonempty minimum masks at comparator chain");
  $display("PASS 65536 ordered intensity pairs and 6376 constructed sums");
 end
endmodule
