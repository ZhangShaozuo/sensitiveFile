import { common } from '@kit.AbilityKit'
import { systemDateTime, BusinessError } from '@kit.BasicServicesKit'
import { util } from '@kit.ArkTS'
import { fileIo as fs, picker } from '@kit.CoreFileKit'
import { Engine, title, detail, engine } from './Engine'
import { Summary, Sample, Hit, header, names, policies, extra, standalone } from './Bench'

function clockMs(): number {
  return systemDateTime.getUptime(systemDateTime.TimeType.STARTUP,true)/1000000
}
function explain(e:BusinessError):string {
  let why:string=''
  switch(e.code){
    case 201: why='权限校验失败。检查企业权限和签名配置。';break
    case 801: why='设备不支持该系统能力。';break
    case 19110001: why='策略参数错误，先选择仅银行卡。';break
    case 19110002: why='系统识别超时。';break
    case 19110003: why='文件路径、类型或访问权限不符合要求。';break
    case 19110004: why='系统识别服务异常。';break
  }
  return (e.code===undefined?'':String(e.code)+' ')+why+' '+e.message
}
function sleepUi():Promise<void>{
  return new Promise<void>((resolve:()=>void)=>{setTimeout(()=>resolve(),12)})
}
function desc(hits:Hit[]):string {
  const out:string[]=[]
  for(const h of hits){
    const i=policies.findIndex(p=>p.sensitiveLabel===h.sensitiveLabel)
    const label=i<0?(h.sensitiveLabel==='door_code'?'门锁密码候选':'医疗词'):names[i]
    out.push(label+'  '+h.matchContent+'  ×'+h.matchNumber)
  }
  return out.length>0?out.join('\n'):'没有匹配项'
}
@Entry
@Component
struct Index {
  private scanner:Engine=new Engine()
  private stopped:boolean=false
  private rows:string[]=[]
  @State private busy:boolean=false
  @State private canExport:boolean=false
  @State private bankOnly:boolean=false
  @State private input:string='我的银行卡号是 4242424242424242'
  @State private path:string=''
  @State private rulesShown:boolean=false
  @State private check:string='等待检查'
  @State private answer:string=''
  @State private progress:number=0
  @State private status:string='选择样本范围，所有标注只参与评分。'
  @State private stats:string=''
  @State private saveHint:string=''
  @State private example:string=''
  private ctx():common.UIAbilityContext { return this.getUIContext().getHostContext() as common.UIAbilityContext }
  private async probe(more:boolean,fromFile:boolean=false):Promise<void>{
    if(this.busy||(!fromFile&&!this.input.trim()))return
    this.busy=true
    this.answer=''
    try{
      this.check=await this.scanner.init(this.ctx())
      const ruleList=more?extra:(this.bankOnly?policies.slice(0,1):policies)
      const t=clockMs()
      const hits=fromFile?await this.scanner.existing(this.path.trim(),ruleList):await this.scanner.scan(this.input,ruleList)
      const ms=clockMs()-t
      this.answer=(fromFile?'外部 TXT':(more?'补充规则':'数据集规则'))+'   '+ms.toFixed(2)+' ms\n'+desc(hits)
      if(!fromFile&&hits.some(h=>h.sensitiveLabel==='bank_card')){
        const keep=hits.some(h=>h.sensitiveLabel==='bank_card'&&standalone(this.input,h.matchContent))
        this.answer+='\n应用追加数字边界检查 · '+(keep?'仍会提醒':'已排除嵌在更长数字中的卡号')
      }
    }catch(err){this.answer='扫描未完成 · '+explain(err as BusinessError)}
    finally{this.busy=false}
  }
  private async run(group:string):Promise<void>{
    if(this.busy)return
    this.busy=true
    this.progress=0
    this.stopped=false
    this.canExport=false
    this.saveHint=''
    this.stats=''
    this.example=''
    this.rows=[header()]
    const sum=new Summary()
    const times:number[]=[]
    const ruleList=this.bankOnly?policies.slice(0,1):policies
    const goal=group==='smoke'?40:(group==='all'?8000:(group==='formal'?5000:3000))
    let phase='正在初始化'
    const scope=(this.bankOnly?'仅银行卡':'全部八类')+' · '+group
    let fail=''
    this.status=phase
    try{
      this.check=await this.scanner.init(this.ctx())
      for(const source of ['formal','chat']){
        if(group!=='all'&&group!=='smoke'&&group!==source)continue
        if(this.stopped)break
        phase='读取 '+source
        const f=source==='formal'?'pii_bench_zh.jsonl':'pii_bench_zh_chat.jsonl'
        const buf=await this.ctx().resourceManager.getRawFileContent(f)
        const lines=util.TextDecoder.create('utf-8').decodeToString(buf).trim().split('\n')
        if(lines.length!==(source==='formal'?5000:3000))throw new Error('样本数不符')
        for(let j=0;j<(group==='smoke'?20:lines.length);j++){
          if(this.stopped)break
          phase=source+' #'+(j+1)
          const d:Sample=JSON.parse(lines[j]) as Sample
          phase=d.id
          const t=clockMs()
          const hits=await this.scanner.scan(d.text,ruleList)
          const ms=clockMs()-t
          if(this.bankOnly)d.entities=d.entities.filter(e=>e.type==='bank_card')
          const line=sum.record(d,hits)
          times.push(ms)
          this.rows.push(line+','+source+','+engine+(this.bankOnly?'_bank':'_all')+','+ms.toFixed(3))
          const a=line.split(',')
          if(this.example===''&&a[1]!==a[2]){
            this.example='首条银行卡提醒错误 · '+d.id+'\n'+d.text+'\n原始结果\n'+desc(hits)
          }
          if(sum.n===1||sum.n%25===0){
            this.progress=sum.n/goal*100
            this.status=scope+'  '+sum.n+' / '+goal
            await sleepUi()
          }
        }
      }
    }catch(err){fail=phase+' · '+explain(err as BusinessError)}
    finally{
      this.progress=sum.n/goal*100
      this.status=scope+' · '+(fail?'失败，已停止':(sum.n===goal?'完成':'手动停止'))+'  '+sum.n+' / '+goal+(fail?'\n'+fail:'')
      if(times.length>0){
        times.sort((a:number,b:number)=>a-b)
        const mean=times.reduce((a:number,b:number)=>a+b,0)/times.length
        const p95=times[Math.ceil(times.length*0.95)-1]
        let stat=sum.describe()
        if(this.bankOnly)stat=stat.split('\n').slice(0,2).join('\n')+'\n银行卡提醒'+stat.split('银行卡提醒')[1]
        this.stats=stat+'\n单条平均 '+mean.toFixed(3)+' ms  ·  P95 '+p95.toFixed(3)+' ms'
        this.canExport=true
      }
      this.busy=false
    }
  }
  private async save():Promise<void>{
    if(this.busy||!this.canExport)return
    this.busy=true
    try{
      const opt=new picker.DocumentSaveOptions()
      opt.newFileNames=['bench_'+engine+'_'+Date.now()+'.csv']
      const dest=await new picker.DocumentViewPicker(this.ctx()).save(opt)
      if(dest.length===0){this.saveHint='已取消';return}
      const fd=fs.openSync(dest[0],fs.OpenMode.WRITE_ONLY|fs.OpenMode.TRUNC)
      try {
        const csv=this.rows.join('\n')+'\n'
        if(fs.writeSync(fd.fd,csv)!==csv.length)throw new Error('写入不完整，请重新导出')
      } finally {fs.closeSync(fd)}
      this.saveHint='已导出 '+(this.rows.length-1)+' 条，不含原文。'
    }catch(err){this.saveHint=explain(err as BusinessError)}
    finally{this.busy=false}
  }
  @Builder
  choice(label:string, value:string) {
    Button(label).height(34).fontSize(14).layoutWeight(1).backgroundColor('#E3F0F0').fontColor('#105550')
      .enabled(!this.busy).onClick(()=>{this.input=value;this.answer=''})
  }
  @Builder
  batch(label:string, value:string) {
    Button(label).fontSize(14).layoutWeight(1).backgroundColor('#0A645E').enabled(!this.busy)
      .onClick(()=>{this.run(value)})
  }
  build(){
    Scroll(){
      Column({space:14}){
        Column({space:6}){
          Text('PII BENCH ZH    /    01').fontSize(12).fontColor('#92F1DA').letterSpacing(1)
          Text(title).fontSize(26).fontWeight(FontWeight.Bold).fontColor(Color.White)
          Text(detail).fontSize(14).fontColor('#D5E5F5')
          Text(this.check).fontSize(13).fontColor('#B6DEEE')
        }.width('100%').alignItems(HorizontalAlign.Start).backgroundColor('#142F49').borderRadius(18).padding(18)
        Column({space:10}){
          Row(){
            Text('单条验证').fontSize(19).fontWeight(FontWeight.Bold).layoutWeight(1)
            Text('仅银行卡').fontSize(14)
            Toggle({type:ToggleType.Switch,isOn:this.bankOnly}).enabled(!this.busy)
              .onChange((v:boolean)=>{this.bankOnly=v;this.answer=''})
          }.width('100%')
          Text('仅使用虚构内容。门锁与病名请点“补充规则”，不计入数据集。').fontColor('#536579').fontSize(13).width('100%')
          Row({space:6}){
            this.choice('卡号','我的银行卡号是 4242424242424242')
            this.choice('订单','订单号 4242424242424242')
            this.choice('门锁','门锁密码是 386219')
            this.choice('医疗','医生说我没有糖尿病')
          }.width('100%')
          Row({space:6}){
            this.choice('身份证内的数字','身份证号 420106198210098260')
            this.choice('门锁 · 超出窗口','门锁密码'+'测'.repeat(24)+'386219')
          }.width('100%')
          TextArea({text:this.input}).height(76).fontSize(16).maxLength(2000).enabled(!this.busy)
            .onChange((v:string)=>{this.input=v;this.answer=''})
          Row({space:8}){
            Button('数据集规则').layoutWeight(1).fontSize(15).backgroundColor('#0A645E').enabled(!this.busy).onClick(()=>{this.probe(false)})
            Button('补充规则').layoutWeight(1).fontSize(15).backgroundColor('#315D89').enabled(!this.busy).onClick(()=>{this.probe(true)})
          }.width('100%')
          if(engine==='system_scanFile'){
            TextInput({text:this.path,placeholder:'可选 · 已获授权的测试 TXT 物理路径'}).enabled(!this.busy).onChange((v:string)=>{this.path=v})
            Button('单独扫描此文件 · 数据集规则').fontSize(14).width('100%').backgroundColor('#315D89')
              .enabled(!this.busy&&this.path.trim().length>0).onClick(()=>{this.probe(false,true)})
          }
          if(this.answer!==''){Text(this.answer).width('100%').fontSize(15).fontColor('#183E5A').copyOption(CopyOptions.InApp)}
        }.padding(16).borderRadius(18).backgroundColor(Color.White)
        Column({space:12}){
          Row(){
            Text('批量评测').fontSize(19).fontWeight(FontWeight.Bold).layoutWeight(1)
            Text(this.rulesShown?'收起规则':'查看规则').fontSize(14).fontColor('#006960').padding(6).onClick(()=>{this.rulesShown=!this.rulesShown})
          }.width('100%')
          if(this.rulesShown){
            Text(JSON.stringify(this.bankOnly?policies.slice(0,1):policies,null,2)+'\n单条补充\n'+JSON.stringify(extra,null,2)).width('100%').fontSize(13).copyOption(CopyOptions.InApp)
          }
          Text(this.bankOnly?'只统计银行卡，其他字段不计分。':'统计八类实体，另算银行卡提醒的误报率。').fontSize(13).width('100%').fontColor('#536579')
          Row({space:8}){this.batch('快速 40','smoke');this.batch('全量 8,000','all')}.width('100%')
          Row({space:8}){this.batch('正式 5,000','formal');this.batch('聊天 3,000','chat')}.width('100%')
          Progress({value:this.progress,total:100,type:ProgressType.Linear}).width('100%').color('#10A98B')
          Text(this.status).width('100%').fontSize(14).fontColor('#385372')
          if(this.stats!==''){Text(this.stats).fontSize(14).lineHeight(23).width('100%').copyOption(CopyOptions.LocalDevice)}
          Row({space:8}){
            Button('停止').fontSize(14).layoutWeight(1).backgroundColor('#A34224').enabled(this.busy)
              .onClick(()=>{this.stopped=true})
            Button('导出逐条 CSV').layoutWeight(2).fontSize(14).backgroundColor('#315D89').enabled(!this.busy&&this.canExport)
              .onClick(()=>{this.save()})
          }.width('100%')
          if(this.saveHint!==''){Text(this.saveHint).fontSize(14).width('100%')}
          if(this.example!==''){Text(this.example).fontSize(14).lineHeight(22).padding(10).backgroundColor('#FFF4E5').width('100%')}
        }.padding(16).borderRadius(18).backgroundColor(Color.White)
        Text('原始结果按类别、原文及次数计分。耗时包含扫描准备和清理。新任务覆盖上一次结果，请先导出。').fontSize(13).fontColor('#536579')
      }.width('100%').constraintSize({maxWidth:720}).padding({left:14,right:14,top:32,bottom:42})
    }.width('100%').height('100%').backgroundColor('#EFF4F7').align(Alignment.Top)
  }
}
