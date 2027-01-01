#include "Vtest_top.h"
#include <algorithm>
#include <array>
#include <cstdint>
#include <fstream>
#include <iostream>
#include <random>
#include <vector>
using namespace std;
constexpr int W=WIDTH,H=HEIGHT,N=W*H,F=W==32?4:2,T=F*N;
constexpr uint32_t BASE=0x01000f80, STRIDE=0x100000;
Vtest_top v;
int cycle;
#define CHECK(x) do{if(!(x)){cerr<<"cycle "<<cycle<<" failed "<<#x<<" line "<<__LINE__<<endl; exit(1);}}while(0)
vector<uint16_t> pairs_in(T), expected(T), costs(T);
void edge(){v.clk=1; v.eval(); v.clk=0; v.eval();}
void reset(){
    v.aresetn=v.start=v.rvalid=v.rlast=v.rresp=0;
    v.arready=v.gate_l=v.gate_r=v.m_ready=1;
    edge();edge();v.aresetn=1;v.eval();
    CHECK(v.idle && !v.arvalid && !v.m_valid && !v.pending_pairs && !v.fault && !v.error);
}
void aborts(){
    for(int k=0;k<7;k++){
        reset();v.base_addr=k==0?BASE+1:k==1?0xffffff80:BASE;
        v.start=1;edge();v.start=0;
        if(k<2){CHECK(v.error && !v.arvalid);continue;}
        edge();CHECK(v.arvalid);
        if(k==2)continue; // cancel while address pending
        edge();CHECK(v.rready);
        v.rvalid=1;v.rdata=0x4321;
        v.rresp=k==3?2:0;v.rlast=k==4;
        edge();
        if(k==3 || k==4){CHECK(v.error);continue;}
        if(k==5){
            for(int i=1;i<16;i++)edge();
            CHECK(v.error); // missing last
        } else {
            v.rvalid=0;v.gate_l=0;edge();
            CHECK(v.l_valid && !v.r_valid); // reset after only right accepted
        }
    }
    reset();
    cout<<"PASS address, response, RLAST errors and coordinated aborts\n";
}
struct Hold {
    bool stalled=false;
    uint64_t word=0;
    void sample(bool valid,bool ready,uint64_t value){
        if(stalled)CHECK(valid && word==value);
        stalled=valid&&!ready;word=value;
    }
};
void run(bool interrupt){
    reset();
    int lf=0,rf=0,out=0,desc=0,finished=0,ar=0,received=0;
    int beats=0,delay=0,index=0,peak=0,leftAhead=0,rightAhead=0;
    int lastForced=-1,arwait=0,gaps=0,blocked=0,slow=0;
    bool response=false;
    Hold l,r,m,addr;
    mt19937 rng(453);
    array<int,F> launch{},end{};
    for(cycle=0;cycle<10000000;cycle++){
        v.start=desc<F && v.idle && (W==32 || cycle>=int64_t(desc)*100000000/30);
        v.base_addr=BASE+desc*STRIDE;
        v.arready=rng()%4!=0;
        if(beats && !response){
            if(delay) delay--;
            else if(rng()%5!=0) response=true;
            else gaps++;
        }
        v.rvalid=response;v.rlast=beats==1;v.rresp=0;
        if(response){
            v.rdata=0;
            for(int b=0;b<4;b++)v.rdata|=uint64_t(pairs_in[index+b])<<(16*b);
        }
        // A gate may only close before an offer or after its acceptance.
        v.gate_l=(l.stalled && v.gate_l)||rng()%8!=0;
        v.gate_r=(r.stalled && v.gate_r)||rng()%5!=0;
        v.m_ready=cycle%257>=12;
        if(v.m_valid && (v.m_user||v.m_last||(interrupt && out==W*2+18)) && lastForced!=out){
            lastForced=out;v.m_ready=0;
        }
        v.eval();
        CHECK(!v.error && !v.fault);
        CHECK(v.pending_pairs==received-min(lf,rf) && v.pending_pairs<=128);
        peak=max(peak,int(v.pending_pairs));
        if(v.start){launch[desc]=cycle;desc++;}
        if(v.done){finished++;CHECK(lf==finished*N && rf==finished*N);}
        addr.sample(v.arvalid,v.arready,v.araddr);
        if(v.arvalid){
            CHECK(v.arlen==15 && v.arsize==3 && v.arburst==1);
            CHECK((v.araddr&4095)<=3968 && !beats);
            CHECK(ar<T/64 && v.araddr==BASE+ar/(N/64)*STRIDE+(ar%(N/64))*128);
            if(v.arready){
                index=ar*64;beats=16;ar++;
                delay=12+rng()%21;
                if(ar%31==0){delay+=120;slow++;}
            }else arwait++;
        }
        if(v.rvalid && v.rready){
            response=false;beats--;index+=4;received+=4;
        }
        l.sample(v.l_valid,v.l_ready,(v.l_data<<2)|(v.l_user<<1)|v.l_last);
        r.sample(v.r_valid,v.r_ready,(v.r_data<<2)|(v.r_user<<1)|v.r_last);
        m.sample(v.m_valid,v.m_ready,(uint64_t(v.m_data)<<15)|(v.debug_cost<<2)|(v.m_user<<1)|v.m_last);
        if(v.l_valid){
            CHECK(lf<T && v.l_data==(pairs_in[lf]&255));
            CHECK(v.l_user==(lf%N==0) && v.l_last==(lf%W==W-1));
            lf+=v.l_ready;
        }
        if(v.r_valid){
            CHECK(rf<T && v.r_data==(pairs_in[rf]>>8));
            CHECK(v.r_user==(rf%N==0) && v.r_last==(rf%W==W-1));
            rf+=v.r_ready;
        }
        CHECK(abs(lf-rf)<=1);
        leftAhead+=lf>rf;rightAhead+=rf>lf;
        if(v.m_valid){
            CHECK(out<T && v.m_data==expected[out] && v.debug_cost==costs[out]);
            CHECK(v.m_user==(out%N==0) && v.m_last==(out%W==W-1));
            blocked+=!v.m_ready;
            if(interrupt && out==W*2+18 && !v.m_ready){reset();return;}
            if(v.m_ready && ++out%N==0)end[out/N-1]=cycle+1;
        }
        edge();
        if(out==T)break;
    }
    CHECK(!interrupt && out==T && lf==T && rf==T && received==T);
    CHECK(v.idle && !beats && finished==F && desc==F && ar==T/64);
    CHECK(leftAhead && rightAhead && blocked && gaps && arwait);
    v.start=0;
    for(int k=0;k<20;k++){CHECK(!v.m_valid&&!v.arvalid&&!v.l_valid&&!v.r_valid);edge();}
    cout<<"PASS W="<<W<<" frames="<<F<<" outputs="<<out<<" bursts="<<ar<<" peak_pairs="<<peak
        <<" skew_L/R="<<leftAhead<<"/"<<rightAhead<<" sink_stalls="<<blocked
        <<" AR_wait="<<arwait<<" R_gaps="<<gaps<<" slow="<<slow<<endl;
    for(int f=0;f<F;f++){
        int latency=end[f]-launch[f];
        cout<<"frame="<<f<<" start="<<launch[f]<<" end="<<end[f]<<" latency="<<latency;
        if(W==640){
            int deadline=int64_t(f+1)*100000000/30;
            CHECK(end[f]<=deadline);
            cout<<" slack="<<deadline-end[f]<<" active_Mpair/s="<<100.*N/latency;
        }
        cout<<endl;
    }
}
int main(){
    ifstream in(to_string(W)+".bin",ios::binary);
    for(int j=0;j<T;j+=N)
        for(auto p:{&pairs_in[j],&expected[j],&costs[j]}) {
            in.read((char*)p,N*2);CHECK(in.good());
        }
    if(W==32){aborts();run(true);cout<<"PASS reset on stalled output\n";}
    run(false);
}
