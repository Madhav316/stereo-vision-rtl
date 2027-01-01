module tb;
 reg clk=0,rst=1,valid=0,ready_out=0;
 reg [199:0] a,b;
 wire ready,valid_out;
 wire [12:0] cost;
 wire [3:0] disparity;
 matcher dut(.*);
 always #5 clk=~clk;
 integer fd,i,k,c,n,exp_d,exp_c,outputs=0,cycles=0;
 always @(posedge clk) begin
   cycles=cycles+1;
   if(cycles>50000) $fatal(1,"timeout");
   if(valid_out) begin
     if(cost!==exp_c[12:0] || disparity!==exp_d[3:0]) $fatal(1,"winner %d",outputs);
     if(ready_out) outputs=outputs+1;
   end
   if(valid && ready && i==15) begin exp_d=k; exp_c=c; end
 end
 initial begin
   fd=$fopen("vectors.hex","r");
   repeat(2) @(negedge clk);
   rst=0;
   for(n=0;n<11200;n=n+1) begin
     if($fscanf(fd,"%h %h %d %d %d",a,b,i,c,k)!=5 || i!=n%16) $fatal(1,"vector");
     valid=0;
     repeat($urandom_range(2,0)) begin ready_out=$urandom_range(1,0); @(negedge clk); end
     valid=1;
     do begin ready_out=$urandom_range(1,0); @(posedge clk); if(!ready) @(negedge clk); end while(!ready);
     @(negedge clk);
   end
   valid=0; ready_out=1;
   @(negedge clk);
   if(outputs!=700 || valid_out) $fatal(1,"count %d",outputs);
   $display("PASS %d RTL winners in %d cycles",outputs,cycles);
   $finish;
 end
endmodule
