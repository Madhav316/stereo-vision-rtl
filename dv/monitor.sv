// Bind in an SVA simulator with a full-frame reference queue driving exp_*.
// ref_valid indexes the oldest outstanding expected beat, advanced on transfer.
module monitor #(parameter W=640,H=480,N=4)(
 input logic clk,aresetn,l_ready,r_ready,l_valid,r_valid,m_ready,m_valid,fault,
 input logic [9:0] lp,rp,input logic [30:0] payload,exp_payload,
 input logic ref_valid,take,malformed,support,lf,rf,emit,
 input logic [2:0] phase,input logic [9:0] x,input logic [8:0] y,
 input logic [15:0] pair_q,input logic [9:0] l,r);
 default clocking cb @(posedge clk); endclocking
 assume property (!aresetn |-> !l_valid && !r_valid);
 assume property (aresetn && l_valid && !l_ready |=> !aresetn || (l_valid && $stable(lp)));
 assume property (aresetn && r_valid && !r_ready |=> !aresetn || (r_valid && $stable(rp)));
 assert property (!aresetn |-> !l_ready && !r_ready);
 assert property (!aresetn |=> !(m_valid||lf||rf||fault) && phase==0 && x==0 && y==0);
 assert property (aresetn && m_valid && !m_ready |=> m_valid && $stable(payload));
 assert property (aresetn && (fault || (take && malformed)) |=> fault && !l_ready && !r_ready);
 assert property (aresetn && take && !malformed |=> phase==1 && pair_q==$past({l[7:0],r[7:0]}));
 assert property (aresetn && m_valid |-> ref_valid && payload==exp_payload);
 assert property (sync_accept_on (!aresetn) (take && !malformed && support |-> ##(2+16/N) emit));
 // Apply next assertion only on fair, continuously framed, marker-correct runs.
 assert property (sync_accept_on (!aresetn) (lf && rf |-> s_eventually take));
endmodule
