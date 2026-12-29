// King Pig's balloons: BP_IBL takes the colour from a picture of a ball by the way a point faces the camera, times the painted colour. Roblox has no such material, so
// the texture coordinates are set to that place on the ball for a camera behind the kart. Eyes, mouths and crowns keep their painted colour (ours: easier on the eye).
const fs=require('fs');const {readPng,writePng}=require('./png.js');
const d=fs.readFileSync('roblox/fx/fxmesh.glb');const jl=d.readUInt32LE(12),j=JSON.parse(d.toString('utf8',20,20+jl)),B=28+jl;
const node=j.nodes.find(n=>n.name==='kingpigballoon1'),p=j.meshes[node.mesh].primitives[0];
const rd=(a,n)=>{const A=j.accessors[a],V=j.bufferViews[A.bufferView],o=B+(V.byteOffset||0)+(A.byteOffset||0),ct=A.componentType,sz={5121:1,5123:2,5125:4,5126:4}[ct],st=V.byteStride||sz*n,out=[];for(let i=0;i<A.count;i++){const v=[];for(let k=0;k<n;k++){const q=o+i*st+k*sz;v.push(ct===5121?d[q]:ct===5123?d.readUInt16LE(q):ct===5125?d.readUInt32LE(q):d.readFloatLE(q))}out.push(v)}return out};
const P=rd(p.attributes.POSITION,3),N=rd(p.attributes.NORMAL,3),C=rd(p.attributes.COLOR_0,4),I=rd(p.indices,1).map(v=>v[0]);
// picture: the reflection sphere on the left, white on the right
const m=readPng('converted/187/tex/effects/ibl/kingpigballoon_ibl.png'),W=128,H=64,px=Buffer.alloc(W*H*4,255);for(let y=0;y<64;y++)m.p.copy(px,y*W*4,y*64*4,(y+1)*64*4);
writePng('roblox/fx/kingpigballoon_ball.png',{W,H,p:px});const png=fs.readFileSync('roblox/fx/kingpigballoon_ball.png');
const body=c=>Math.max(...c.slice(0,3))-Math.min(...c.slice(0,3))<12&&c[0]>=170&&c[0]<250||c[1]-c[0]>15&&c[0]>100; // the greys of skin and knots, and the nostrils
const uv=(n,on)=>on?[(0.5-0.47*n[0])*0.5,0.5-0.47*n[1]]:[0.75,0.5];
const bufs=[],views=[],acc=[];let off=0;const add=(b,target)=>{while(b.length%4)b=Buffer.concat([b,Buffer.alloc(1)]);views.push({buffer:0,byteOffset:off,byteLength:b.length,...(target?{target}:{})});bufs.push(b);off+=b.length;return views.length-1};
const F=a=>{const b=Buffer.alloc(a.length*4);a.forEach((v,i)=>b.writeFloatLE(v,i*4));return b};const mm=(f)=>[0,1,2].map(k=>P.reduce((s,q)=>f(s,q[k]),P[0][k]));
const pos=(acc.push({bufferView:add(F(P.flat()),34962),componentType:5126,count:P.length,type:'VEC3',min:mm(Math.min),max:mm(Math.max)}),acc.length-1);
const nor=(acc.push({bufferView:add(F(N.flat()),34962),componentType:5126,count:P.length,type:'VEC3'}),acc.length-1);
const col=(acc.push({bufferView:add(Buffer.from(C.flat()),34962),componentType:5121,normalized:true,count:P.length,type:'VEC4'}),acc.length-1);
const ib=Buffer.alloc(I.length*2);I.forEach((v,i)=>ib.writeUInt16LE(v,i*2));const idx=(acc.push({bufferView:add(ib,34963),componentType:5123,count:I.length,type:'SCALAR'}),acc.length-1);
const meshes=[],nodes=[];['kingpigballoon1'].forEach((n,k)=>{const u=(acc.push({bufferView:add(F(P.map((_,i)=>uv(N[i],body(C[i]))).flat()),34962),componentType:5126,count:P.length,type:'VEC2'}),acc.length-1);meshes.push({name:n,primitives:[{attributes:{POSITION:pos,NORMAL:nor,TEXCOORD_0:u,COLOR_0:col},indices:idx,material:0}]});nodes.push({name:n,mesh:k,translation:[k*15,0,0]})});
const iv=add(png);const js={asset:{version:'2.0'},scene:0,scenes:[{nodes:[0]}],nodes,meshes,materials:[{name:'ball',pbrMetallicRoughness:{baseColorTexture:{index:0},metallicFactor:0,roughnessFactor:1}}],textures:[{source:0}],images:[{bufferView:iv,mimeType:'image/png'}],accessors:acc,bufferViews:views,buffers:[{byteLength:off}]};
let jb=Buffer.from(JSON.stringify(js));while(jb.length%4)jb=Buffer.concat([jb,Buffer.from(' ')]);const h=Buffer.alloc(12);h.write('glTF');h.writeUInt32LE(2,4);h.writeUInt32LE(28+jb.length+off,8);const c1=Buffer.alloc(8);c1.writeUInt32LE(jb.length,0);c1.write('JSON',4);const c2=Buffer.alloc(8);c2.writeUInt32LE(off,0);c2.write('BIN\0',4,'latin1');
fs.writeFileSync('roblox/fx/kingpigballoon.glb',Buffer.concat([h,c1,jb,c2,...bufs]));console.log('verts',P.length,'skin',C.filter(body).length,'bytes',28+jb.length+off);
const hist={};C.filter(c=>!body(c)).forEach(c=>{const k=c.slice(0,3).map(x=>x>>4).join();hist[k]=(hist[k]||0)+1});console.log(Object.entries(hist).sort((a,b)=>b[1]-a[1]).slice(0,12).join(' | '));
