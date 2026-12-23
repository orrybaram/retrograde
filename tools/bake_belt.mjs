#!/usr/bin/env node
// Bakes the asteroid belt's rocks the way tools/bake_asteroid.mjs bakes stone 2's (same pages, same colours).
//   node tools/bake_belt.mjs
import { writeFileSync } from 'node:fs';
import { deflateSync } from 'node:zlib';
import { dirname, join } from 'node:path';
import { fileURLToPath } from 'node:url';

const OUT = join(dirname(fileURLToPath(import.meta.url)), '../assets/asteroids/belt');
const TEXEL=2,B=[115,107,102],MARE=[70,72,78],RIM=1,BOULDER=2,EDGE=3;
const mix=(a,b,t)=>a.map((v,i)=>v+(b[i]-v)*t),dark=(c,t)=>mix(c,[0,0,0],t),light=(c,t)=>mix(c,[255,255,255],t);
const rng=seed=>{let a=seed>>>0;return()=>{a=(a+0x6D2B79F5)|0;let t=Math.imul(a^(a>>>15),1|a);t=(t+Math.imul(t^(t>>>7),61|t))^t;return((t^(t>>>14))>>>0)/4294967296}};
const h3=(x,y,z)=>{const h=Math.sin(x*127.1+y*311.7+z*74.7)*43758.5453;return h-Math.floor(h)};
const vn=(x,y,z)=>{const i=Math.floor(x),j=Math.floor(y),k=Math.floor(z),s=t=>t*t*(3-2*t),l=(a,b,t)=>a+(b-a)*t,u=s(x-i),v=s(y-j),w=s(z-k);
 const f=q=>l(l(h3(i,j,q),h3(i+1,j,q),u),l(h3(i,j+1,q),h3(i+1,j+1,q),u),v);return l(f(k),f(k+1),w)};
