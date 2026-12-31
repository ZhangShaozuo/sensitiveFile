import { common } from '@kit.AbilityKit'
import { systemDateTime } from '@kit.BasicServicesKit'
import { util } from '@kit.ArkTS'
import { fileIo as fs, picker } from '@kit.CoreFileKit'
import { Policy, Sample, modes, policies, zh, english, ids, select, explainRules, title } from './Rules'
import { Engine, preview, bytes } from './Engine'
import { Summary, GateRow } from './Bench'

function nowMs():number{
  return systemDateTime.getUptime(systemDateTime.TimeType.STARTUP,true)/1000000
}
function pause():Promise<void>{
  return new Promise<void>((resolve:()=>void)=>{setTimeout(()=>resolve(),12)})
}
function groupName(group:string):string{
  if(group==='gate')return '英文公开集'
  if(group==='all')return '中文全量'
  if(group==='smoke')return '快速抽样'
  if(group==='chat')return '中文聊天'
  if(group==='formal')return '中文正式'
  return group==='en'?'英文自检':'中文自检'
}
@Entry
@Component
struct Index {
  @State private mode:number=0
  @State private strict:boolean=false
  @State private bank:boolean=false
  @State private commonOnly:boolean=false
  @State private input:string='订单号 4242424242424242'
  @State private answer:string=''
  @State private timer:string=''
  @State private detail:boolean=false
  @State private busy:boolean=false
  @State private running:boolean=false
  @State private status:string='请选择样本集'
  @State private progress:number=0
  @State private metrics:string=''
  @State private perClass:string=''
  @State private expand:boolean=false
  @State private wall:string=''
  @State private saved:string=''
  @State private ready:boolean=false
  private stopped:boolean=false
  private rows:string[]=[]

