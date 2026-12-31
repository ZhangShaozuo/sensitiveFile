// Runs controller methods only, not ArkUI rendering or a HarmonyOS SDK build.
import { stripTypeScriptTypes } from 'node:module'
import { readFileSync } from 'node:fs'
import { runInNewContext } from 'node:vm'
import assert from 'node:assert/strict'
const root=new URL('../entry/src/main/',import.meta.url)
const read=p=>readFileSync(new URL(p,root),'utf8')
const core=['Rules','Engine','Bench','Scenes'].map(f=>read('ets/pages/'+f+'.ts')).join('\n')
const ui=read('ets/pages/Index.ets').split('  @Builder')[0].replace('@Entry','').replace('@Component','').replace('struct Index','class Index').replaceAll('@State ','')+'}\n'
const src=stripTypeScriptTypes((core+'\n'+ui).replace(/^import .*$/gm,'').replaceAll('export ',''))
const mock={now:()=>performance.now(),setTimeout,
  util:{TextDecoder:{create:()=>({decodeToString:b=>b})}},
  systemDateTime:{TimeType:{STARTUP:1},getUptime:()=>performance.now()*1e6},
  ctx:{resourceManager:{getRawFileContent:async f=>read('resources/rawfile/'+f)}}}
const index=runInNewContext(src+';new Index()', mock)
index.ctx=()=>mock.ctx
const events=[]
index.getUIContext=()=>({getPromptAction:()=>({showToast:t=>events.push(t.message)})})
index.showMask()
assert(index.summaryText.includes('先点击检测'))
const expected=[['transaction','email'],['bank_card'],['condition','symptom'],['address'],['password'],[],['verify'],['condition','symptom'],['salary'],['lab'],['transaction','transaction'],[]]
for(const [n,labels] of expected.entries()){
  index.loadExample(n)
  assert.equal(index.detected,false)
  const original=index.input
  index.probe()
  assert.equal(index.input,original)
  assert(index.detected)
  assert.equal(index.previewText,'')
  assert.equal(index.matches.map(h=>h.id).join(','),labels.join(','),String(n))
  const s=index.summaryText
  assert(s.includes('ms'))
  index.edited(original) // simulated controlled value echo
  assert.equal(index.summaryText,s)
  index.showMask()
  for(const h of index.matches){
    const fragment=original.slice(h.start,h.end)
    assert(!index.previewText.includes(fragment))
    assert(!index.hitText.includes(fragment))
  }
  if(!labels.length)assert(index.previewText.includes('隐藏原文'))
  index.showMask()
  assert.equal(index.previewText,'')
  index.probe()
  assert.notEqual(index.summaryText,s)
  index.showMask()
  index.edited(original+'!')
  assert(!index.detected&&!index.hitText&&!index.previewText)
}
assert(events.some(e=>e.includes('检测完成')))
index.edited('  ')
index.probe()
assert(index.summaryText.includes('输入文本'))
index.loadExample(1)
index.probe()
index.showMask()
assert(index.previewText.includes('RF-283641'))
index.setStrict(false)
assert(!index.detected&&!index.previewText)
index.setStrict(true)
await index.loadChat()
const first=JSON.parse(read('resources/rawfile/pii_bench_zh_chat.jsonl').split('\n')[0])
assert.equal(index.input,first.text)
assert(index.source.includes(first.id))
index.probe()
assert(index.hitText.includes('手机号'))
await index.loadChat()
assert.notEqual(index.input,first.text)
assert(!index.detected)
index.getUIContext=()=>{throw new Error('No prompt available')}
index.probe()
assert(index.detected)
console.log('12 scenes, editor echo, empty state, invalidation, preview and live sample loading passed.')
index.switchMode(0)
await index.run('smoke')
assert.equal(index.rows.length,41)
assert.equal(index.progress,100)
assert(index.status.includes('完成'))
index.commonOnly=true
await index.run('all')
assert(index.metrics.includes('1979/34478'))
assert.equal(index.rows.length,8001)
index.switchMode(1)
assert(!index.ready)
await index.run('zh')
assert.equal(index.rows.length,53)
assert(index.metrics.includes('0/26'))
index.switchMode(2)
await index.run('gate')
assert.equal(index.rows.length,207)
assert(index.metrics.includes('0/95'))
assert(index.perClass.includes('6/37'))
assert(index.rows.every(r=>r.split(',').length===7))
index.strict=false
await index.run('gate')
assert(index.metrics.includes('4/95'))
index.switchMode(3)
await index.run('en')
assert.equal(index.rows.length,39)
assert(index.rows.every(r=>r.split(',').length===index.rows[0].split(',').length))
const partial=index.run('all')
setTimeout(()=>{index.stopped=true},1)
await partial
assert(index.progress>0&&index.progress<100)
assert(index.status.includes('已停止'))
console.log('Controller checks passed with mocked SDK I/O and clock. ArkUI rendering and device build not tested.')
