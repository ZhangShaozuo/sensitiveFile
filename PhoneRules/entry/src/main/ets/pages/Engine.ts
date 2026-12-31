import { Policy, title } from './Rules'

export interface Span { id:string; start:number; end:number }
export interface Match { sensitiveLabel:string; matchContent:string; matchNumber:number }
interface Window { left:number; right:number; at:number; after:number; key:string }
interface Compiled { policy:Policy; re:RegExp }
function width(n:number):number {return n<128?1:n<2048?2:n<65536?3:4}
function cp(s:string,i:number):number {return s.codePointAt(i) || 0}
export function bytes(s:string):number {
  let count=0
  for(let i=0;i<s.length;i++){const v=cp(s,i);count+=width(v);if(v>65535)i++}
  return count
}
// Take only complete Unicode code points on either side of the entire key.
// Offsets in Span are UTF-16 indices, suitable for ArkTS slice().
function around(s:string,k:string,i:number):Window{
  let a=i,b=i+k.length,n=0
  while(a>0){
    let u=a-1
    if(u>0&&cp(s,u-1)>65535)u--
    n+=width(cp(s,u))
    if(n>50)break
    a=u
  }
  n=0
  while(b<s.length){
    const c=cp(s,b)
    n+=width(c)
    if(n>50)break
    b+=c>65535?2:1
  }
  return {left:a,right:b,at:i,after:i+k.length,key:k}
}
function test(pattern:string,s:string):boolean{return new RegExp(pattern).test(s)}
function validDate(y:number,m:number,d:number):boolean{
  const x=new Date(Date.UTC(y,m-1,d))
  return x.getUTCFullYear()===y&&x.getUTCMonth()+1===m&&x.getUTCDate()===d
}
function idOK(v:string):boolean{
  const weights=[7,9,10,5,8,4,2,1,6,3,7,9,10,5,8,4,2]
  let sum=0
  for(let i=0;i<17;i++)sum+=Number(v.charAt(i))*weights[i]
  return '10X98765432'.charAt(sum%11)===v.charAt(17).toUpperCase()&&validDate(Number(v.slice(6,10)),Number(v.slice(10,12)),Number(v.slice(12,14)))
}
function cardOK(v:string):boolean{
  const digits=v.replace(/[ -]/g,'')
  let sum=0
  for(let i=0;i<digits.length;i++){
    let val=Number(digits.charAt(i))
    if((digits.length-i)%2===0){val*=2;if(val>9)val-=9}
    sum+=val
  }
  return sum%10===0
}
const finance=['transaction','salary','assets','debt']
const clinical=['condition','symptom','mental','lab','medication','disability','treatment']
const secrets=['password','token','payment','pin','otp','verify']
function accept(text:string,h:Span,w:Window):boolean{
  const a=h.start,b=h.end,id=h.id,v=text.slice(a,b)
  const left=text.charAt(a-1),right=text.charAt(b)
  if(w.key.length>0){
    if(test('^[A-Za-z]',w.key)&&test('[A-Za-z0-9_]',text.charAt(w.at-1)))return false
    if(test('[A-Za-z]$',w.key)&&test('[A-Za-z_]',text.charAt(w.after)))return false
    const gap=b<=w.at?text.slice(b,w.at):a>=w.after?text.slice(w.after,a):''
    if(test('[。！？；;?!\\n\\r]|\\.\\s',gap)||test('[0-9]',gap))return false
    if(secrets.includes(id)){
      // Only accept explicitly supplied values. More specific labels win.
      if(a<w.after||!test('^[\\s:：=\\x22\\x27#-]*(?:(?:is|为|是|为您提供|为您生成|是您本次的|为您发送的|code|Bearer)\\s*[:：=\\x22\\x27-]*\\s*){0,2}$',gap))return false
      if(test('[A-Za-z0-9_]',right))return false
      if((id==='password'||id==='pin')&&test('(?:支付|付款|交易|取款|一次性|动态|payment |transaction |one.time )$',text.slice(Math.max(0,w.at-15),w.at).toLowerCase()))return false
      if(id==='verify'&&!test('[0-9]',v))return false
      if((id==='token'||id==='password')&&test('[/+=_~-]',right))return false
      if(test('^(?:example|password|placeholder|undefined|redacted|changeme|your_password|your_token_here|x+|\\*+)$',v.toLowerCase()))return false
    }
    if(clinical.includes(id)){
      const snippet=text.slice(Math.max(0,Math.min(a,w.at)-14),Math.max(b,w.after)).toLowerCase().split(/[。！？；;，,\n]/)
      const clause=snippet[snippet.length-1]
      if(test('没有|否认|未患|未确诊|排除|无明显|并非|预防|科普|如果|假如|家族史|无症状|无病史|\\b(no|not|never|denies|without|prevent|prevention|if|avoid|denied|family history)\\b',clause))return false
      if(test('^[A-Za-z]',v)&&test('[A-Za-z]',left))return false
      if(test('[A-Za-z]$',v)&&test('[A-Za-z]',right))return false
    }
    if(finance.includes(id)){
      if(!test('[$￥¥£€元万亿]|USD|CNY|SGD|GBP|EUR|RMB|dollars',v))return false
      if(test('订单号|编号|单号|验证码|order id|reference',gap.toLowerCase()))return false
    }
  }
  if(test('^[0-9]',v)&&test('[0-9]',left))return false
  if(test('[0-9]$',v)&&test('[0-9]',right))return false
  if(['bank_card','phone','passport','account','id_number','email'].includes(id)&&test('[a-zA-Z0-9_]',left+right))return false
  if(id==='bank_card')return cardOK(v)&&!test('^[ -][0-9]',text.slice(b,b+2))
  if(id==='id_number')return idOK(v)
  if(id==='birth'){
    const f=v.split(/[年/月.-]|日/)
    return validDate(Number(f[0]),Number(f[1]),Number(f[2]))
  }
  if(id==='location'){
    const pair=v.split(/[,，]/)
    return Math.abs(Number(pair[0]))<=90&&Math.abs(Number(pair[1]))<=180
  }
  return true
}
export class Engine {
  private list:Compiled[]=[]
  private strict:boolean
  constructor(rules:Policy[],strict:boolean=false){
    this.strict=strict
    for(const p of rules){
      if(!p.sensitiveLabel||bytes(p.sensitiveLabel)>30||p.keywords.length>50||bytes(p.regex)>512||
        p.keywords.some((k:string)=>!k||bytes(k)>30)||(!p.regex&&!p.keywords.length))throw new Error('Policy 参数超限 '+p.sensitiveLabel)
      this.list.push({policy:p,re:new RegExp(p.regex,'g')})
    }
  }
  scan(text:string):Span[]{
    const hits:Span[]=[]
    const seen=new Set<string>()
    for(const c of this.list){
      const p=c.policy
      const windows:Window[]=[]
      if(p.keywords.length===0)windows.push({left:0,right:text.length,at:0,after:0,key:''})
      for(const key of p.keywords){
        let i=text.indexOf(key)
        while(i>=0){
          windows.push(around(text,key,i))
          i=text.indexOf(key,i+1)
        }
      }
      // A combined rule with no key never invokes RegExp.exec.
      for(const w of windows){
        if(!p.regex){
          this.add(text,{id:p.sensitiveLabel,start:w.at,end:w.after},w,seen,hits)
          continue
        }
        const region=text.slice(w.left,w.right)
        const re=c.re
        re.lastIndex=0
        let m=re.exec(region)
        while(m!==null){
          if(!m[0].length){re.lastIndex++;m=re.exec(region);continue}
          const v=this.strict?m[0].trim():m[0]
          const a=w.left+m.index+m[0].indexOf(v)
          if(v.length)this.add(text,{id:p.sensitiveLabel,start:a,end:a+v.length},w,seen,hits)
          m=re.exec(region)
        }
      }
    }
    return hits.sort((a:Span,b:Span)=>a.start-b.start||b.end-a.end)
  }
  private add(s:string,h:Span,w:Window,seen:Set<string>,hits:Span[]):void{
    // Generic Chinese field syntax: exclude the introducer in e.g. 地址是…路8号.
    // Do not search outside the window or modify PC-shaped matching in basic mode.
    if(this.strict&&h.id==='address'&&h.start<=w.at&&w.after<h.end){
      h.start=w.after
      if('是为在'.includes(s.charAt(h.start)))h.start++
      if(h.end-h.start<5)return
    }
    const k=h.id+'/'+h.start+'/'+h.end
    if(seen.has(k)||(this.strict&&!accept(s,h,w)))return
    seen.add(k)
    hits.push(h)
  }
}
// Convert positions to a PC-shaped result without discarding occurrence counts.
export function aggregate(text:string,hits:Span[]):Match[]{
  const out:Match[]=[]
  for(const h of hits){
    const v=text.slice(h.start,h.end)
    const m=out.find((x:Match)=>x.sensitiveLabel===h.id&&x.matchContent===v)
    if(m)m.matchNumber++
    else out.push({sensitiveLabel:h.id,matchContent:v,matchNumber:1})
  }
  return out
}
export function mask(text:string,hits:Span[]):string{
  // Use only on synthetic inputs. A miss would otherwise echo potentially private text.
  if(hits.length===0)return '未命中，已隐藏原文'
  const ordered=hits.slice().sort((a:Span,b:Span)=>a.start-b.start||b.end-a.end)
  let out='',end=0
  for(const h of ordered){
    if(h.start>=end)out+=text.slice(end,h.start)+'〔••••〕'
    end=Math.max(end,h.end)
    if(secrets.includes(h.id))while(end<text.length&&test('[A-Za-z0-9_./+=~-]',text.charAt(end)))end++
  }
  // Suppress adjacent alphanumeric tails at a truncated byte window and
  // any unrecognised long ASCII digit / token runs in the *preview only*.
  return (out+text.slice(end)).replace(/[A-Za-z0-9_./+=~-]{12,}|[0-9]{4,}/g,'〔••••〕')

}
export function preview(text:string,hits:Span[]):string{
  const labels:string[]=[]
  for(const x of aggregate(text,hits))labels.push(title(x.sensitiveLabel)+' ×'+x.matchNumber)
  return (labels.length?labels.join('  ')+'\n':'')+mask(text,hits)
}