  private ctx():common.UIAbilityContext{return this.getUIContext().getHostContext() as common.UIAbilityContext}
  private rules():Policy[]{return select(this.mode,this.bank)}
  private clearResult():void{
    this.timer='';this.answer='';this.status='请选择样本集';this.progress=0;this.saved=''
    this.metrics='';this.perClass='';this.wall='';this.expand=false;this.rows=[];this.ready=false
  }
  private switchMode(next:number):void{
    if(this.mode===next)return
    this.mode=next;this.strict=next>=1&&next<=3;this.bank=false;this.commonOnly=false
    this.detail=false;this.clearResult()
  }
  private scope(group:string):string[]{
    let supported=ids(policies)
    if(group==='zh')supported=ids(zh)
    if(group==='en')supported=ids(english)
    if(group!=='zh'&&group!=='en'&&this.commonOnly)supported=supported.filter((k:string)=>ids(zh).includes(k))
    return ids(this.rules()).filter((k:string)=>supported.includes(k))
  }
  private labelList(group:string):string{
    const labels=group?this.scope(group):ids(this.rules())
    return labels.map((k:string)=>title(k)).join('、')
  }
  private probe():void{
    if(!this.input.trim()||this.busy)return
    try{
      const engine=new Engine(this.rules(),this.strict)
      const start=nowMs()
      const hits=engine.scan(this.input)
      const scanTime=nowMs()-start
      this.answer=preview(this.input,hits)
      this.timer='命中 '+hits.length+' 处   ·   扫描 '+scanTime.toFixed(3)+' ms   ·   '+bytes(this.input)+' B'
      this.input=''
    }catch(err){this.timer='';this.answer='扫描未完成，未显示原文'}
  }
  private update(sum:Summary,start:number,goal:number,label:string):void{
    const n=sum.times.length
    this.progress=n*100/goal
    this.status=label+'  '+n+' / '+goal
    this.metrics=sum.metrics()
    const ms=nowMs()-start
    this.wall='任务耗时 '+(ms/1000).toFixed(2)+' 秒   ·   实际 '+(ms>0?(n*1000/ms).toFixed(1):'—')+' 条/秒'
  }
  private async run(group:string):Promise<void>{
    if(this.busy)return
    const scope=this.scope(group)
    if(!scope.length)return
    const self=group==='zh'||group==='en'
    const gate=group==='gate'
    const goal=gate?206:group==='smoke'?40:group==='all'?8000:group==='formal'?5000:group==='chat'?3000:group==='zh'?52:38
    const summary=new Summary(scope)
    const label=gate?'英文公开集 · 按句':groupName(group)+' · '+scope.length+' 类'
    this.clearResult()
    this.busy=true;this.running=true;this.stopped=false
    this.rows=[gate?'id,source,mode,strict,elapsed_ms,gold_label,pred_any':summary.header()]
    this.status='准备 '+label
    const start=nowMs()
    let fail=false
    let last=start
    try{
      const engine=new Engine(this.rules(),this.strict)
      const sources=self?[group]:(group==='all'||group==='smoke'?['formal','chat']:[group])
      for(const source of sources){
        if(this.stopped)break
        const name=gate?'privacy_gate_gold.jsonl':self?'checks_'+source+'.jsonl':source==='formal'?'pii_bench_zh.jsonl':'pii_bench_zh_chat.jsonl'
        const buf=await this.ctx().resourceManager.getRawFileContent(name)
        const lines=util.TextDecoder.create('utf-8').decodeToString(buf).trim().split('\n')
        if(lines.length!==((gate||self)?goal:source==='formal'?5000:3000))throw new Error('count')
        for(let j=0;j<(group==='smoke'?20:lines.length);j++){
          if(this.stopped)break
          if(gate){
            const g=JSON.parse(lines[j]) as GateRow
            const t=nowMs()
            const hits=engine.scan(g.text)
            this.rows.push(summary.recordGate(g,hits,nowMs()-t,this.mode,this.strict))
          }else{
          const d=JSON.parse(lines[j]) as Sample
          const t=nowMs()
          const hits=engine.scan(d.text)
          const elapsed=nowMs()-t
          this.rows.push(summary.record(d,hits,elapsed,source,this.mode,this.strict))
          }
          const n=summary.times.length
          if(n===1||n%200===0||nowMs()-last>160){
            this.update(summary,start,goal,label)
            await pause()
            last=nowMs()
          }
        }
      }
    }catch(err){fail=true}
    finally{
      const n=summary.times.length
      this.update(summary,start,goal,label)
      this.status+=(fail?' · 中断，请检查资源或规则':n===goal?' · 完成':' · 已停止')
      this.perClass=n?summary.breakdown():''
      this.ready=n>0;this.busy=false;this.running=false
    }
  }
  private async save():Promise<void>{
    if(this.busy||!this.ready)return
    this.busy=true
    try{
      const opt=new picker.DocumentSaveOptions()
      opt.newFileNames=['rules_'+this.mode+'_'+Date.now()+'.csv']
      const dest=await new picker.DocumentViewPicker(this.ctx()).save(opt)
      if(!dest.length){this.saved='已取消';return}
      const fd=fs.openSync(dest[0],fs.OpenMode.WRITE_ONLY|fs.OpenMode.TRUNC)
      try {
        const csv=this.rows.join('\n')+'\n'
        if(fs.writeSync(fd.fd,csv)!==csv.length)throw new Error('write')
      } finally {fs.closeSync(fd)}
      this.saved='已导出 '+(this.rows.length-1)+' 条，不含正文或命中值'
    }catch(err){this.saved='导出未完成，请重新选择保存位置'}
    finally{this.busy=false}
  }
  @Builder
  tab(caption:string,n:number){
    Button(caption).fontSize(13).height(36).layoutWeight(1)
      .backgroundColor(this.mode===n?'#0B645B':'#EAF1F4').fontColor(this.mode===n?'#FFFFFF':'#183D53')
      .enabled(!this.busy).onClick(()=>{this.switchMode(n)})
  }
  @Builder
  sample(caption:string,value:string){
    Button(caption).fontSize(13).height(32).layoutWeight(1).backgroundColor('#E7F3F1').fontColor('#145A56')
      .enabled(!this.busy).onClick(()=>{this.input=value;this.timer='';this.answer=''})
  }
  @Builder
  batch(caption:string,g:string,valid:boolean){
    Button(caption).layoutWeight(1).fontSize(14).height(38).backgroundColor('#0B645B')
      .enabled(!this.busy&&valid).onClick(()=>{this.run(g)})
  }
  @Builder
  hint(s:string){
    Text(s).width('100%').fontSize(13).fontColor('#4A6175').lineHeight(20)
  }
  build(){
    Scroll(){
      Column({space:14}){
        Column({space:6}){
          Text('PHONE RULES    /    1.1').fontSize(12).letterSpacing(2).fontColor('#86E5D3')
          Text('敏感文本评测').fontWeight(FontWeight.Bold).fontSize(25).fontColor('#FFFFFF')
          Text('手机本地模拟  ·  UTF-8  ·  不调用系统 scanFile').fontColor('#D2EAF4').fontSize(13)
        }.alignItems(HorizontalAlign.Start).width('100%').backgroundColor('#12334C').borderRadius(18).padding(18)
        Column({space:10}){
          Text('01    选择策略').width('100%').fontWeight(FontWeight.Bold).fontSize(18)
          Row({space:6}){this.tab('默认八类',0);this.tab('原门锁 / 病名',4)}.width('100%')
          Row({space:6}){this.tab('补充中文',1);this.tab('补充英文',2);this.tab('补充中英',3)}.width('100%')
          this.hint(modes[this.mode]+'   ·   '+this.rules().length+' 条策略\n'+this.labelList(''))
          if(this.mode>0&&this.mode<4){
            Row(){
              Text('应用额外收紧边界').layoutWeight(1).fontSize(15)
              Toggle({type:ToggleType.Switch,isOn:this.strict}).enabled(!this.busy).onChange((v:boolean)=>{this.strict=v;this.clearResult()})
            }.width('100%')
            this.hint(this.strict?'启用上下文、日期、号码校验等过滤，可能漏报。':'只按关键词、正则和窗口匹配，结果可能包含误报。')
          }
          if(this.mode!==4){
            Row(){
              Text('仅银行卡').layoutWeight(1).fontSize(15)
              Toggle({type:ToggleType.Switch,isOn:this.bank}).enabled(!this.busy).onChange((v:boolean)=>{this.bank=v;this.commonOnly=false;this.clearResult()})
            }.width('100%')
          }
          Button(this.detail?'收起当前策略':'查看关键词与正则').width('100%').height(34).fontSize(14).fontColor('#134F68').backgroundColor('#E8F3F8')
            .onClick(()=>{this.detail=!this.detail})
          if(this.detail){Text(explainRules(this.rules())).width('100%').fontSize(13).lineHeight(21).wordBreak(WordBreak.BREAK_ALL)}
        }.width('100%').padding(16).borderRadius(18).backgroundColor(Color.White)
        Column({space:10}){
          Text('02    单条检测').width('100%').fontSize(18).fontWeight(FontWeight.Bold)
          this.hint('仅用虚构内容。扫描后清空输入，对命中片段及部分长串打码，漏检内容可能可见。')
          Row({space:5}){
            this.sample('银行卡','我的银行卡号是 4242424242424242')
            this.sample('订单','订单号 4242424242424242')
            this.sample('门锁','门锁密码是 386219')
          }.width('100%')
          Row({space:5}){
            this.sample('窗口外','门锁密码'+'测'.repeat(24)+'386219')
            this.sample('病名否定','医生说我没有糖尿病')
            this.sample('英文','I take aspirin. My OTP is 489312.')
          }.width('100%')
          TextArea({text:this.input,placeholder:'输入合成测试文本'}).height(82).maxLength(2000).fontSize(16).enabled(!this.busy)
            .onChange((v:string)=>{this.input=v;this.timer='';this.answer=''})
          Button('检测并预览打码').fontSize(15).width('100%').backgroundColor('#0B645B').enabled(!this.busy&&this.input.trim().length>0)
            .onClick(()=>{this.probe()})
          if(this.answer.length>0){
            this.hint(this.timer)
            Text(this.answer).width('100%').fontSize(15).lineHeight(23).padding(12).backgroundColor('#E9F6F3').borderRadius(10)
          }
        }.width('100%').padding(16).borderRadius(18).backgroundColor(Color.White)
        if(this.mode!==4){
          Column({space:11}){
            Text('03    批量评测').width('100%').fontSize(18).fontWeight(FontWeight.Bold)
            if(this.mode!==2){
              if(this.mode===0&&!this.bank){
                Row(){
                  Text('中文基准只计共有六类').fontSize(14).layoutWeight(1)
                  Toggle({type:ToggleType.Switch,isOn:this.commonOnly}).enabled(!this.busy)
                    .onChange((v:boolean)=>{this.commonOnly=v;this.clearResult()})
                }.width('100%')
              }
              this.hint('中文基准只计已标注交集\n'+this.labelList('all'))
              Row({space:8}){this.batch('快速 40','smoke',true);this.batch('全量 8,000','all',true)}.width('100%')
              Row({space:8}){this.batch('正式 5,000','formal',true);this.batch('聊天 3,000','chat',true)}.width('100%')
            }
            if((this.mode===2||this.mode===3)&&!this.bank){
              this.hint('Privacy Gate · 95 条干净文本与 111 条敏感文本。按整句是否触发评分，含本策略范围外的个人信息。')
              Row(){this.batch('英文公开集 206','gate',true)}.width('100%')
            }
            this.hint('自检含人工正反例，用于验证功能，不能代表真实效果。')
            Row({space:8}){
              this.batch('中文自检 52','zh',this.mode!==2)
              this.batch('英文自检 38','en',this.mode===2||this.mode===3)
            }.width('100%')
            Progress({value:this.progress,total:100,type:ProgressType.Linear}).width('100%').color('#0C9680')
            Text(this.status).width('100%').fontSize(14).fontColor('#254966')
            if(this.metrics.length>0){
              Text(this.metrics).width('100%').fontSize(14).lineHeight(23).padding(10).backgroundColor('#ECF5FA').borderRadius(10)
              this.hint(this.wall)
            }
            Row({space:8}){
              Button('停止').fontSize(14).layoutWeight(1).backgroundColor('#A44432').enabled(this.running).onClick(()=>{this.stopped=true})
              Button('导出逐条 CSV').fontSize(14).layoutWeight(2).backgroundColor('#255478').enabled(!this.busy&&this.ready).onClick(()=>{this.save()})
            }.width('100%')
            if(this.saved.length>0){this.hint(this.saved)}
            if(this.perClass.length>0){
              Button(this.expand?'收起明细':'展开分组指标').fontSize(13).width('100%').backgroundColor('#E7F3F1').fontColor('#145A56')
                .onClick(()=>{this.expand=!this.expand})
              if(this.expand){Text(this.perClass).fontSize(14).lineHeight(22).width('100%')}
            }
            this.hint('误报率 = 误报负例 / 全部负例。类别微平均按文本与类别组合计数。没有负例时不可评估。扫描耗时不含加载、评分和界面刷新，实际吞吐含这些开销。切换策略前请导出。')
          }.width('100%').padding(16).borderRadius(18).backgroundColor(Color.White)
        }
      }.width('100%').constraintSize({maxWidth:720}).padding({left:14,right:14,top:32,bottom:42})
    }.width('100%').height('100%').backgroundColor('#EFF4F7').align(Alignment.Top)
  }
}
