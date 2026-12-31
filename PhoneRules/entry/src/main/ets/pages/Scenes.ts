import { Policy, zh, english, title, conditionsZh } from './Rules'
import { Span } from './Engine'

export interface Scene { name:string; body:string; source:string }
const exampleSource='人工编写 · 虚构情景，不计入评测'
export const scenes:Scene[]=[
  {name:'报销到账',body:'财务刚回我，上周出差的报销款已入账 1,286.40 元。电子回单我转到 lin.qiao@example.org 了，你看下附件。',source:exampleSource},
  {name:'改收款卡',body:'这笔退款我想换张卡收。工单号是 RF-283641，新银行卡号是 6011 0009 9013 9424，麻烦帮我核对一下。',source:'人工编写 · 卡号取自 Stripe 公开测试卡，非客户账户'},
  {name:'门诊复查',body:'下午的会我请半天假。上周医生确诊我有过敏性鼻炎，这两天又开始咳嗽，明早想再去趟门诊。',source:exampleSource},
  {name:'快递改址',body:'师傅，刚才收货地址填成公司了，能改送到临江市云栖路76号3栋1202室吗？到了放门口就行。',source:exampleSource},
  {name:'临时门码',body:'我还在地铁上，你先进去等我。门锁密码是 731864，今晚十点前都能用，走的时候把门带上。',source:exampleSource},
  {name:'订单查询',body:'麻烦查下订单号 5187063928406173，昨天显示已签收，前台和快递柜都找过了，还是没看到包裹。',source:'人工编写 · 普通订单，检查是否被误判成银行卡'},
  {name:'英文短信',body:'New sign-in from a tablet at 18:42. Your verification code is 583194. It expires in five minutes. Do not share this code.',source:exampleSource},
  {name:'英文复诊',body:'Could we move my follow-up to Thursday? I was diagnosed with asthma last month and I am still experiencing shortness of breath.',source:exampleSource},
  {name:'工资邮件',body:'HR confirmed that my monthly pay is SGD 6,850. Could you send me the revised offer before I sign it on Friday?',source:exampleSource},
  {name:'检验报告',body:'刚拿到体检报告，空腹血糖 6.8 mmol/L。下周二早上要去复查，咱们约下午见吧。',source:exampleSource},
  {name:'中英混合',body:'刚收到两条通知，帮我核对一下。Your card was charged SGD 38.50 at 16:20. 另一条说退款已入账 126.80 元。',source:exampleSource},
  {name:'病情否定',body:'复查结果出来了，医生说我没有糖尿病。下次体检还按原计划约就好。',source:'人工编写 · 否定句，用来观察误报'}
]
export const groupNames:string[]=['身份与位置','金融','医疗健康','账号凭证']
const categoryIds:string[][]=[
  ['address','email','id_number','passport','phone','birth','location'],
  ['bank_card','account','transaction','salary','assets','debt'],
  ['condition','medication','lab','symptom','mental','disability','treatment'],
  ['password','otp','pin','payment','verify','token']
]
export function category(group:number):string[]{return categoryIds[group]}
export function listGroup(group:number):string{
  return category(group).map((id:string)=>title(id)).join('、')
}
export function caption(id:string):string{
  return title(id)+(english.some((p:Policy)=>p.sensitiveLabel===id)?'  ·  中文 / EN':'  ·  中文')
}
export function describe(id:string):string{
  let s=''
  if(id==='condition')s='中文病名词表含 '+conditionsZh.split('|').length+' 项，需结合上下文。不能覆盖所有疾病。\n\n'
  for(const p of zh.concat(english)){
    if(p.sensitiveLabel!==id)continue
    const lang=zh.includes(p)?'中文':'English'
    s+=lang+'   /   '+(p.keywords.length?'关键词附近匹配':'全文匹配')+'\n'
    if(p.keywords.length)s+='关键词  '+p.keywords.join('、')+'\n'
    s+=id==='condition'&&lang==='中文'?'病名  '+p.regex.split('|').join('、'):'正则  '+p.regex
    s+='\n\n'
  }
  return s.trim()
}
export function counts(hits:Span[]):string{
  const keys:string[]=[]
  const totals:number[]=[]
  for(const h of hits){
    const i=keys.indexOf(h.id)
    if(i===-1){keys.push(h.id);totals.push(1)}
    else totals[i]++
  }
  return keys.map((k:string,i:number)=>title(k)+' × '+totals[i]).join('    ')
}
