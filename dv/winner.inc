 // Independent minimization using strict cost improvement. Earlier indices win ties.
 wire [16:0] refkey[0:LANES];
 assign refkey[0]=prev==0 ? 17'h1ffff : best;
 genvar aidx;
 generate for(aidx=0;aidx<LANES;aidx=aidx+1) begin:check_lane
   wire [12:0] score=bank[aidx].sad;
   localparam [3:0] offset=aidx;
   assign refkey[aidx+1]=((prev==0 && aidx==0) || score<refkey[aidx][16:4]) ?
     {score,prev+offset} : refkey[aidx];
 end endgenerate
 wire valid_group=prev<=16-LANES && prev%LANES==0 &&
    (prev==0 || best[3:0]<prev);
 reg check_best,check_out;
 reg [16:0] result;
 always @(posedge clk) begin
   check_best<=aresetn && valid_group && state==ISSUE && base!=0;
   check_out<=aresetn && valid_group && state==FINAL;
   result<=refkey[LANES];
 end
 wire contract=(!check_best || best==result) &&
   (!check_out || {debug_cost,m_data}=={result[16:4],12'h010,result[3:0]});
endmodule
