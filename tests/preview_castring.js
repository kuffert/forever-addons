process.chdir(__dirname);
require("fs").mkdirSync("out",{recursive:true});
// Draws the ring the way the addon composes it: two clipped, rotated half rings.
const fs=require("fs"),jpeg=require("jpeg-js");
const M="../CastRing/Media/";
const load=n=>{const b=fs.readFileSync(M+n+".tga");return{s:b.readUInt16LE(12),p:b.subarray(18)}};
const W=900,H=420,o=Buffer.alloc(W*H*4,255);for(let i=0;i<W*H;i++){o[i*4]=60;o[i*4+1]=72;o[i*4+2]=52}
function draw(t,cx,cy,d,col,al=1,rot=0,clip=0){for(let y=0;y<d;y++)for(let x=0;x<d;x++){const dx=x+.5-d/2,dy=d/2-y-.5;if(clip<0&&dx>0||clip>0&&dx<0)continue;
 const u=(Math.cos(rot)*dx+Math.sin(rot)*dy)/d+.5,v=(-Math.sin(rot)*dx+Math.cos(rot)*dy)/d+.5;if(u<0||u>=1||v<0||v>=1)continue;
 const a=t.p[((v*t.s|0)*t.s+(u*t.s|0))*4+3]/255*al;const i=((Math.round(cy-d/2)+y)*W+Math.round(cx-d/2)+x)*4;for(let k=0;k<3;k++)o[i+k]=o[i+k]*(1-a)+col[k]*255*a}}
function ring(cx,cy,size,th,gap,frac,col,glyph){const r=load("ring"+th),a=frac*2*Math.PI;
 draw(r,cx,cy,size,[0,0,0],.35,Math.PI,-1);draw(r,cx,cy,size,[0,0,0],.35,0,1);
 if(a>0)draw(r,cx,cy,size,col,1,Math.min(a,Math.PI),-1);if(a>Math.PI)draw(r,cx,cy,size,col,1,a,1);
 const inner=Math.round(size-2*(size/2*th/100)-2*gap);draw(load("disc"),cx,cy,inner,col);draw(load(glyph),cx,cy,inner,[.06,.06,.08])}
[[.12,[.66,.5,1],"bolt"],[.4,[.2,.55,1],"drop"],[.6,[1,.32,.12],"flame"],[.85,[.72,.88,1],"wolf"]].forEach(([f,c,g],i)=>ring(120+i*220,110,180,14,4,f,c,g));
[[.25,[.55,.85,1],"frost"],[.5,[.55,.8,.25],"rock"],[.75,[.86,.9,1],"wind"],[1,[.66,.5,1],"bolt"]].forEach(([f,c,g],i)=>ring(120+i*220,310,90,14,4,f,c,g));
fs.writeFileSync("out/cr_preview.jpg",jpeg.encode({data:o,width:W,height:H},95).data);
