// expected world box and node centres of an exported GLB: node glb_expect.js <glb> [name ...]
const fs=require('fs'),d=fs.readFileSync(process.argv[2]),g=JSON.parse(d.toString('utf8',20,20+d.readUInt32LE(12)));const lo=[1e9,1e9,1e9],hi=[-1e9,-1e9,-1e9];
g.nodes.forEach((n,i)=>{const a=g.accessors[g.meshes[n.mesh].primitives[0].attributes.POSITION];for(let k=0;k<3;k++){lo[k]=Math.min(lo[k],n.translation[k]+a.min[k]);hi[k]=Math.max(hi[k],n.translation[k]+a.max[k])}
if(i%60===0||process.argv.slice(3).includes(n.name))console.log(n.name,'centre',n.translation.map(x=>x.toFixed(2)).join(', '),'size',a.max.map((x,k)=>(x-a.min[k]).toFixed(2)).join(', '))});
console.log('box',lo.map(x=>x.toFixed(1)).join(', '),'to',hi.map(x=>x.toFixed(1)).join(', '),'size',hi.map((x,k)=>(x-lo[k]).toFixed(1)).join(', '),'untextured materials',g.materials.filter(m=>!m.pbrMetallicRoughness.baseColorTexture).map(m=>m.name).join());
