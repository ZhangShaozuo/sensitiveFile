import { Sample, Entity, title } from './Rules'
import { Span } from './Engine'

export function pct(x:number,n:number):string{return n>0?(100*x/n).toFixed(2)+'%':'不可评估'}
export class Count {
  tp:number=0
  fp:number=0
  fn:number=0
  neg:number=0
  alarm:number=0
  add(c:Count):void{
    this.tp+=c.tp;this.fp+=c.fp;this.fn+=c.fn;this.neg+=c.neg;this.alarm+=c.alarm
  }
  fpr():string{return pct(this.alarm,this.neg)+' ('+this.alarm+'/'+this.neg+')'}
  prf():string{
    return pct(this.tp,this.tp+this.fp)+' / '+pct(this.tp,this.tp+this.fn)+' / '+pct(2*this.tp,2*this.tp+this.fp+this.fn)
  }
}
export function quantile(sorted:number[],q:number):number{
  return sorted.length===0?0:sorted[Math.max(0,Math.ceil(q*sorted.length)-1)]
}
export interface GateRow { id:string; label:string; text:string }
export class Summary {
  gateLabels:string[]=['CLEAN','HEALTH','SECRET','PII']
  totals:number[]=[0,0,0,0]
  flagged:number[]=[0,0,0,0]
  gate:boolean=false
  recordGate(d:GateRow,hits:Span[],ms:number,mode:number,strict:boolean):string{
    const j=this.gateLabels.indexOf(d.label)
    if(j<0)throw new Error('Invalid gate label')
    this.gate=true
    this.totals[j]++
    const alarm=hits.length>0
    if(alarm)this.flagged[j]++
    if(j===0){this.docs.neg++;if(alarm){this.docs.alarm++;this.docs.fp++}}
    else if(alarm)this.docs.tp++
    else this.docs.fn++
    this.elapsed+=ms
    this.times.push(ms)
    return [d.id.replace(/[^a-zA-Z0-9_-]/g,'_'),'gate',String(mode),strict?'1':'0',ms.toFixed(6),d.label,alarm?'1':'0'].join(',')
  }

  labels:string[]
  counts:Count[]=[]
  total:Count=new Count()
  docs:Count=new Count()
  times:number[]=[]
  elapsed:number=0
  ignored:number=0
  constructor(scope:string[]){
    this.labels=scope.slice()
    for(let i=0;i<scope.length;i++)this.counts.push(new Count())
  }
  header():string{
    let s='id,source,mode,strict,elapsed_ms,gold_any,pred_any,unscored_hits'
    for(const k of this.labels)s+=','+k+'_tp,'+k+'_fp,'+k+'_fn,'+k+'_negative,'+k+'_false_alarm'
    return s
  }
  record(d:Sample,hits:Span[],ms:number,src:string,mode:number,strict:boolean):string{
    if(this.labels.length===0)throw new Error('没有可评分的标签')
    const left=d.entities.filter((e:Entity)=>this.labels.includes(e.type))
    const pred=hits.filter((h:Span)=>this.labels.includes(h.id))
    const skipped=hits.length-pred.length
    const gold=left.length>0, alarm=pred.length>0
    const changes:Count[]=[]
    for(const k of this.labels){
      const c=new Count()
      if(!left.some((e:Entity)=>e.type===k)){
        c.neg=1
        if(pred.some((h:Span)=>h.id===k))c.alarm=1
      }
      changes.push(c)
    }
    // One-to-one matching by exact label and string, as with PC MatchResult.
    for(const h of pred){
      const at=this.labels.indexOf(h.id),v=d.text.slice(h.start,h.end)
      const i=left.findIndex((e:Entity)=>e.type===h.id&&e.text===v)
      if(i>=0){changes[at].tp++;left.splice(i,1)}else changes[at].fp++
    }
    for(const e of left)changes[this.labels.indexOf(e.type)].fn++
    if(!gold){this.docs.neg++;if(alarm)this.docs.alarm++}
    if(gold&&alarm)this.docs.tp++
    if(gold&&!alarm)this.docs.fn++
    if(!gold&&alarm)this.docs.fp++
    const fields:string[]=[d.id.replace(/[^a-zA-Z0-9_]/g,'_'),src,String(mode),strict?'1':'0',ms.toFixed(6),gold?'1':'0',alarm?'1':'0',String(skipped)]
    for(let i=0;i<changes.length;i++){
      const c=changes[i]
      this.counts[i].add(c);this.total.add(c)
      fields.push(String(c.tp),String(c.fp),String(c.fn),String(c.neg),String(c.alarm))
    }
    this.ignored+=skipped
    this.elapsed+=ms
    this.times.push(ms)
    return fields.join(',')
  }
  metrics():string{
    const n=this.times.length
    if(!n)return '暂无样本'
    const ordered=this.times.slice().sort((a:number,b:number)=>a-b)
    const rate=this.elapsed>0?(1000*n/this.elapsed).toFixed(1):'—'
    const speed='均值 '+(this.elapsed/n).toFixed(3)+' ms   ·   P50 '+quantile(ordered,0.5).toFixed(3)+' ms\nP95 '+quantile(ordered,0.95).toFixed(3)+' ms   ·   P99 '+quantile(ordered,0.99).toFixed(3)+' ms\n扫描 '+rate+' 条/秒   ·   累计 '+this.elapsed.toFixed(1)+' ms'
    if(this.gate)return speed+'\nCLEAN 文本误报率 '+this.docs.fpr()+'\n整句精确率 / 召回率 / F1\n'+this.docs.prf()
    return speed+'\n范围内文本误报率 '+this.docs.fpr()+'\n类别误报率（微平均） '+this.total.fpr()+'\n实体精确率 / 召回率 / F1\n'+this.total.prf()+'\n未计分命中 '+this.ignored+' 个'
  }
  breakdown():string{
    const list:string[]=[]
    if(this.gate){
      for(let j=0;j<this.gateLabels.length;j++)list.push(this.gateLabels[j]+'  任意命中 '+this.flagged[j]+'/'+this.totals[j]+'  '+pct(this.flagged[j],this.totals[j]))
      return list.join('\n')+'\n命中即报警，不要求定位到具体实体。'
    }
    for(let i=0;i<this.labels.length;i++){
      const c=this.counts[i]
      list.push(title(this.labels[i])+'  ·  误报率 '+c.fpr()+'\nTP '+c.tp+'   FP '+c.fp+'   FN '+c.fn+'\n'+c.prf())
    }
    return list.join('\n\n')
  }
}
