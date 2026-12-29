// exported functions of an ELF32 library: node elfsyms.js <so> <regex>
const d=require('fs').readFileSync(process.argv[2]),re=new RegExp(process.argv[3]),u=o=>d.readUInt32LE(o),h=o=>d.readUInt16LE(o),sh=u(32),n=h(48),sz=h(46);let sym,str;
for(let i=0;i<n;i++){const o=sh+i*sz;if(u(o+4)===2){sym=o;str=sh+u(o+24)*sz}}
const so=u(sym+16),sn=u(sym+20)/16,st=u(str+16);let c=0;for(let i=0;i<sn;i++){const e=so+16*i,s=st+u(e),nm=d.toString('latin1',s,d.indexOf(0,s));if(re.test(nm)&&u(e+4)){console.log(u(e+4).toString(16),u(e+8),nm);c++}}console.log(c,'of',sn);
