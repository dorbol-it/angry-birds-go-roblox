// who calls a function: node callers.js <regex>
const m=require('./armdis.js'),re=new RegExp(process.argv[2]),T=new Map(m.F.filter(f=>re.test(f.name)).map(f=>[f.a,f.name])),out=new Set();
for(const f of m.F)for(let a=f.a;a<f.a+f.size;a+=4){const o=m.off(a);if(o<0)break;const w=m.u(o);if((w>>>25&7)===5){const t=a+8+((w&0xffffff)<<8>>6);if(T.has(t)&&t!==f.a)out.add(T.get(t)+'  <-  '+f.name+' @'+a.toString(16))}}
[...out].forEach(x=>console.log(x));
