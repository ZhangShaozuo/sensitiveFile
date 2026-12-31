import { common } from '@kit.AbilityKit'
import { systemDateTime } from '@kit.BasicServicesKit'
import { util } from '@kit.ArkTS'
import { fileIo as fs, picker } from '@kit.CoreFileKit'
import { Policy, Sample, modes, policies, zh, english, ids, select, title } from './Rules'
import { Engine, Span as MatchSpan, mask, bytes } from './Engine'
import { Summary, GateRow } from './Bench'
import { scenes, groupNames, category, listGroup, caption, describe, counts } from './Scenes'

function nowMs():number{
  try{return systemDateTime.getUptime(systemDateTime.TimeType.STARTUP,true)/1000000}
  catch(err){return Date.now()}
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
  @State private page:number=0
  @State private section:number=0
  @State private expanded:string=''
  @State private more:boolean=false
  @State private input:string=scenes[0].body
  @State private source:string=scenes[0].source
  @State private summaryText:string='点「检测」查看类别和耗时'
  @State private hitText:string=''
  @State private previewText:string=''
  @State private detected:boolean=false
  @State private strict:boolean=true
  @State private loading:boolean=false
  private matches:MatchSpan[]=[]
  private scanNumber:number=0
  private chatRow:number=-1
  @State private mode:number=3
  @State private bank:boolean=false
  @State private commonOnly:boolean=false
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
  private notifyUser(message:string):void{
    try{this.getUIContext().getPromptAction().showToast({message:message,duration:1600})}
    catch(err){/* The inline status remains visible even when the toast is unavailable. */}
  }
  private invalidate(message:string):void{
    this.detected=false
    this.matches=[]
    this.previewText=''
    this.hitText=''
    this.summaryText=message
  }
  private edited(v:string):void{
    // Controlled text changes can be echoed by the editor. Keep a valid scan.
    if(v===this.input)return
    this.input=v
    this.source='手动输入'
    this.invalidate(v.trim()?'内容已修改，请重新检测':'请先输入文本或选取示例')
  }
  private loadExample(n:number):void{
    this.input=scenes[n].body
    this.source=scenes[n].source
    this.more=false
    this.invalidate('已载入「'+scenes[n].name+'」，请点检测')
  }
  private async loadChat():Promise<void>{
    if(this.loading)return
    this.loading=true
    this.invalidate('正在读取中文聊天样本…')
    try{
      const buf=await this.ctx().resourceManager.getRawFileContent('pii_bench_zh_chat.jsonl')
      const lines=util.TextDecoder.create('utf-8').decodeToString(buf).trim().split('\n')
      this.chatRow=(this.chatRow+1)%lines.length
      const item=JSON.parse(lines[this.chatRow]) as Sample
      this.input=item.text
      this.source='PII Bench ZH · 合成聊天原文 · '+item.id
      this.more=false
      this.invalidate('已载入数据集原文，请点检测')
    }catch(err){this.invalidate('读取样本失败，请检查聊天数据文件')}
    finally{this.loading=false}
  }
  private setStrict(v:boolean):void{
    if(v===this.strict)return
    this.strict=v
    this.invalidate('过滤条件已修改，请重新检测')
    this.clearResult()
  }
  private probe():void{
    if(this.loading||this.busy){this.notifyUser('当前任务尚未结束');return}
    if(!this.input.trim()){
      this.invalidate('请先输入文本或选取示例')
      this.notifyUser(this.summaryText)
      return
    }
    this.invalidate('正在检测…')
    this.scanNumber++
    let stage='准备规则'
    try{
      const engine=new Engine(select(3),this.strict)
      stage='扫描文本'
      const text=this.input
      const start=nowMs()
      const hits=engine.scan(text)
      const elapsed=Math.max(0,nowMs()-start)
      stage='统计结果'
      this.matches=hits
      this.hitText=counts(hits)
      const result=hits.length?'命中 '+hits.length+' 项':'未命中当前规则'
      this.summaryText='第 '+this.scanNumber+' 次  ·  '+result+'  ·  '+elapsed.toFixed(3)+' ms  ·  '+bytes(text)+' B'
      this.detected=true
      this.notifyUser('检测完成，'+result)
    }catch(err){
      this.invalidate('检测失败（'+stage+'），请检查规则配置并重试')
      this.notifyUser(this.summaryText)
    }
  }
  private showMask():void{
    if(!this.detected){
      this.summaryText=this.input.trim()?'请先点击检测，再预览打码':'请先输入文本或选取示例'
      this.notifyUser(this.summaryText)
      return
    }
    if(this.previewText.length>0){this.previewText='';return}
    try{
      this.previewText=mask(this.input,this.matches)
      this.notifyUser(this.matches.length?'已显示打码预览':'没有命中，预览已隐藏原文')
    }catch(err){this.previewText='预览失败，已隐藏原文';this.notifyUser(this.previewText)}
  }
  private rules():Policy[]{return select(this.mode,this.bank)}
  private clearResult():void{
    this.status='请选择样本集';this.progress=0;this.saved=''
    this.metrics='';this.perClass='';this.wall='';this.expand=false;this.rows=[];this.ready=false
  }
  private switchMode(next:number):void{
    if(this.mode===next)return
    this.mode=next;this.bank=false;this.commonOnly=false
    this.clearResult()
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
      const engine=new Engine(this.rules(),this.mode!==0&&this.strict)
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
            this.rows.push(summary.recordGate(g,hits,nowMs()-t,this.mode,this.mode!==0&&this.strict))
          }else{
          const d=JSON.parse(lines[j]) as Sample
          const t=nowMs()
          const hits=engine.scan(d.text)
          const elapsed=nowMs()-t
          this.rows.push(summary.record(d,hits,elapsed,source,this.mode,this.mode!==0&&this.strict))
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
  nav(text:string,id:number){
    Button(text).fontSize(14).height(38).layoutWeight(1)
      .backgroundColor(this.page===id?'#0B645B':'#E2ECEE').fontColor(this.page===id?'#FFFFFF':'#19465A')
      .enabled(!this.busy&&!this.loading).onClick(()=>{this.page=id})
  }
  @Builder
  sample(n:number){
    Button(scenes[n].name).fontSize(13).height(34).layoutWeight(1).backgroundColor('#E7F3F1').fontColor('#145A56')
      .enabled(!this.loading).onClick(()=>{this.loadExample(n)})
  }
  @Builder
  hint(s:string){
    Text(s).width('100%').fontSize(13).fontColor('#4A6175').lineHeight(20)
  }
  @Builder
  filterControl(){
    Row(){
      Text('严格过滤').fontSize(15).layoutWeight(1)
      Toggle({type:ToggleType.Switch,isOn:this.strict}).enabled(!this.busy&&!this.loading)
        .onChange((v:boolean)=>{this.setStrict(v)})
    }.width('100%')
  }
  @Builder
  singlePanel(){
    Column({space:10}){
      Row(){
        Text('中英文自动检测').fontSize(18).fontWeight(FontWeight.Bold).layoutWeight(1)
        Text('清空').fontSize(14).fontColor('#0B645B').padding(6).enabled(!this.loading).onClick(()=>{this.edited('')})
      }.width('100%')
      this.hint(this.source)
      TextArea({text:this.input,placeholder:'输入一段虚构消息，或选择下方示例'}).height(118).fontSize(16).maxLength(2000).enabled(!this.loading)
        .onChange((v:string)=>{this.edited(v)})
      Row({space:8}){
        Button('检测').fontSize(16).layoutWeight(1).backgroundColor('#0B645B').enabled(!this.loading)
          .onClick(()=>{this.probe()})
        Button(this.previewText.length?'收起预览':'预览打码').fontSize(15).layoutWeight(1).backgroundColor('#245876').enabled(!this.loading)
          .onClick(()=>{this.showMask()})
      }.width('100%')
      Column({space:5}){
        Text(this.summaryText).fontSize(14).fontColor('#18485A').width('100%').lineHeight(21)
        if(this.hitText.length>0){
          Text(this.hitText).fontSize(15).fontColor('#075D51').fontWeight(FontWeight.Medium).width('100%').lineHeight(23)
        }
        if(this.previewText.length>0){
          Divider().color('#C7DCD9')
          Text('打码预览').fontSize(13).fontColor('#376265').width('100%')
          Text(this.previewText).width('100%').fontSize(16).lineHeight(24).fontColor('#113A4A')
        }
      }.padding(12).width('100%').backgroundColor('#EBF6F4').borderRadius(12)
      this.filterControl()
      this.hint(this.strict?'已加号码校验、金额单位和部分否定词过滤，可能漏报。':'按关键词、正则和 50 字节窗口匹配，可能误报。')
      this.hint('输入框保留原文。仅用虚构内容，预览可能显示漏检片段。')
    }.width('100%').padding(16).borderRadius(18).backgroundColor(Color.White)
    Column({space:9}){
      Text('试一条消息').fontSize(17).fontWeight(FontWeight.Bold).width('100%')
      Row({space:5}){this.sample(0);this.sample(1);this.sample(2)}.width('100%')
      Row({space:5}){this.sample(3);this.sample(4);this.sample(6)}.width('100%')
      if(this.more){
        Row({space:5}){this.sample(5);this.sample(7);this.sample(8)}.width('100%')
        Row({space:5}){this.sample(9);this.sample(10);this.sample(11)}.width('100%')
      }
      Row({space:5}){
        Button(this.more?'收起':'更多情景').layoutWeight(1).fontSize(13).backgroundColor('#EFF3F6').fontColor('#164B66')
          .onClick(()=>{this.more=!this.more})
        Button(this.loading?'载入中…':'下一条数据集原文').layoutWeight(2).fontSize(13).backgroundColor('#EFF3F6').fontColor('#164B66')
          .enabled(!this.loading).onClick(()=>{this.loadChat()})
      }.width('100%')
    }.width('100%').padding(16).borderRadius(18).backgroundColor(Color.White)
  }
  @Builder
  groupButton(i:number){
    Button(groupNames[i]+' · '+category(i).length).fontSize(14).height(36).layoutWeight(1)
      .backgroundColor(this.section===i?'#225470':'#EAF1F4').fontColor(this.section===i?'#FFFFFF':'#183D53')
      .onClick(()=>{this.section=i;this.expanded=''})
  }
  @Builder
  rulePanel(){
    Column({space:12}){
      Text('检测哪些信息').width('100%').fontSize(18).fontWeight(FontWeight.Bold)
      this.hint('全部规则由本项目编写。中文覆盖 26 类，其中金融、医疗健康、账号凭证共 19 类也支持英文。单条检测同时执行两种语言的规则。')
      Row({space:6}){this.groupButton(0);this.groupButton(1)}.width('100%')
      Row({space:6}){this.groupButton(2);this.groupButton(3)}.width('100%')
      this.hint('点分类只切换查看范围。点具体项目可展开关键词和匹配条件。')
      ForEach(category(this.section),(k:string)=>{
        Column({space:6}){
          Row(){
            Text(caption(k)).fontSize(15).fontColor('#1B4055').layoutWeight(1)
            Text(this.expanded===k?'收起':'查看').fontColor('#006358').fontSize(14)
          }.width('100%').padding({top:9,bottom:9}).onClick(()=>{this.expanded=this.expanded===k?'':k})
          if(this.expanded===k){
            Text(describe(k)).width('100%').fontSize(13).fontColor('#274452').lineHeight(21).wordBreak(WordBreak.BREAK_ALL)
          }
          Divider().color('#DBE6E8')
        }.width('100%')
      },(k:string)=>k)
      this.hint('门锁密码归入账号凭证的密码项。病名属于医疗健康的疾病／医疗状况项。组合规则先找关键词，再在前后各 50 个 UTF-8 字节内匹配。')
    }.width('100%').padding(16).borderRadius(18).backgroundColor(Color.White)
  }
  @Builder
  tab(captionText:string,n:number){
    Button(captionText).fontSize(13).height(36).layoutWeight(1)
      .backgroundColor(this.mode===n?'#225470':'#EAF1F4').fontColor(this.mode===n?'#FFFFFF':'#183D53')
      .enabled(!this.busy).onClick(()=>{this.switchMode(n)})
  }
  @Builder
  batch(captionText:string,g:string,valid:boolean){
    Button(captionText).layoutWeight(1).fontSize(14).height(38).backgroundColor('#0B645B')
      .enabled(!this.busy&&valid).onClick(()=>{this.run(g)})
  }
  @Builder
  benchPanel(){
    Column({space:11}){
      Text('批量评测').width('100%').fontSize(18).fontWeight(FontWeight.Bold)
      this.hint('仅在评测时分开运行各语种，以便比较速度和误报。切换设置前请先导出。')
      Row({space:6}){this.tab('中英同时',3);this.tab('只测中文',1);this.tab('只测英文',2)}.width('100%')
      Row(){
        Text('与旧版八类正则对照').layoutWeight(1).fontSize(15)
        Toggle({type:ToggleType.Switch,isOn:this.mode===0}).enabled(!this.busy)
          .onChange((v:boolean)=>{if(v!==(this.mode===0)){this.switchMode(v?0:3)}})
      }.width('100%')
      if(this.mode===0){
        this.hint('仅运行早期工程为中文数据集编写的八类正则，供复现旧结果。姓名、车牌只在该对照组内。')
      }else{
        this.filterControl()
      }
      Row(){
        Text('仅测银行卡').layoutWeight(1).fontSize(15)
        Toggle({type:ToggleType.Switch,isOn:this.bank}).enabled(!this.busy)
          .onChange((v:boolean)=>{if(v!==this.bank){this.bank=v;this.commonOnly=false;this.clearResult()}})
      }.width('100%')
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
      if(this.mode!==0){
      this.hint('自检含人工正反例，用于验证功能，不能代表真实效果。')
      Row({space:8}){
        this.batch('中文自检 52','zh',this.mode!==2&&this.mode!==0)
        this.batch('英文自检 38','en',this.mode===2||this.mode===3)
      }.width('100%')
      }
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
  build(){
    Column({space:10}){
      Row(){
        Text('敏感文本检测').fontWeight(FontWeight.Bold).fontSize(21).fontColor('#17384C').layoutWeight(1)
        Text('本地模拟  ·  1.2').fontSize(13).fontColor('#375C66')
      }.width('100%').padding({left:6,right:6})
      Row({space:6}){
        this.nav('单条检测',0)
        this.nav('识别规则',1)
        this.nav('批量评测',2)
      }.width('100%')
      Scroll(){
        Column({space:12}){
          if(this.page===0){this.singlePanel()}
          else if(this.page===1){this.rulePanel()}
          else{this.benchPanel()}
        }.width('100%').constraintSize({maxWidth:720}).padding({bottom:40})
      }.layoutWeight(1).width('100%').align(Alignment.Top)
    }.width('100%').height('100%').backgroundColor('#EFF4F7').padding({left:12,right:12,top:38})
  }
}
