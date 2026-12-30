process.chdir(__dirname);
require("fs").mkdirSync("out",{recursive:true});
const fs=require("fs"),jpeg=require("jpeg-js");
const M="../TotemCross/Media/";
const T={};for(const n of ["disc","ring","half","flame","rock","drop","wind","bolt","arc3","frost","wolf","stormshield"])T[n]=fs.readFileSync(M+n+".tga").subarray(18);
const W=900,H=580,o=Buffer.alloc(W*H*4,255);for(let i=0;i<W*H;i++){o[i*4]=60;o[i*4+1]=72;o[i*4+2]=52}
function draw(n,cx,cy,d,col,al=1){for(let y=0;y<d;y++)for(let x=0;x<d;x++){let a=0;for(let s=0;s<4;s++){const u=(x+(s%2)*.5+.25)/d,v=(y+(s>>1)*.5+.25)/d;a+=T[n][((63-(v*64|0))*64+(u*64|0))*4+3]/1020}
 a*=al;const X=Math.round(cx-d/2)+x,Y=Math.round(cy-d/2)+y,i=(Y*W+X)*4;for(let k=0;k<3;k++)o[i+k]=o[i+k]*(1-a)+col[k]*255*a}}
const C=[[1,.32,.12],[.55,.8,.25],[.2,.55,1],[.86,.9,1]],G=["flame","rock","drop","wind"];
function arc(cx,cy,d,col,rot){for(let y=0;y<d;y++)for(let x=0;x<d;x++){const dx=x+.5-d/2,dy=d/2-y-.5;const u=(Math.cos(-rot)*dx-Math.sin(-rot)*dy)/d+.5,v=.5-(Math.sin(-rot)*dx+Math.cos(-rot)*dy)/d;if(u<0||u>=1||v<0||v>=1)continue;const a=T.arc3[((63-(v*64|0))*64+(u*64|0))*4+3]/255;const i=((Math.round(cy-d/2)+y)*W+Math.round(cx-d/2)+x)*4;for(let k=0;k<3;k++)o[i+k]=o[i+k]*(1-a)+col[k]*255*a}}
const SC=[.66,.5,1],K=[.06,.06,.08];
// g is the step: how many totems are up, which imbue, and the charges spent.
function cluster(cx,cy,s,g){const D=22*s,B=28*s,S=20*s,A=29*s,R=40*s,AL=[1,.25,.2];[[180,1],[240,0],[300,2],[360,3]].forEach(([ang,c])=>{const x=cx+R*Math.cos(ang*Math.PI/180),y=cy-(R*Math.sin(ang*Math.PI/180)+R/2);
 if(c>g){draw("disc",x,y,D*.34,[0,0,0],.5);draw("disc",x,y,D*.24,C[c],.55);return}
 draw("disc",x,y,D+2.5*s,[0,0,0],.5);if(g===2&&c===2)draw(G[c],x,y,D,C[c]);else if(g===3&&c<2)draw("ring",x,y,D,C[c]);else{draw("disc",x,y,D,C[c]);draw(G[c],x,y,D,K)}});
 const wy=cy-R/2;draw("disc",cx,wy,B+2.5*s,[0,0,0],.5);if(g<3){draw("disc",cx,wy,B,C[g]);draw(g===2?"frost":G[g],cx,wy,B,K)}else draw("ring",cx,wy,B,AL);
 const sy=cy-(R/2-2*R*Math.sin(Math.PI/3)),n=3-g;draw("disc",cx,sy,S,K);if(n===0)draw("ring",cx,sy,S,AL);draw("stormshield",cx,sy,S*.85,n?SC:AL);for(let i=0;i<n;i++)arc(cx,sy,A,SC,-2*Math.PI*i/3)}
for(let g=0;g<4;g++)cluster(120+g*220,75,2,g);
for(let g=0;g<4;g++)cluster(120+g*220,310,1,g);
for(const [cx,s] of [[220,2],[520,1]]){const cy=440,before=Buffer.from(o);cluster(cx,cy,s,1);for(let i=0;i<o.length;i++)o[i]=before[i]*.8+o[i]*.2;
 const wy=cy-((40+(40/2-2*40*Math.sin(Math.PI/3)))/3)*s;draw("disc",cx,wy,40*s,[.72,.88,1]);draw("wolf",cx,wy,40*s,[.06,.06,.08])}
draw("disc",760,450,160,[.72,.88,1]);draw("wolf",760,450,160,[.06,.06,.08]);
{const cx=780,cy=380,s=1;} 
for(const [cx,s] of [[340,2],[560,1]]){const cy=390-0;}
fs.writeFileSync("out/tc_preview.jpg",jpeg.encode({data:o,width:W,height:H},95).data);
