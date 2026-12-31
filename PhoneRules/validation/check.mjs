// Run with Node 24. No external dependencies. No sample text is logged.
import { readFileSync, mkdtempSync, writeFileSync, rmSync } from 'node:fs'
import { tmpdir } from 'node:os'
import { join } from 'node:path'
import { pathToFileURL } from 'node:url'
import assert from 'node:assert/strict'
import { performance } from 'node:perf_hooks'
const dir=mkdtempSync(join(tmpdir(),'phonecheck-'))
const base=new URL('../entry/src/main/',import.meta.url)
const read=p=>readFileSync(new URL(p,base),'utf8')
try{
  for(const f of ['Rules','Engine','Bench']){
    // Node's native TS loader requires file extensions and erased interface imports.
    const s=read('ets/pages/'+f+'.ts').replace('{ Policy, title }','{ title }')
      .replace('{ Sample, Entity, title }','{ title }').replace("import { Span } from './Engine'",'')
      .replaceAll("'./Rules'","'./Rules.ts'")
    writeFileSync(join(dir,f+'.ts'),s)
  }
  const mod=name=>import(pathToFileURL(join(dir,name+'.ts')))
  const {select,ids,zh,english,benchmarkLabels,modes}=await mod('Rules')
  // Deliberately small fixtures for keyword-only and byte-window tests.
  const edgeCases=[{sensitiveLabel:'door_code',keywords:['门锁密码','开门密码'],regex:'[0-9]{6}'},
                {sensitiveLabel:'medical_word',keywords:['糖尿病','高血压'],regex:''}]
  const {Engine,bytes,mask,preview,aggregate}=await mod('Engine')
  const {Summary,pct,quantile}=await mod('Bench')
  assert.equal(zh.length,26);assert.equal(english.length,19)
  assert.equal(ids(zh).length,26);assert.equal(ids(english).length,19)
  for(let i=1;i<modes.length;i++)new Engine(select(i))
  assert.equal(bytes('A中😀'),8)
  const scan=(s,items=edgeCases,strict=false)=>new Engine(items,strict).scan(s)
  const key='门锁密码',v='386219'
  for(const pad of [' '.repeat(44),'💡'.repeat(11),'测'.repeat(14)+'12'.replace(/\d/g,' ')]){
    for(const s of [key+pad+v,v+pad+key])assert.equal(scan(s).length,1)
    for(const s of [key+pad+' '+v,v+' '+pad+key])assert.equal(scan(s).length,0)
  }
  assert.equal(scan('找不到关键词 '+v).length,0)
  assert.equal(scan('糖尿病和高血压').length,2)
  const overlapping=key+v+'开门密码'+v
  assert.equal(scan(overlapping).length,2)
  assert.equal(aggregate(overlapping,scan(overlapping))[0].matchNumber,2)
  assert.equal(mask('abcdefgh',[{start:1,end:4,id:'x'},{start:2,end:6,id:'y'}]),'a〔••••〕gh')
  assert.equal(mask('secret',[]).includes('secret'),false)
  assert.equal(pct(1,0),'不可评估')
  assert.equal(quantile([1,2,3,4],.95),4)
  const count=new Summary(['x'])
  const pos={id:'ok',text:'111',entities:[{type:'x',text:'111',start:0,end:3}]}
  const neg={id:'no',text:'111',entities:[]}
  const hit={id:'x',start:0,end:3}
  for(const [d,h] of [[pos,[hit,hit]],[pos,[]],[neg,[hit,hit]],[neg,[]]])count.record(d,h,1,'test',0,false)
  assert.deepEqual([count.total.tp,count.total.fp,count.total.fn,count.docs.alarm,count.docs.neg],[1,3,1,1,2])
  assert.equal(count.docs.fpr(),'50.00% (1/2)')
  assert.equal(scan('OTP: 12345678',english,true).length,1)
  assert.equal(scan('otp: 123456789',english,true).length,0)
  assert.equal(scan('生日 2025年2月29日',zh,true).length,0)
  assert.equal(scan('信用卡 4242424242424241',zh,true).length,0)
  assert.equal(scan('验证码 1234567890',zh,true).length,0)
  assert.equal(scan('支付密码是123456',zh,true).length,1)
  assert.equal(scan('I do not have asthma',english,true).length,0)
  assert.equal(scan('我没有糖尿病',zh,true).length,0)
  assert.equal(scan('诊断：糖尿病',zh,true).length,1)
  assert.equal(scan('我的OTP: 238765',select(3),true).length,1)
  assert.throws(()=>new Engine([{sensitiveLabel:'x',keywords:['测'.repeat(11)],regex:'x'}]))
  const samples=file=>read('resources/rawfile/'+file+'.jsonl').trim().split('\n').map(x=>JSON.parse(x))
  for(const [lang,rules] of [['zh',zh],['en',english]]){
    const tests=samples('checks_'+lang)
    const e=new Engine(rules,true)
    const summary=new Summary(ids(rules))
    for(const d of tests){
      const h=e.scan(d.text)
      const line=summary.record(d,h,0,lang,1,true)
      const expected=d.entities.map(x=>x.type)
      assert.deepEqual(h.map(x=>x.id),expected,d.id)
      for(const ent of d.entities){
        assert.ok(!line.includes(ent.text),d.id)
        assert.ok(h.some(x=>x.id===ent.type&&x.start===ent.start&&x.end===ent.end),d.id)
        assert.ok(!preview(d.text,h).includes(ent.text),d.id)
      }
    }
    console.log('fixtures',lang,'n',tests.length,'docs',summary.docs.fpr(),'entity P/R/F1',summary.total.prf())
  }
  assert.equal(preview('地址是南湖路33号',scan('地址是南湖路33号',zh,true)).includes('地址是〔'),true)
  assert.equal(mask('123456abc',[{start:0,end:6,id:'password'}]).includes('abc'),false)
  assert.throws(()=>select(0))
  assert.equal(scan('月薪 8500',zh,true).length,0)
  assert.equal(scan('月薪 8500 元',zh,true).length,1)
  assert.equal(scan('月薪 8500',zh,false).length,1)
  console.log('Core checks passed')
  if(process.argv.includes('--full')){
    const gates=samples('privacy_gate_gold')
    for(const strict of [false,true]){
      const engine=new Engine(english,strict),summary=new Summary(ids(english))
      for(const row of gates){
        const t=performance.now(),h=engine.scan(row.text),ms=performance.now()-t
        const record=summary.recordGate(row,h,ms,2,strict)
        assert.equal(record.split(',').length,7)
      }
      assert.deepEqual(summary.totals,[95,42,37,32])
      console.log('English Privacy Gate | Node strict',strict,summary.metrics(),summary.breakdown())
    }
    const data=samples('pii_bench_zh').concat(samples('pii_bench_zh_chat'))
    assert.equal(data.length,8000)
    const shared=benchmarkLabels
    for(const [mode,strict,scope] of [[1,false,shared],[1,true,shared],[3,true,shared]]){
      const engine=new Engine(select(mode),strict)
      const total=new Summary(scope)
      for(const d of data){
        const t=performance.now(),h=engine.scan(d.text),ms=performance.now()-t
        total.record(d,h,ms,'zh',mode,strict)
      }
      console.log('\nNode only |',modes[mode],'strict',strict,'scope',scope.length,'n',total.times.length)
      console.log(total.metrics(),'\n'+total.breakdown())
    }
  }
}finally{rmSync(dir,{recursive:true,force:true})}