const fbm=(x,y,z,f,o,off)=>{let s=0,a=.5,n=0;for(let i=0;i<o;i++){s+=a*vn(x*f+off,y*f+off*1.7,z*f-off);n+=a;f*=2;a*=.5}return s/n};
const smin=(a,b,k)=>{const h=Math.max(k-Math.abs(a-b),0)/k;return Math.min(a,b)-h*h*k*.25},smax=(a,b,k)=>-smin(-a,-b,k);
function bake(kind,RADIUS,SEED){
 const R=RADIUS/TEXEL,r=rng(SEED*7919+13),j=a=>(r()*2-1)*a,big=RADIUS/175,det=Math.max(1,big**.8);
 const s={lobes:[],bites:[],cuts:[],craters:[],k:.6,rough:.08};
 const a=r()*6.283,c=Math.cos(a),n=Math.sin(a);
 if(kind==='worn'){const d=.36+j(.08);s.lobes=[[-c*d,-n*d,.72+j(.05)],[c*d,n*d,.56+j(.08)]];
  for(let i=0;i<2;i++){const t=r()*6.283;s.bites.push([Math.cos(t)*1.12,Math.sin(t)*1.12,.26+r()*.16])}}
 if(kind==='bite'){const d=.44;s.lobes=[[-c*d,-n*d,.74],[c*(d+.1),n*(d+.1),.5]];s.bites=[[.2*c+n*.98,.2*n-c*.98,.55+j(.06)],[-c*1.22-n*.5,-n*1.22+c*.5,.3]]}
 if(kind==='slab'||kind==='shard'){s.lobes=[[0,0,1.05]];s.k=.05;s.rough=.05;const N=kind==='slab'?6:5;
  for(let i=0;i<N;i++){const t=a+i*6.283/N+j(.28),along=Math.abs(Math.cos(t-a));s.cuts.push([Math.cos(t),Math.sin(t),(kind==='slab'?.42+.5*along:.4+.5*along*along)+j(.06)])}}
 const nc=kind==='worn'?Math.round(7*det):kind==='bite'?Math.round(5*det):1;
 for(let i=0;i<nc;i++){const t=r()*6.283,q=Math.sqrt(r())*.85;s.craters.push([Math.cos(t)*q,Math.sin(t)*q,(.035+r()*r()*.15)/det**.5])}
 const field=(x,y)=>{let d=9;for(const l of s.lobes)d=smin(d,Math.hypot(x-l[0],y-l[1])-l[2],s.k);
  for(const p of s.cuts)d=smax(d,x*p[0]+y*p[1]-p[2],.07);for(const b of s.bites)d=smax(d,b[2]-Math.hypot(x-b[0],y-b[1]),.12);
  const t=Math.min(1,Math.max(0,-d/.62));return{e:d+(fbm(x,y,0,2.6*det,3,SEED*3.1+5)-.5)*2*s.rough/det**.5,z:.62*Math.sqrt(t*(2-t))}};
 const W=Math.ceil(R*3.1/4)*4,o=W/2,P=1/R,g=Math.max(1,Math.round(R*.02)),off=SEED*2.3+7.3,at=i=>(i+.5-o)*P;
 const f=Array.from({length:W*W},(_,k)=>field(at(k%W),at(Math.floor(k/W))));
 const col=[],slope=[],detail=[],fresh=kind==='slab'||kind==='shard',mare=mix(B,MARE,.3),pale=light(B,fresh?.09:.03);
 for(let y0=g;y0<W-g;y0++)for(let i=g;i<W-g;i++){const k=y0*W+i;if(f[k].e>=0)continue;const x=at(i),y=at(y0),z=f[k].z;
  slope[k]=[(f[k-g].z-f[k+g].z)/(2*g*P),(f[k-g*W].z-f[k+g*W].z)/(2*g*P)];
  let q=fbm(x,y,z,1.5*det,4,off)>.56?mare:pale;
  for(const b of s.bites){const d=Math.hypot(x-b[0],y-b[1])/b[2]+(fbm(x,y,z,5,2,off)-.5)*.1;if(d<1.3)q=mare;else if(d<1.39)q=light(B,.2)}
  for(const w of s.craters){const dx=x-w[0],dy=y-w[1],d=Math.hypot(dx,dy);if(d>=w[2])continue;
   if(d>w[2]-Math.max(.02/det,1.3*P)){const l=d||1;detail[k]=[dx/l,dy/l,RIM]}else q=dark(q,.27)}
  const t=h3(i,y0,SEED);if(t>.95)q=light(q,.06);else if(t<.05)q=dark(q,.08);col[k]=q}
 const br=rng(SEED*101+7),NB=RADIUS<45?2:Math.round(20*big);
 for(let m=0,tr=0;m<NB&&tr<NB*12;tr++){const t=br()*6.283,d=Math.sqrt(br())*1.2,x=Math.cos(t)*d,y=Math.sin(t)*d,size=(.02+br()**3*.03)/big**.8*Math.min(1,big*1.5),sd=br()*99;
  if(field(x,y).e>.012)continue;m++;const cx=x*R+o,cy=y*R+o,q=Math.max(size*R,.9),home=slope[Math.floor(cy)*W+Math.floor(cx)]??[0,0];
  for(let v=Math.floor(cy-q*1.3);v<=cy+q*1.3;v++)for(let u=Math.floor(cx-q*1.3);u<=cx+q*1.3;u++){const dx=u+.5-cx,dy=v+.5-cy,an=Math.atan2(dy,dx);
   if(Math.hypot(dx,dy)>=q*(.78+.4*vn(Math.cos(an)*1.6+sd,Math.sin(an)*1.6,0)))continue;const k=v*W+u;if(!col[k])continue;col[k]=B;slope[k]=home;detail[k]=[dx/q/1.3,dy/q/1.3,BOULDER]}}
 for(let k=0;k<W*W;k++){if(!col[k]||detail[k]?.[2]===BOULDER||(col[k-1]&&col[k+1]&&col[k-W]&&col[k+W]))continue;const x=k%W-o,y=Math.floor(k/W)-o,l=Math.hypot(x,y)||1;detail[k]=[x/l,y/l,EDGE]}
 // Outline by casting rays from the middle: every shape here is star-shaped enough for collisions.
 const N=Math.max(16,Math.min(56,Math.round(RADIUS/5))),out=[];
 for(let i=0;i<N;i++){const t=i/N*6.2832;let e=1.55;while(e>.05&&field(Math.cos(t)*e,Math.sin(t)*e).e>=0)e-=.008;out.push(Math.round(Math.cos(t)*e*RADIUS),Math.round(Math.sin(t)*e*RADIUS))}
 const H=W*3,raw=Buffer.alloc((W*4+1)*H),put=(p,k,c)=>{const q=(p*W+Math.floor(k/W))*(W*4+1)+1+(k%W)*4;for(let i=0;i<4;i++)raw[q+i]=Math.max(0,Math.min(255,Math.round(c[i])))};
 const sg=(v,span)=>(Math.max(-1,Math.min(1,v/span))+1)*127.5;
 for(let k=0;k<W*W;k++){const c2=col[k];put(0,k,c2?[...c2,255]:[0,0,0,0]);if(!c2)continue;put(1,k,[sg(slope[k][0],4),sg(slope[k][1],4),0,255]);const d=detail[k];put(2,k,d?[sg(d[0],1),sg(d[1],1),d[2]*60,255]:[127.5,127.5,0,255])}
 const png=Buffer.concat([Buffer.from([137,80,78,71,13,10,26,10]),chunk('IHDR',(()=>{const b=Buffer.alloc(13);b.writeUInt32BE(W,0);b.writeUInt32BE(H,4);b[8]=8;b[9]=6;return b})()),chunk('IDAT',deflateSync(raw,{level:9})),chunk('IEND',Buffer.alloc(0))]);
 let far=0;for(let i=0;i<out.length;i+=2)far=Math.max(far,Math.hypot(out[i],out[i+1]));
 return{kind,r:Math.ceil(far),w:W,outline:out,png}}
