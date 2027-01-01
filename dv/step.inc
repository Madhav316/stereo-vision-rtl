 reg expected_valid, expected_user, expected_last, border, issued, loaded;
 reg [3:0] group;
 reg [9:0] hl,hr;
 reg [2:0] next_phase;
 reg check_phase;
 always @(posedge clk) begin
   hl<=l_ready&&l_valid ? {l_user,l_last,l_data}:l;
   hr<=r_ready&&r_valid ? {r_user,r_last,r_data}:r;
   expected_valid<=emit || (m_valid&&!m_ready);
   expected_user<=yout_x==0 && yout==0;
   expected_last<=yout_x==W-1;
   border<=emit && state!=FINAL;
   issued<=state==ISSUE;
   loaded<=state==LOAD;
   group<=base;
   check_phase<=state==LOAD || state==ISSUE;
   next_phase<=state==ISSUE ? (base==16-LANES ? FINAL : ISSUE) :
     (support ? ISSUE : WAIT_PAIR);
 end
 reg wrote;
 always @(posedge clk) wrote<=emit;
 wire check_all=theorem &&
 (prev_reset ? (x==0 && y==0 && yout_x==0 && yout==0 && warm==D) :
  (l==hl && r==hr && m_valid==expected_valid &&
  (!wrote || (m_user==expected_user && m_last==expected_last)) &&
  (!border || (m_data==255 && debug_cost==8191)) &&
  (!issued || (prev==group && base==((group+LANES)&15))) &&
  (!loaded || base==0) && (!check_phase || state==next_phase)));
endmodule
