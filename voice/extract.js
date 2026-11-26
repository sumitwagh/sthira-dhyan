const fs=require('fs'),vm=require('vm'),crypto=require('crypto');
const ctx={};vm.createContext(ctx);
vm.runInContext(['course-1.js','course-2.js','course-3.js','course-4.js'].map(f=>fs.readFileSync(f,'utf8')).join('\n')+'\n'+fs.readFileSync('scripts.js','utf8')+';this.C=COURSE;this.S=SCRIPTS;',ctx);
const C=ctx.C,S=ctx.S; const phrases=new Map();
const id=t=>crypto.createHash('md5').update(t).digest('hex').slice(0,10);
const add=(t,pack)=>{t=t.trim(); if(!t) return; if(!phrases.has(t)) phrases.set(t,{id:id(t),text:t,pack});};
for(const [k,s] of Object.entries(S)){ for(const f of ['open','pool','close','remind']) (s[f]||[]).forEach(t=>add(t,'s-'+k)); (s.cycle||[]).forEach(c=>add(c[0],'s-'+k)); }
C.lessons.forEach(l=>add(l.intro,'intro-'+l.lvl));
const arr=[...phrases.values()]; let chars=0; arr.forEach(p=>chars+=p.text.length);
fs.writeFileSync('voice/phrases.json',JSON.stringify(arr,null,0));
console.log('lessons',C.lessons.length,'phrases',arr.length,'chars',chars,'est min',(chars/14/60).toFixed(1));
const missing=C.lessons.filter(l=>!S[l.guided.script]).map(l=>l.id+':'+l.guided.script); console.log('missing scripts',missing);
