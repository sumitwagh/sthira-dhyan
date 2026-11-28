cd "$(dirname "$0")"
{
echo '<title>स्थिर ध्यान-ज्ञान</title>'
echo '<meta name="claude:viewport-fit-sides" content="cover">'
echo '<link rel="preconnect" href="https://fonts.googleapis.com"><link rel="preconnect" href="https://fonts.gstatic.com" crossorigin>'
echo '<link rel="stylesheet" href="https://fonts.googleapis.com/css2?family=Mukta:wght@400;500;600;700&family=Tiro+Devanagari+Marathi&family=Tiro+Devanagari+Sanskrit&display=swap">'
echo '<style>'; cat style.css; echo '</style>'
echo '<div id="app"></div><div class="toasts" id="toasts" aria-live="polite"></div>'
echo '<script>const CONTENT = {};'; cat content-mr.js i18n-mr.js i18n-extra.js i18n-extra2.js i18n-sync.js sync.js wisdom-1.js wisdom-2.js wisdom-3.js course-1.js course-2.js course-3.js course-4.js scripts.js voice-map.js
  echo ';const EN = { course:'; cat en/course.json; echo ', wisdom:'; cat en/wisdom.json; echo ', scripts:'; cat en/scripts.json; echo ', techniques:'; cat en/techniques.json; echo ', strings:'; cat en/strings.json; echo '}; STR.en = EN.strings;'
  echo '</script>'
echo '<script>'; cat app.js; echo '</script>'
} > sthira.html
node -e "
const fs=require('fs');const h=fs.readFileSync('sthira.html','utf8');
const scripts=[...h.matchAll(/<script>([\s\S]*?)<\/script>/g)].map(m=>m[1]);
scripts.forEach((s,i)=>{try{new Function(s)}catch(e){console.log('ERR',i,e.message)}});
const ctx={};const vm=require('vm');vm.createContext(ctx);vm.runInContext(scripts[0]+';this.W=WISDOM;this.S=STR;',ctx);
console.log('lessons',ctx.W.lessons.length,'size',h.length);
const used=[...fs.readFileSync('app.js','utf8').matchAll(/t\(\"([a-z0-9_]+)\"/g)].map(m=>m[1]);
const miss=[...new Set(used)].filter(k=>!(k in ctx.S.mr)); console.log('missing keys',miss);
ctx.W.lessons.forEach(l=>{['title','ref','tr','explain','modern','steps','example','benefits','challenge','quiz'].forEach(k=>{if(!l[k])console.log('MISSING',l.id,k)}); if(!ctx.W.cats[l.cat]||!ctx.W.srcs[l.src])console.log('BAD',l.id)});
"

# wrap into the deployable page
{ cat index-head.html; cat sthira.html; echo "</body></html>"; } > ../index.html
