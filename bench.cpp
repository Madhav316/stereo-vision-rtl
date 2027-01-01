#include "Vstereo.h"
#include "Vstereo___024root.h"
#include <vector>
#include <iostream>
#include <fstream>
#include <random>
#include <algorithm>
#include <cstdlib>
using namespace std;
constexpr int w=WIDTH,h=HEIGHT,N=w*h,F=w==640?2:20,T=F*N;
Vstereo dut;
#define check(e) do{if(!(e)){cerr<<"FAIL line "<<__LINE__<<" "<<#e<<" cycle "<<tick<<endl;exit(1);}}while(0)
int tick;
vector<unsigned char> l(T),r(T),d(T);
vector<unsigned short> c(T);
void edge(){dut.clk=1;dut.eval();dut.clk=0;dut.eval();tick++;}
void reset(){
 dut.aresetn=0; dut.l_valid=dut.r_valid=0;edge();edge();
 check(!dut.m_valid&&!dut.fault);
 dut.aresetn=1;dut.eval();
}
void drive(int i,int j){
 dut.l_data=l[i%T]; dut.r_data=r[j%T];
 dut.l_last=i%w==w-1; dut.r_last=j%w==w-1;
 dut.l_user=i%N==0; dut.r_user=j%N==0;
}
void negative(){
 for(int k=0;k<8;k++){
  reset();dut.m_ready=1;
  int pos=(k%4==0?0:k%4==1?1:k%4==2?2:w-1);
  for(int i=0;i<=pos;i++){
   while(!dut.l_ready||!dut.r_ready){check(tick<10000);edge();}
   drive(i,i);dut.l_valid=dut.r_valid=1;
   if(i==pos){
    if(k<4){if(k<2)dut.l_user^=1;else dut.l_last^=1;}
    else{if(k<6)dut.r_user^=1;else dut.r_last^=1;}
   }
   edge();dut.l_valid=dut.r_valid=0;
  }
  for(int j=0;j<5;j++)edge();
  check(dut.fault&&!dut.l_ready&&!dut.r_ready);
 }
 for(int phase=0;phase<=5;phase++){
  reset();int i=0;
  for(int limit=0;limit<100000;limit++){
   auto &a=*dut.rootp;
   if(phase==5 ? dut.m_valid : (a.stereo__DOT__state==phase && i>0)) break;
   check(limit<99999);
   drive(i,i);dut.l_valid=dut.r_valid=1;dut.m_ready=phase!=5;
   dut.eval();i+=dut.l_ready;edge();
  }
  reset();
 }
 cout<<"PASS 8 malformed markers, reset in 5 states + blocked output\n";
}
void run(bool paced){
 reset(); tick=0;
 int i=0,j=0,o=0,arr=0,peak=0,internal=0,skL=0,skR=0,stalls=0,sof=0,eol=0;
 int reported=0,last=-1,mask=0,blocked=0,held=0,prev=0,groups=0;
 int cross[16][2]={};
 mt19937 rng(590);
 auto arrival=[](int a)->long long{
    return (1LL*(a/N)*800*525+(a%N/w)*800+a%w)*1000/126;
 };
 while(o<T){
   check(tick<15000000);
   if(paced){while(arr<T && arrival(arr)<=tick)arr++;}
   else arr=T;
   if(paced)peak=max(peak,arr-min(i,j));
   drive(i,j);
   dut.l_valid=i<arr && (held&1 || paced || rng()%4);
   dut.r_valid=j<arr && (held&2 || (paced?tick>=arrival(j)+3:rng()%3));
   dut.m_ready=paced?tick%257>=12:rng()%3!=0;
   if(dut.m_valid && (dut.m_user||dut.m_last) && last!=o){
      last=o;dut.m_ready=0;
      sof+=dut.m_user;eol+=dut.m_last;
   }
   dut.eval();
   check(!dut.fault);
   auto &a=*dut.rootp;
   if(a.stereo__DOT__state==1){
     check(groups<T);
     check(a.stereo__DOT__x==groups%w && a.stereo__DOT__y==groups%N/w);
     check(a.stereo__DOT__pair_q==((l[groups]<<8)|r[groups]));
     groups++;
   }
   int payload=(dut.m_data<<15)|(dut.debug_cost<<2)|(dut.m_user<<1)|dut.m_last;
   if(blocked)check(dut.m_valid && payload==prev);
   prev=payload;
   blocked=dut.m_valid&&!dut.m_ready;stalls+=blocked;
   if(dut.m_valid){
      check(dut.m_user==(o%N==0) && dut.m_last==(o%w==w-1));
      check(dut.m_data==(d[o]==255?255:256+d[o]));
      check(dut.debug_cost==(c[o]&8191));
      if(d[o]!=255){mask|=1<<d[o];cross[d[o]][blocked]++;}
      o+=dut.m_ready;
   }
   held=(dut.l_valid&&!dut.l_ready)+2*(dut.r_valid&&!dut.r_ready);
   i+=dut.l_valid&&dut.l_ready;j+=dut.r_valid&&dut.r_ready;
   skL+=i>j;skR+=j>i;
   check(abs(i-j)<=1);
   internal=max(internal,max(i,j)-groups);
   edge();
   if(paced && o && o%N==0 && dut.m_valid==0 && o/N>reported){
      ++reported;
      cout<<"frame "<<reported<<" end="<<tick<<" slack_cycles="<<arrival(o)-tick<<"\n";
      if(LANE_COUNT==4) check(tick<=arrival(o));
   }
 }
 check(i==T&&j==T&&groups==T&&sof==F&&eol==F*h);
 if(paced)check(reported==F);
 int cycles=tick;
 dut.l_valid=dut.r_valid=0;dut.m_ready=1;
 for(int n=0;n<20;n++){check(!dut.m_valid);edge();}
 int bins=0;for(auto &b:cross)for(int z:b)bins+=!!z;
 if(w==40)check(mask==65535&&skL&&skR&&bins==32);
 cout<<"PASS lanes="<<LANE_COUNT<<" W="<<w<<" paced="<<paced<<" outputs="<<o<<" cycles="<<cycles
 <<" finite_batch_fps@100MHz="<<F*1.e8/cycles<<" peak_replay="<<(paced?peak:-1)<<" internal="<<internal
 <<" stalled="<<stalls<<" forced_SOF="<<sof<<" forced_EOL="<<eol<<" skewCycles="<<skL<<","<<skR<<" dXstall="<<bins<<"/32\n";
}
int main(){
 ifstream f(w==640?"vga.bin":"small.bin",ios::binary);
 for(int n=0;n<T;n+=N){
  for(auto p:{&l[n],&r[n],&d[n]})f.read((char*)p,N);
  f.read((char*)&c[n],2*N);check(f.good());
 }
 if(w==40)negative();
 run(false);if(w==640)run(true);
}
