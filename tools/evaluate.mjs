// Node.js >= 22.18. Offline comparator, no system API used.
import fs from 'node:fs'
import assert from 'node:assert/strict'
import {fileURLToPath} from 'node:url'
import {policies, Summary, header, local, extra} from '../reference/Bench.ts'
process.chdir(fileURLToPath(new URL('../',import.meta.url)))
for(const p of [...policies,...extra]){
  assert.ok(Buffer.byteLength(p.regex)<=512&&Buffer.byteLength(p.sensitiveLabel)<=30)
  assert.ok(p.keywords.length<=50&&p.keywords.every(k=>Buffer.byteLength(k)<=30))
}
const duplicate=new Summary()
duplicate.record({id:'d',entities:[{type:'phone',text:'1'},{type:'phone',text:'1'}]},[{sensitiveLabel:'phone',matchContent:'1',matchNumber:3}])
assert.deepEqual([duplicate.total.tp,duplicate.total.fp,duplicate.total.fn],[2,1,0])
const all=new Summary(), ids=new Set()
const csv=[header()],results={}
function stats(s){return {n:s.n,labels:Object.fromEntries(policies.map((p,i)=>[p.sensitiveLabel,s.scores[i]])),micro:s.total,bank_alert:s.bank,bank_guarded:s.guarded}}
for(const [name,suffix,n] of [['formal','',5000],['chat','_chat',3000]]){
  const data=fs.readFileSync('reference/data/pii_bench_zh'+suffix+'.jsonl','utf8').trim().split('\n').map(s=>JSON.parse(s))
  const sub=new Summary()
  assert.equal(data.length,n)
  for(const d of data) {
    assert(!ids.has(d.id));ids.add(d.id)
    for(const e of d.entities)assert.equal([...d.text].slice(e.start,e.end).join(''),e.text)
    const hits=local(d.text,policies)
    csv.push(sub.record(d,hits)+','+name+',node_regex,')
    all.record(d,hits)
  }
  results[name]=stats(sub)
  console.log(name,sub.describe())
}
assert.equal(all.total.tp+all.total.fn,23206)
results.combined=stats(all)
console.log('combined',all.describe())
fs.mkdirSync('results',{recursive:true})
fs.writeFileSync('results/node_summary.json',JSON.stringify(results,null,2)+'\n')
fs.writeFileSync('results/node_rows.csv',csv.join('\n')+'\n')
const controls=['我的银行卡号是 4242424242424242','订单号 4242424242424242','身份证号 420106198210098260','门锁密码是 386219','门锁密码'+'测'.repeat(24)+'386219','医生说我没有糖尿病']
const details=controls.map(text=>({text,corpus:local(text,policies),manual:local(text,extra)}))
assert.equal(details[1].corpus[0].sensitiveLabel,'bank_card')
assert.equal(details[3].manual[0].matchContent,'386219')
assert.equal(details[4].manual.length,0)
assert.equal(details[5].manual[0].matchContent,'糖尿病')
fs.writeFileSync('results/node_controls.json',JSON.stringify(details,null,2)+'\n')