const CRC=[];for(let n=0;n<256;n++){let c=n;for(let k=0;k<8;k++)c=c&1?0xedb88320^(c>>>1):c>>>1;CRC[n]=c>>>0}
const crc=b=>{let c=0xffffffff;for(const x of b)c=CRC[(c^x)&255]^(c>>>8);return(c^0xffffffff)>>>0};
function chunk(t,d){const l=Buffer.alloc(4);l.writeUInt32BE(d.length);const td=Buffer.concat([Buffer.from(t),d]),c=Buffer.alloc(4);c.writeUInt32BE(crc(td));return Buffer.concat([l,td,c])}
const set=[['worn',270,3],['bite',235,8],['worn',200,12],['bite',130,1],['worn',112,5],['slab',105,6],['worn',84,9],['slab',76,14],['shard',66,4],['worn',48,21],['slab',42,17],['shard',38,23],['slab',28,31],['worn',24,33],['shard',19,35]];
set.forEach((a, i) => {
  const rock = bake(...a), name = `rock_${String(i).padStart(2, '0')}`;
  writeFileSync(join(OUT, `${name}.png`), rock.png);
  writeFileSync(join(OUT, `${name}.tres`), `[gd_resource type="Resource" script_class="AsteroidArt" load_steps=3 format=3]

[ext_resource type="Script" path="res://entities/structures/AsteroidArt.gd" id="1_art"]
[ext_resource type="Texture2D" path="res://assets/asteroids/belt/${name}.png" id="2_atlas"]

[resource]
script = ExtResource("1_art")
atlas = ExtResource("2_atlas")
size = ${rock.w * TEXEL}.0
outline = PackedVector2Array(${rock.outline.join(', ')})
`);
  console.log(`${name} ${rock.kind} r${rock.r}`);
});
