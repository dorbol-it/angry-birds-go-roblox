// camera spots along race_001 that match render.rs, in studs: node cams.js <data.luau>
const s=require('fs').readFileSync(process.argv[2],'utf8'),c=s.match(/T.Origin = \{([^}]*)\}/)[1].split(',').map(Number),b=s.split('["race_001"]')[1].split('\n\t},')[0],P=[...b.matchAll(/^\t\t\{([^}]*)\}/gm)].map(m=>m[1].split(',').map(Number).slice(0,3));
const to=p=>[(p[0]-c[0])*3,(p[1]-c[1])*3,-(p[2]-c[2])*3].map(x=>+x.toFixed(1));
for(const f of [0.08,0.45,0.8]){const i=Math.floor(Math.fround(149*Math.fround(f))),p=P[i],q=P[Math.min(i+6,P.length-1)],v=q.map((x,k)=>x-p[k]),l=Math.hypot(...v),d=v.map(x=>x/l);console.log(f,'eye',to(p.map((x,k)=>x-d[k]*5+(k==1?3:0))),'look',to(p.map((x,k)=>x+d[k]*15)))}
