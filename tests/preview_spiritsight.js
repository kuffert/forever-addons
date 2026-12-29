const fs=require("fs"),jpeg=require("jpeg-js");const [,,shot,media,out]=process.argv;
const img=jpeg.decode(fs.readFileSync(shot),{maxMemoryUsageInMB:1024});
const load=n=>fs.readFileSync(media+"/"+n).subarray(18);
const veil=load("veil.tga"),shade=load("shade.tga");
const at=(t,u,v)=>{const x=Math.min(511,Math.max(0,u*512|0)),y=Math.min(511,Math.max(0,v*512|0));return t[((511-y)*512+x)*4+3]/255};
const s=0.6,W=1280,H=Math.round(img.height*W/img.width),o=Buffer.alloc(W*2*H*4,255);
for(let y=0;y<H;y++)for(let x=0;x<W;x++){const u=(x+.5)/W,v=(y+.5)/H;const i=((v*img.height|0)*img.width+(u*img.width|0))*4;
 let c=[0,1,2].map(k=>img.data[i+k]/255);const before=c.slice();
 // Colors and alphas as in SpiritSight.lua at strength s.
 for(const [col,a] of [[[0,.13,.32],at(veil,u,v)*s*.8],[[0,0,0],at(shade,u,v)*s*.75]]) c=c.map((p,k)=>p*(1-a)+col[k]*a);
 for(let k=0;k<3;k++){o[(y*W*2+x)*4+k]=before[k]*255;o[(y*W*2+W+x)*4+k]=c[k]*255;}}
fs.writeFileSync(out,jpeg.encode({data:o,width:W*2,height:H},88).data);
