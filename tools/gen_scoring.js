// Original score and earnings values -> Luau: node tools/gen_scoring.js
const fs=require('fs');
// scoring and earnings
const x=k=>fs.readFileSync('converted/187/xml/gameplay/misc/'+k+'.xml','utf8'),s=x('playerscoresystem'),e=x('economy'),v=(t,k)=>+t.match(new RegExp('<'+k+'>\\s*([-\\d.]+)'))[1];
const L=['-- Generated from the original 1.8.7 playerscoresystem.xml and economy.xml (tools/gen_scoring.js). Do not edit.','return {','\tCounters = {'];
for(const m of s.matchAll(/<ScoreCounter(\w+)>([\s\S]*?)<\/ScoreCounter\1>/g)){const f=[...m[2].matchAll(/<(\w+)>\s*([-\d.]+)\s*<\/\1>/g)];L.push(m[1]==='FinishingPosition'?'\t\tFinishingPosition = {'+f.map(q=>+q[2]).join(', ')+'},':`\t\t${m[1]} = {${f.map(q=>`${q[1]} = ${+q[2]}`).join(', ')}},`);}
const g=e.match(/<Earnings><Gradient>([\s\S]*?)<\/Gradient>/)[1];
const st=k=>'{'+[...s.match(new RegExp('<'+k+'>([\\s\\S]*?)</'+k+'>'))[1].matchAll(/<Stage(\d+)>\s*([-\d.]+)/g)].map(q=>`[${q[1]}] = ${+q[2]}`).join(', ')+'}';
L.push('\t},',`\tStage = ${st('StageMultiplier')}, BossStage = ${st('BossStageMultiplier')}, -- factors for the points of place, time and fruit; stages not listed: 1`,`\tEarnings = {m = ${v(g,'m')}, c = ${v(g,'c')}, t = ${v(g,'t')}, Win = ${v(e,'NormalWinningsProportion')}, Second = ${v(e,'2ndPlaceWinningsProportion')}, Last = ${v(e,'LastPlaceWinningsProportion')}},`,'}');
fs.writeFileSync('roblox/src/ABG/Data/Scoring.luau',L.join('\n')+'\n');
