 // p = pairs completed, q = tokens installed (before this rising edge).
 localparam F=W*H;
 wire [19:0] p=y*W+x, q=yout*W+yout_x;
 wire drain=state==DRAIN;
 wire finish=state==FINAL || (state==LOAD && !support);
 wire last_q=q==F-1;
 wire aligned=drain ? (p==0 && warm==0 && q>=F-D) :
   (q==(p>D ? p-D : 0) && warm==(p<D ? D-p : 0));
 wire phase_ok=state<=DRAIN && (!fault || state==WAIT_PAIR) &&
   (!m_valid || drain || state==WAIT_PAIR) &&
   (state!=ISSUE || (support && base%LANES==0 &&
     (base==0 || prev==base-LANES))) &&
   (state!=FINAL || (support && prev==16-LANES));
 wire inv=x<W && y<H && yout_x<W && yout<H && aligned && phase_ok;
 wire supported_q=yout>=2 && yout<H-2 && yout_x>=17 && yout_x<W-2;
 wire wants=(finish && p>=D) || (drain && move);
 wire coordinate_ok=!emit || ((state==FINAL)==supported_q &&
   (!supported_q || (x==yout_x+2 && y==yout+2)));
 reg prior_ok,reset_edge,consistent,expect_pending;
 reg [19:0] next_p,next_q;
 reg [2:0] next_s;
 always @(posedge clk) begin
   prior_ok<=inv;
   reset_edge<=!aresetn;
   consistent<=emit==wants && (!emit || move) && coordinate_ok;
   expect_pending<=wants || (m_valid && !m_ready);
   next_p<=finish ? (p==F-1 ? 0 : p+1) : p;
   next_q<=wants ? (last_q ? 0 : q+1) : q;
   case(state)
    WAIT_PAIR: next_s<=take && !malformed ? LOAD : WAIT_PAIR;
    LOAD: next_s<=support ? ISSUE : WAIT_PAIR;
    ISSUE: next_s<=base+LANES==16 ? FINAL : ISSUE;
    FINAL: next_s<=p==F-1 ? DRAIN : WAIT_PAIR;
    default: next_s<=move && last_q ? WAIT_PAIR : DRAIN;
   endcase
 end
 wire contract=reset_edge ? (inv && p==0 && q==0 && !m_valid &&
     state==WAIT_PAIR && !fault && !lf && !rf) :
   (!prior_ok || (inv && consistent && state==next_s &&
     p==next_p && q==next_q && m_valid==expect_pending));
 wire witness=aresetn && state==WAIT_PAIR && lf && rf && take && !malformed;
endmodule
