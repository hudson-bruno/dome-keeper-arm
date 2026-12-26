/* Decode a Godot AudioStreamWAV payload, downmix to mono, resample, encode Godot IMA ADPCM.
   usage: ima <format 0=s8 1=s16> <channels> <in_rate> <out_rate> <out_frames>  (stdin -> stdout) */
#include <math.h>
#include <stdint.h>
#include <stdio.h>
#include <stdlib.h>
static const int ST[89]={7,8,9,10,11,12,13,14,16,17,19,21,23,25,28,31,34,37,41,45,50,55,60,66,73,80,88,97,107,118,130,143,157,173,190,209,230,253,279,307,337,371,408,449,494,544,598,658,724,796,876,963,1060,1166,1282,1411,1552,1707,1878,2066,2272,2499,2749,3024,3327,3660,4026,4428,4871,5358,5894,6484,7132,7845,8630,9493,10442,11487,12635,13899,15289,16818,18500,20350,22385,24623,27086,29794,32767};
static const int IX[16]={-1,-1,-1,-1,2,4,6,8,-1,-1,-1,-1,2,4,6,8};
int main(int c,char**v){
  int fmt=atoi(v[1]),ch=atoi(v[2]); double ir=atof(v[3]),or=atof(v[4]); long on=atol(v[5]);
  size_t cap=1<<20,n=0,k; uint8_t*b=malloc(cap);
  while((k=fread(b+n,1,cap-n,stdin))>0){n+=k; if(n==cap)b=realloc(b,cap*=2);}
  long fr=n/(ch*(fmt?2:1)); float*x=malloc((fr+1)*4);
  for(long i=0;i<fr;i++){float s=0; for(int j=0;j<ch;j++) s+= fmt? ((int16_t*)b)[i*ch+j] : ((int8_t*)b)[i*ch+j]*256.f; x[i]=s/ch;}
  double st=ir/or, fc=st>1?1/st*0.95:1.0; int H=(int)ceil(16*(st>1?st:1));
  uint8_t h[4]={0,0,0,0}; fwrite(h,1,4,stdout); int idx=0,prev=0; uint8_t cur=0; long m=on+(on&1);
  for(long i=0;i<m;i++){
    double y=0,p=i*st;
    if(i<on){ if(st==1.0) y=i<fr?x[i]:0; else { long q=(long)floor(p); double ws=0;
      for(long j=q-H+1;j<=q+H;j++){ double d=p-j,w=0.5+0.5*cos(M_PI*d/H),a=M_PI*d*fc,s=(fabs(a)<1e-9?1:sin(a)/a)*w; ws+=s; if(j>=0&&j<fr) y+=x[j]*s; } y/=ws; } }
    int s=(int)lrint(y); if(s>32767)s=32767; if(s<-32768)s=-32768;
    int d=s-prev,step=ST[idx],vp=step>>3,nb=0; if(d<0){nb=8;d=-d;}
    for(int mk=4;mk;mk>>=1){ if(d>=step){nb|=mk;d-=step;vp+=step;} step>>=1; }
    prev+= nb&8?-vp:vp; if(prev>32767)prev=32767; if(prev<-32768)prev=-32768;
    idx+=IX[nb]; if(idx<0)idx=0; if(idx>88)idx=88;
    if(i&1){cur|=nb<<4; putchar(cur);} else cur=nb;
  }
  return 0; }
