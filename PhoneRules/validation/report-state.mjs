import {readFileSync} from 'node:fs'
import {runInNewContext} from 'node:vm'
import assert from 'node:assert/strict'
const html=readFileSync(new URL('./SensitiveText-Report.html',import.meta.url),'utf8')
const script=html.split('<script>')[1].split('</script>')[0]
const elements=Object.fromEntries([...html.matchAll(/id="([a-zA-Z]+)"/g)].map(a=>[a[1],{options:[],selectedIndex:0,add(x){this.options.push(x)}}]))
elements.strict.checked=true
elements.idx.value='1'
function Option(text,i){this.text=text;this.value=i}
const e=elements
await runInNewContext(script+';ready',{document:{getElementById:k=>elements[k]},performance,Option,Blob,Response,atob,DecompressionStream})
const data=['pii_bench_zh','pii_bench_zh_chat'].flatMap(name=>readFileSync(new URL('../entry/src/main/resources/rawfile/'+name+'.jsonl',import.meta.url),'utf8').trim().split('\n').map(x=>JSON.parse(x)))
assert.equal(e.sample.value,data[0].text)
for(let n=1;n<=8000;n++){e.idx.value=String(n);e.idx.oninput();assert(e.go.disabled);e.find.onclick();assert.equal(e.sample.value,data[n-1].text);assert(e.source.textContent.includes(data[n-1].id))}
assert(e.next.disabled)
e.prev.onclick();assert.equal(e.sample.value,data[7998].text)
e.idx.value='0';e.find.onclick();assert(e.go.disabled)
e.kind.selectedIndex=1;e.kind.onchange()
assert.equal(e.example.options.length,12)
for (let n=0;n<12;n++){e.example.selectedIndex=n;e.example.onchange();let original=e.sample.value;e.go.onclick();assert.equal(e.sample.value,original);assert(e.result.textContent.includes('ms'));assert(e.masked.hidden);e.show.onclick();assert(!e.masked.hidden);assert(!e.masked.textContent.includes('6011'));assert(!e.masked.textContent.includes('583194'));e.edit.onclick();assert(e.masked.hidden);e.kind.selectedIndex=1;e.kind.onchange()}
for(let i=0;i<4;i++){e.group.selectedIndex=i;e.group.onchange();assert(e.policy.textContent.length>200);if(i===2)assert(e.policy.textContent.includes('过敏性鼻炎'))}
console.log('Report 8000 lookups, 12 scenes and 4 sections passed')
