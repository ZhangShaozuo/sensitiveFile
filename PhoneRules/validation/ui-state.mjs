// Runs controller methods only, not ArkUI rendering or a HarmonyOS SDK build.
import { stripTypeScriptTypes } from 'node:module'
import { readFileSync } from 'node:fs'
import { runInNewContext } from 'node:vm'
import assert from 'node:assert/strict'
const root=new URL('../entry/src/main/',import.meta.url)
const read=p=>readFileSync(new URL(p,root),'utf8')
const core=['Rules','Engine','Bench'].map(f=>read('ets/pages/'+f+'.ts')).join('\n')
const ui=read('ets/pages/Index.ets').split('  @Builder')[0].replace('@Entry','').replace('@Component','').replace('struct Index','class Index').replaceAll('@State ','')+'}\n'
const src=stripTypeScriptTypes((core+'\n'+ui).replace(/^import .*$/gm,'').replaceAll('export ',''))
const mock={now:()=>performance.now(),setTimeout,
  util:{TextDecoder:{create:()=>({decodeToString:b=>b})}},
  systemDateTime:{TimeType:{STARTUP:1},getUptime:()=>performance.now()*1e6},
  ctx:{resourceManager:{getRawFileContent:async f=>read('resources/rawfile/'+f)}}}
const index=runInNewContext(src+';new Index()', mock)
index.ctx=()=>mock.ctx
index.probe()
assert.equal(index.input,'')
assert(!index.answer.includes('42424242'))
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
index.switchMode(4)
index.input='门锁密码 123456'
index.probe()
assert(!index.answer.includes('123456'))
console.log('Controller checks passed with mocked SDK I/O and clock. ArkUI rendering and device build not tested.')
