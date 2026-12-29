process.chdir(__dirname);
require("fs").mkdirSync("out",{recursive:true});
// Rough still of each effect, drawn additively from the real textures.
const fs=require("fs"),jpeg=require("jpeg-js");
const M="../CastRing/Media/";
const load=n=>{const b=fs.readFileSync(M+n+".tga");return{s:b.readUInt16LE(12),p:b.subarray(18)}};
const W=1200,H=820,o=Buffer.alloc(W*H*4,255);for(let i=0;i<W*H;i++){o[i*4]=60;o[i*4+1]=72;o[i*4+2]=52}
function draw(n,cx,cy,d,col,al=1,rot=0,add=true,clip=0,low=false){const t=load(n);d=Math.round(d);for(let y=0;y<d;y++)for(let x=0;x<d;x++){const dx=x+.5-d/2,dy=d/2-y-.5;if(clip<0&&dx>0||clip>0&&dx<0||low&&dy>0)continue;
 const u=(Math.cos(rot)*dx+Math.sin(rot)*dy)/d+.5,v=(-Math.sin(rot)*dx+Math.cos(rot)*dy)/d+.5;if(u<0||u>=1||v<0||v>=1)continue;
 const a=t.p[((v*t.s|0)*t.s+(u*t.s|0))*4+3]/255*al;const X=Math.round(cx-d/2)+x,Y=Math.round(cy-d/2)+y;if(X<0||Y<0||X>=W||Y>=H)continue;const i=(Y*W+X)*4;
 for(let k=0;k<3;k++)o[i+k]=add?Math.min(255,o[i+k]+col[k]*255*a):o[i+k]*(1-a)+col[k]*255*a}}
const TAU=2*Math.PI;
function ring(cx,cy,t,col,glyph){const arc=(1-(1-t)**2.2)*.65+t*.35;const S=90,band=S/2*.14,R=S/2*.98-band/2;draw("glow",cx,cy,S*(1.5+.5*arc),col,.6*arc*arc);
 draw("ring14",cx,cy,S,[0,0,0],.35,Math.PI,false,-1);draw("ring14",cx,cy,S,[0,0,0],.35,0,false,1);
 draw("ring14",cx,cy,S,col,1,Math.min(arc*TAU,Math.PI),false,-1);if(arc>.5)draw("ring14",cx,cy,S,col,1,arc*TAU,false,1);
 const br=.4+.6*arc,inner=(S-2*band-8)*(.9+.1*arc);draw("disc",cx,cy,inner,col.map(c=>c*br),1,0,false);draw(glyph,cx,cy,inner,[.06,.06,.08],1,0,false);
 for(let i=8;i>=0;i--){const a=(arc-.012*i)*TAU,f=1-i/9,w=Math.max(8,band*3)*(.45+.55*f);draw("spark",cx-R*Math.sin(a),cy-R*Math.cos(a),i?w:w*1.35,col.map(c=>.5+c/2),i?.6*f:1)}
 for(let i=0;i<6;i++){const a=(.07+i/6)*TAU,r=S/2+8+S*(1-t);draw("spark",cx-r*Math.sin(a),cy-r*Math.cos(a),12,col,.55+.45*arc)}}
// A cast near its start, middle and end.
ring(200,190,.05,[.66,.5,1],"bolt");ring(600,190,.45,[.66,.5,1],"bolt");ring(1000,190,.95,[.66,.5,1],"bolt");
const P=[["zap",12,1.7,.55,true,[.66,.5,1],0],["spark",22,.7,.26,false,[1,.5,.2],-2.2],["shard",14,1.2,.34,true,[.55,.85,1],0],["chunk",12,1.3,.22,false,[.55,.8,.25],4]];
P.forEach(([tex,n,sp,sz,aim,col,g],j)=>{const cx=200+j*260,cy=500,S=90,age=.22,t=age/.7;draw("shock",cx,cy,S+S*1.4*(1-(1-t)**2),col,(1-t)**1.5);
 for(let i=0;i<n;i++){const h=(i+.3)/n*TAU,sv=.7+.6*((i*7%10)/10),tr=S*.4+S*sp*sv*(age-.5*age*age),x=Math.cos(h)*tr,y=Math.sin(h)*tr-g*S*age*age/2;draw(tex,cx+x,cy-y,S*sz*(1-.4*t),col,1-t*t,aim?h-Math.PI/2:i,tex!=="chunk")}});
// The swing arc early, half way and ready.
[.15,.5,1].forEach((f,j)=>{const cx=200+j*400,cy=680,S=130,col=[.95,.86,.62],a=f*Math.PI/2;
 for(const c of [-1,1]){draw("ring10",cx,cy,S,[0,0,0],.35,-Math.PI/2,false,c,true);draw("ring10",cx,cy,S,col,1,c<0?-a:a-Math.PI,false,c,true)}});
fs.writeFileSync("out/cr_fx.jpg",jpeg.encode({data:o,width:W,height:H},95).data);
