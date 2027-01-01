 // A pending output is only reachable in WAIT_PAIR or DRAIN.
 wire legal=!m_valid || state==WAIT_PAIR || state==DRAIN;
 reg was_blocked;
 reg [30:0] saved;
 reg from_legal,reset_seen;
 always @(posedge clk) begin
   from_legal<=legal;
   reset_seen<=!aresetn;
   was_blocked<=m_valid && !m_ready && aresetn;
   saved<={m_data,m_user,m_last,debug_cost};
 end
 reg prev_reset,expect_l,expect_r,good,bad,prev_fault;
 reg [15:0] snapshot;
 always @(posedge clk) begin
   prev_reset<=!aresetn;
   expect_l<=(lf && !take)||(l_valid && l_ready);
   expect_r<=(rf && !take)||(r_valid && r_ready);
   good<=take && !malformed;
   bad<=take && malformed;
   prev_fault<=fault;
   snapshot<={l[7:0],r[7:0]};
 end
 wire pairing=prev_reset || ((lf==expect_l) && (rf==expect_r)
   && (fault==(bad || prev_fault)) && (!good || (state==LOAD && pair_q==snapshot)));
 wire theorem=pairing && (!reset_seen || (!m_valid && !lf && !rf && !fault && state==WAIT_PAIR))
   && (!from_legal || (legal && (!was_blocked ||
      (m_valid && saved=={m_data,m_user,m_last,debug_cost}))));
endmodule
