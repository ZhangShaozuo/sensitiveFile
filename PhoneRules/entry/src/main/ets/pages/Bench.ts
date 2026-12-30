export interface Entity { type: string; text: string; start: number; end: number }
export interface Sample { id: string; text: string; entities: Entity[] }
export interface Hit { sensitiveLabel: string; matchContent: string; matchNumber: number }
export interface Policy { sensitiveLabel: string; keywords: string[]; regex: string }
export const names: string[] = ['银行卡','手机号','身份证','邮箱','护照','车牌','姓名','地址']
export const policies: Policy[] = [
  { sensitiveLabel:'bank_card', keywords:[], regex:'[3-6][0-9]{15}([0-9]{3})?' },
  { sensitiveLabel:'phone', keywords:[], regex:'1[3-9][0-9][ -]?[0-9]{4}[ -]?[0-9]{4}' },
  { sensitiveLabel:'id_number', keywords:[], regex:'[1-9][0-9]{5}(18|19|20)[0-9]{2}(0[1-9]|1[0-2])(0[1-9]|[12][0-9]|3[01])[0-9]{3}[0-9Xx]' },
  { sensitiveLabel:'email', keywords:[], regex:'[A-Za-z0-9_+.-]+@[A-Za-z0-9.-]+[.][A-Za-z]{2,}' },
  { sensitiveLabel:'passport', keywords:[], regex:'[EG][0-9]{8}' },
  { sensitiveLabel:'license_plate', keywords:[], regex:'[京津沪渝冀豫云辽黑湘皖鲁新苏浙赣鄂桂甘晋蒙陕吉闽贵粤青藏川宁琼][A-Z][A-Z0-9]{5,6}' },
  { sensitiveLabel:'person', keywords:[], regex:'[赵钱孙李周吴郑王冯陈褚卫蒋沈韩杨朱秦尤许何吕施张孔曹严华金魏陶姜谢邹喻柏水窦章云苏潘葛范彭郎鲁韦昌马苗方任袁柳鲍史唐费薛雷贺倪汤罗郝安常傅齐康伍余顾孟黄胡林高徐郭梁宋邓杜丁董萧程刘曾蔡田冉钟汪石廖贾夏白段崔姚叶黎江邱熊尹肖毛龙万谭][一-龥]{1,2}' },
  { sensitiveLabel:'address', keywords:[], regex:'(([一-龥]{2,3}(省|市|自治区))[一-龥]{2,4}市[一-龥]{1,6}(区|县)|[一-龥]{2,4})[一-龥]{1,7}(街|路|巷|道)[0-9]{1,5}号([0-9]{1,3}栋[0-9]{1,5}室)?' }
]
// Separate diagnostics only. These are NOT corpus labels.
export const extra: Policy[] = [
  { sensitiveLabel:'door_code',keywords:['门锁密码','开门密码'],regex:'[0-9]{6}' },
  { sensitiveLabel:'medical_word',keywords:['糖尿病','高血压'],regex:'' }
]
export function local(text:string, rules:Policy[]):Hit[] {
  const hits:Hit[]=[]
  for (const p of rules) {
    if (p.regex.length===0) {
      for(const k of p.keywords) {
        const n=text.split(k).length-1
        if(n>0) hits.push({sensitiveLabel:p.sensitiveLabel, matchContent:k, matchNumber:n})
      }
      continue
    }
    const re=new RegExp(p.regex,'g')
    let m=re.exec(text)
    while(m!==null) {
      let ok=p.keywords.length===0
      for(const k of p.keywords) {
        let at=text.indexOf(k)
        while(at>=0) {
          const a=Math.min(at,m.index)
          const b=Math.max(at,m.index+m[0].length)
          if(encodeURIComponent(text.slice(a,b)).replace(/%[a-fA-F0-9]{2}/g,'_').length<=50) ok=true
          at=text.indexOf(k,at+k.length)
        }
      }
      if(ok) hits.push({sensitiveLabel:p.sensitiveLabel,matchContent:m[0],matchNumber:1})
      if(m[0].length===0) break
      m=re.exec(text)
    }
  }
  return hits
}
// Compare an optional application-level guard against raw API hits.
// This check uses only the input text, never gold labels.
export function standalone(text:string, v:string):boolean {
  if(v.length===0)return false
  let at=text.indexOf(v)
  while(at>=0){
    if(!/[0-9]/.test(text.charAt(at-1))&&!/[0-9]/.test(text.charAt(at+v.length)))return true
    at=text.indexOf(v,at+1)
  }
  return false
}
export function pct(n:number,d:number):string { return d===0?'—':(100*n/d).toFixed(2)+'%' }
export class Score {
  tp:number=0
  fp:number=0
  fn:number=0
  add(s:Score):void {this.tp+=s.tp;this.fp+=s.fp;this.fn+=s.fn}
  show():string {return pct(this.tp,this.tp+this.fp)+'   '+pct(this.tp,this.tp+this.fn)+'   '+pct(2*this.tp,2*this.tp+this.fp+this.fn)}
}
export class Summary {
  scores:Score[]=[]
  total:Score=new Score()
  bank:Score=new Score()
  guarded:Score=new Score()
  n:number=0
  constructor(){for(let i=0;i<policies.length;i++) this.scores.push(new Score())}
  record(d:Sample,hits:Hit[]):string {
    const left=d.entities.slice()
    const diff:Score[]=[]
    let detected=false
    let gold=false
    for(const e of left) if(e.type==='bank_card') gold=true
    for(let i=0;i<policies.length;i++) diff.push(new Score())
    for(const h of hits){
      const t=policies.findIndex((p:Policy)=>p.sensitiveLabel===h.sensitiveLabel)
      if(t<0||!Number.isInteger(h.matchNumber)||h.matchNumber<1||h.matchNumber>10000) throw new Error('Invalid MatchResult')
      if(t===0) detected=true
      for(let k=0;k<h.matchNumber;k++){
        const j=left.findIndex((e:Entity)=>e.type===h.sensitiveLabel&&e.text===h.matchContent)
        if(j>=0){diff[t].tp++;left.splice(j,1)}else diff[t].fp++
      }
    }
    for(const e of left){
      const j=policies.findIndex((p:Policy)=>p.sensitiveLabel===e.type)
      if(j<0) throw new Error('Unknown gold label')
      diff[j].fn++
    }
    if(detected&&gold)this.bank.tp++
    if(detected&&!gold)this.bank.fp++
    if(!detected&&gold)this.bank.fn++
    const guard=hits.some((h:Hit)=>h.sensitiveLabel==='bank_card'&&standalone(d.text,h.matchContent))
    if(guard&&gold)this.guarded.tp++
    if(guard&&!gold)this.guarded.fp++
    if(!guard&&gold)this.guarded.fn++
    this.n++
    const fields:string[]=[d.id,gold?'1':'0',detected?'1':'0',guard?'1':'0']
    for(let i=0;i<diff.length;i++){
      const a=diff[i]
      this.scores[i].add(a)
      this.total.add(a)
      fields.push(String(a.tp),String(a.fp),String(a.fn))
    }
    return fields.join(',')
  }
  describe():string {
    let s='实体类型      精确率     召回率       F1\n'
    for(let i=0;i<names.length;i++)s+=names[i]+'   '+this.scores[i].show()+'\n'
    const neg=this.n-this.bank.tp-this.bank.fn
    return s+'总体微平均   '+this.total.show()+'\n银行卡提醒 · 按整条文本\n命中 '+this.bank.tp+'   漏报 '+this.bank.fn+'   误报 '+this.bank.fp+'\n召回率 '+pct(this.bank.tp,this.bank.tp+this.bank.fn)+'   误报率 '+pct(this.bank.fp,neg)+'\n额外检查数字边界后 · 应用侧\n召回率 '+pct(this.guarded.tp,this.guarded.tp+this.guarded.fn)+'   误报率 '+pct(this.guarded.fp,neg)
  }
}
export function header():string{
  let s='id,bank_gold,bank_pred,bank_guarded'
  for(const p of policies)for(const metric of ['tp','fp','fn'])s+=','+p.sensitiveLabel+'_'+metric
  return s+',source,engine,elapsed_ms'
}
