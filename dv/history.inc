 // Observe one arbitrary fixed RAM address and every tap. No memory cut.
 (* anyconst *) reg [X-1:0] addr;
 reg [63:0] expected_word,expected_old;
 reg valid_addr,reading,loading,shifting;
 reg [79:0] column;
 reg [39:0] prior_l[0:4];
 reg [159:0] prior_r[0:4],prior_w[0:4];
 integer t;
 always @(posedge clk) begin
   valid_addr<=addr<W && x<W;
   reading<=take;
   loading<=aresetn && state==LOAD;
   shifting<=state==ISSUE;
   expected_word<=(aresetn && state==LOAD && addr==x) ?
      {old[47:0],pair_q} : mem[addr];
   expected_old<=mem[x];
   column<={old,pair_q};
   for(t=0;t<5;t=t+1) begin
     prior_l[t]<=left[t];
     prior_r[t]<=right[t];
     prior_w[t]<=work[t];
   end
 end
 wire [4:0] row_ok;
 genvar rj;
 generate for(rj=0;rj<5;rj=rj+1) begin:verify_row
   wire [159:0] new_r={prior_r[rj][151:0],column[16*rj+:8]};
   assign row_ok[rj]=loading ?
     (left[rj]=={prior_l[rj][31:0],column[16*rj+8+:8]} &&
      right[rj]==new_r && work[rj]==new_r) :
     (left[rj]==prior_l[rj] && right[rj]==prior_r[rj] &&
      work[rj]==(shifting ? prior_w[rj]>>(8*LANES) : prior_w[rj]));
 end endgenerate
 wire contract=!valid_addr ||
   (mem[addr]==expected_word && (!reading || old==expected_old) && (&row_ok));
endmodule
