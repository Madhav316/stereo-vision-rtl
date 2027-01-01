// One complete pair of patches per accepted beat, d=0..15 in order.
module matcher(input wire clk,rst,valid,ready_out,
 input wire [199:0] a,b, output wire ready,
 output reg valid_out, output reg [12:0] cost, output reg [3:0] disparity);
 reg [3:0] index;
 reg [12:0] sad;
 integer i;
 reg [7:0] x,y;
 always @* begin
   sad=0;
   for(i=0;i<25;i=i+1) begin
     x=a[i*8+:8];
     y=b[i*8+:8];
     sad=sad+((x>=y)?(x-y):(y-x));
   end
 end
 assign ready=!rst && (!valid_out || ready_out);
 always @(posedge clk) begin
   if(rst) begin
     index<=0;
     valid_out<=0;
     cost<=0;
     disparity<=0;
   end else if(ready) begin
     valid_out<=valid && index==15;
     if(valid) begin
       if(index==0 || sad<cost) begin
         disparity<=index;
         cost<=sad;
       end
       index<=index+1'b1;
     end
   end
 end
endmodule
