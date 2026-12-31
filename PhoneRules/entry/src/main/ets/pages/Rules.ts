export interface Entity { type: string; text: string; start: number; end: number }
export interface Sample { id: string; text: string; entities: Entity[] }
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

// These policies are independent of corpus annotations. Stable IDs are used in CSVs.
function rule(id:string, keys:string, re:string):Policy {
  return { sensitiveLabel:id, keywords:keys===''?[]:keys.split('|'), regex:re }
}
function en(id:string, keys:string, re:string):Policy {
  const words:string[]=[]
  for(const k of keys.split('|')){
    const title=k.split(' ').map((w:string)=>w.charAt(0).toUpperCase()+w.slice(1)).join(' ')
    for(const w of [k,k.toUpperCase(),k.charAt(0).toUpperCase()+k.slice(1),title]){
      if(!words.includes(w)) words.push(w)
    }
  }
  return {sensitiveLabel:id,keywords:words,regex:re}
}
const card='[3-6](?:[ -]?[0-9]){15}(?:[ -]?[0-9]{3})?'
const account='[0-9]{8,23}|[A-Z]{2}[0-9]{2}[A-Z0-9]{11,30}'
const amount='(?:USD|SGD|CNY|GBP|EUR|RMB|S[$]|[$¥￥£€])? *[0-9]{1,12}(?:,[0-9]{3})*(?:[.][0-9]{1,2})? *(?:万元|亿元|美元|元|万|USD|SGD|CNY|GBP|EUR|dollars)?'
// Longer alternatives first, so a compound diagnosis stays intact.
export const conditionsZh='慢性阻塞性肺疾病|慢性支气管炎|类风湿关节炎|甲减|过敏性鼻炎|急性阑尾炎|急性胃肠炎|支气管哮喘|反流性食管炎|慢性肾病|慢性胃炎|妊娠糖尿病|2型糖尿病|1型糖尿病|糖尿病|高血压|高血脂|冠心病|心脏病|心律失常|脑卒中|脑梗死|脂肪肝|胆结石|肾结石|痛风|胃溃疡|胃炎|哮喘|肾衰竭|乙肝|肺炎|结核病|白血病|乳腺癌|肺癌|癌症|艾滋病|癫痫|甲亢|新冠|贫血|湿疹|偏头痛|椎间盘突出'
const lab='(?:HbA1c|HBA1C|LDL|HDL|ALT|AST|血糖|血压|血红蛋白|glucose|Glucose|BP|血脂)?[ :：=为]*[0-9]{1,3}(?:[.][0-9]{1,2})?(?:/[0-9]{2,3})? *(?:mmol/L|mg/dL|mmHg|g/L|U/L|%|％)|阳性|阴性|positive|negative'
const secret='[a-zA-Z0-9!@#$%^&*()_+/.,?~;|{}<>\\[\\]\\\\-]{6,128}'
const token='[a-zA-Z0-9_./+~-]{12,512}={0,2}'
const code='[0-9]{4,8}'
export const zhNames:string[]=['地址','银行卡号','邮箱','身份证号','护照号','手机号','出生日期','交易信息','当前精确位置','银行账户号码','工资','资产','债务','疾病／医疗状况','用药','医疗检查结果','症状','心理健康','残障信息','治疗历史','密码','OTP','PIN 码','支付密码','验证码','访问令牌／凭证']
export const zh:Policy[]=[
  rule('address','地址|住址|住在|寄到|送到|居住地|收件地','[一-龥]{2,32}(?:街道|路|街|巷|大道)[0-9]{1,5}号(?:[0-9]{1,4}[栋楼座])?(?:[0-9]{1,5}室)?'),
  rule('bank_card','银行卡|信用卡|储蓄卡|借记卡|卡号',card),
  rule('email','','[A-Za-z0-9_+%-]+(?:[.][A-Za-z0-9_+%-]+)*@[A-Za-z0-9-]+(?:[.][A-Za-z0-9-]+)*[.][A-Za-z]{2,24}'),
  rule('id_number','','[1-9][0-9]{5}(?:18|19|20)[0-9]{2}(?:0[1-9]|1[0-2])(?:0[1-9]|[12][0-9]|3[01])[0-9]{3}[0-9Xx]'),
  rule('passport','护照|旅行证件','[EeGg][0-9]{8}|[Ee][A-Za-z][0-9]{7}'),
  rule('phone','','1[3-9][0-9][ -]?[0-9]{4}[ -]?[0-9]{4}'),
  rule('birth','出生日期|生日|出生于|出生年月|生于','(?:19|20)[0-9]{2}[-年/.](?:0?[1-9]|1[0-2])[-月/.](?:[12][0-9]|3[01]|0?[1-9])日?'),
  rule('transaction','转账|转给|入账|消费|交易金额|扣款|汇款|支付了|付款|收款',amount),
  rule('location','当前位置|当前坐标|实时位置|我的位置|定位坐标|经纬度|我在','-?[0-9]{1,3}[.][0-9]{4,9} *[,，] *-?[0-9]{1,3}[.][0-9]{4,9}'),
  rule('account','银行账户|银行账号|存款账号|收款账号|银行帐号|对公账号|结算账号',account),
  rule('salary','工资|月薪|年薪|薪资|薪水|税后收入',amount),
  rule('assets','净资产|资产|存款余额|存款|账户余额|可用余额|持仓市值',amount),
  rule('debt','债务|负债|欠款|欠债|贷款余额|房贷余额|尚欠',amount),
  rule('condition','确诊|患有|诊断|病史|患上|患了|患|得了|我有|病情|查出|查出来|检查出|复查|复诊|我的|得的是|被诊断为|出院小结|检查结果|医嘱',conditionsZh),
  rule('medication','服用|用药|处方|吃药|注射|在吃|口服|使用','二甲双胍|胰岛素|阿司匹林|布洛芬|阿莫西林|氨氯地平|青霉素|舍曲林|阿托伐他汀|奥美拉唑'),
  rule('lab','检查结果|检测结果|化验结果|血糖|血压|血红蛋白|检验结果|报告显示|HbA1c|核酸',lab),
  rule('symptom','我的症状|症状|我有|我最近|感觉|出现|一直|持续|主诉|这两天|最近总是|又开始|这几天|我这周|反复出现','发热|发烧|头晕|头痛|胸闷|胸痛|乏力|呕吐|恶心|腹痛|咳嗽|气短|呼吸困难|失眠|腹泻|心悸'),
  rule('mental','确诊|患有|诊断|我有|心理状况|心理健康|正在经历|病史','抑郁症|焦虑症|焦虑障碍|双相情感障碍|精神分裂症|创伤后应激障碍|重度抑郁|强迫症|惊恐障碍'),
  rule('disability','残障|残疾|残疾证|我有|我是|患有|评定为|鉴定为','[一二三四1-4]级(?:残疾|残障)?|听力残疾|视力残疾|肢体残疾|智力残疾|听障|视障|失明|截瘫|听力障碍|视力障碍'),
  rule('treatment','治疗史|手术史|曾经|曾接受|做过|接受过|接受了|曾做过|治疗记录','化疗|放疗|透析|心脏搭桥(?:手术)?|阑尾切除术|器官移植|肾移植|康复治疗|心理治疗|手术治疗|免疫治疗'),
  rule('password','密码|口令|登录密码|门锁密码|开门密码|账号密码|登录口令',secret),
  rule('otp','动态口令|动态密码|一次性密码|一次性口令|动态码|OTP|otp',code),
  rule('pin','PIN码|PIN 码|PIN|pin码|个人识别码|取款密码','[0-9]{4,6}'),
  rule('payment','支付密码|交易密码|付款密码|支付口令','[0-9]{6}'),
  rule('verify','验证码|校验码|短信验证代码|认证码','[A-Za-z0-9]{4,8}'),
  rule('token','访问令牌|令牌|访问凭证|凭证|接口密钥|访问密钥|授权令牌|API密钥|令牌值',token)
]
export const english:Policy[]=[
  en('bank_card','card number|credit card|debit card|card no|card #|cardholder number',card),
  en('account','bank account|account number|acct no|iban|account no|bank acct',account),
  en('transaction','transferred|transfer|transaction amount|paid|payment of|charged|debited|deposited|purchase of',amount),
  en('salary','salary|monthly pay|annual income|wages|paycheck|take-home pay',amount),
  en('assets','net worth|assets|balance|savings|holdings',amount),
  en('debt','debt|outstanding loan|mortgage balance|owe|amount owed|liabilities',amount),
  en('condition','diagnosed with|diagnosis|i have|suffers from|medical history|patient has|has been diagnosed|i was treated for|my doctor confirmed|i was admitted for|i was told i have|i live with','(?:[Tt]ype [12] )?[Dd]iabetes(?: mellitus)?|[Hh]ypertension|[Aa]sthma|[Cc]ancer|[Hh]eart disease|[Pp]neumonia|[Ee]pilepsy|[Hh]epatitis B|[Cc]hronic kidney disease|HIV|COVID-19|[Aa]nemia|[Ss]troke|[Mm]igraine|[Aa]llergic rhinitis|[Kk]idney stones?|[Gg]astritis|[Gg]out|[Ee]czema|[Bb]ronchitis|[Hh]ypothyroidism|[Aa]rthritis|[Aa]ppendicitis|COPD|[Ff]atty liver|[Rr]enal failure'),
  en('medication','taking|prescribed|medication|medications|on|prescription|i take|takes','[Mm]etformin|[Ii]nsulin|[Aa]spirin|[Ii]buprofen|[Aa]moxicillin|[Ss]ertraline|[Aa]torvastatin|[Oo]meprazole|[Ll]isinopril'),
  en('lab','lab result|test result|glucose|blood pressure|hba1c|tested|cholesterol|blood test|HbA1c|bp|result',lab),
  en('symptom','symptoms|symptom|i have|i feel|i had|reports|complains of|experiencing|i am','[Ff]ever|[Hh]eadache|[Dd]izziness|[Cc]hest pain|[Ff]atigue|[Nn]ausea|[Vv]omiting|[Cc]ough|[Ss]hortness of breath|[Aa]bdominal pain|[Pp]alpitations'),
  en('mental','diagnosed with|mental health|i have|suffer from|diagnosis|history of|treated for','[Dd]epression|[Aa]nxiety(?: disorder)?|[Bb]ipolar disorder|PTSD|[Ss]chizophrenia|[Pp]anic disorder|OCD'),
  en('disability','disability|disabled|i am|i have|diagnosed with|patient has','[Hh]earing loss|[Hh]earing impairment|[Vv]isual impairment|[Vv]ision loss|[Bb]lind|[Dd]eaf|[Pp]araplegia|[Mm]obility impairment'),
  en('treatment','underwent|history of|received|previous treatment|had|treated with|completed|previously had','[Cc]hemotherapy|[Rr]adiotherapy|[Dd]ialysis|[Ss]urgery|[Aa]ppendectomy|[Pp]sychotherapy|[Kk]idney transplant|[Ii]mmunotherapy'),
  en('password','password|passphrase|passwd|pwd|passcode',secret),
  en('otp','otp|one-time password|one time password|one-time code|one time code',code),
  en('pin','pin|pin code|atm pin|personal identification number','[0-9]{4,6}'),
  en('payment','payment password|payment pin|Payment PIN|payment PIN|Transaction PIN|transaction PIN|transaction pin|transaction password|payment passcode','[0-9]{4,8}'),
  en('verify','verification code|security code|confirmation code|auth code|sms code|validation code','[A-Za-z0-9]{4,8}'),
  en('token','access token|api key|API key|API Key|api_key|api-key|bearer|access_token|auth token|credential|client_secret|token|secret key',token)
]
// Numerical identifiers remain stable for benchmark CSVs. The single-item
// workflow always uses the bilingual set. 0 is only for historical comparison.
export const modes:string[]=['旧版八类正则基线','中文规则','英文规则','中英文规则']
export function select(mode:number,bank:boolean=false):Policy[]{
  const a=mode===1?zh:mode===2?english:mode===3?zh.concat(english):policies
  return bank?a.filter((r:Policy)=>r.sensitiveLabel==='bank_card'):a
}
export function ids(rules:Policy[]):string[]{
  const out:string[]=[]
  for(const p of rules) if(!out.includes(p.sensitiveLabel))out.push(p.sensitiveLabel)
  return out
}
export function title(id:string):string{
  const i=zh.findIndex((p:Policy)=>p.sensitiveLabel===id)
  if(i>=0)return zhNames[i]
  const j=policies.findIndex((p:Policy)=>p.sensitiveLabel===id)
  if(j>=0)return names[j]
  return id
}
