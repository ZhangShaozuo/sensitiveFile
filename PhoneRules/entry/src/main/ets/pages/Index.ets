import { common } from '@kit.AbilityKit'
import { systemDateTime } from '@kit.BasicServicesKit'
import { util } from '@kit.ArkTS'
import { fileIo as fs, picker } from '@kit.CoreFileKit'
import { Policy, Sample, benchmarkLabels, zh, english, ids, select, title } from './Rules'
import { Engine, Span as MatchSpan, mask, bytes } from './Engine'
import { Summary, GateRow } from './Bench'
import { scenes, groupNames, category, filterNotes, caption, describe, counts } from './Scenes'

function nowMs():number{
  try{return systemDateTime.getUptime(systemDateTime.TimeType.STARTUP,true)/1000000}
  catch(err){return Date.now()}
}
function pause():Promise<void>{
  return new Promise<void>((resolve:()=>void)=>{setTimeout(()=>resolve(),12)})
}
function groupName(group:string):string{
  if(group==='gate')return 'Privacy Gate Gold'
  if(group==='all')return 'PII Bench ZH · 全量'
  if(group==='smoke')return 'PII Bench ZH · 抽样'
  if(group==='chat')return 'PII Bench ZH · 聊天'
  if(group==='formal')return 'PII Bench ZH · 正式'
  return group==='en'?'英文自检':'中文自检'
}
@Entry
@Component
struct Index {
  @State private page:number=0
  @State private section:number=0
  @State private expanded:string=''
  @State private kind:number=0
  @State private demo:number=0
  @State private input:string=''
  @State private indexText:string='1'
  @State private loadedIndex:number=0
  @State private sampleId:string=''
  @State private indexError:string=''
  @State private filterHelp:boolean=false
  @State private summaryText:string=''
  private draft:string=''
  private cacheLines:string[]=[]
  private cacheFile:string=''
  @State private hitText:string=''
  @State private previewText:string=''
  @State private detected:boolean=false
  @State private strict:boolean=true
  @State private loading:boolean=false
  private matches:MatchSpan[]=[]
  private scanNumber:number=0
  @State private mode:number=3
  @State private bank:boolean=false
  @State private busy:boolean=false
  @State private running:boolean=false
  @State private status:string=''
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
  aboutToAppear():void{
    if(this.kind===0&&this.loadedIndex===0&&!this.loading)this.loadIndex('1')
  }
  private edited(v:string):void{
    if(v===this.input||this.loading)return
    this.input=v
    this.draft=v
    this.kind=2
    this.invalidate('')
  }
  private loadExample(n:number):void{
    if(this.loading)return
    this.kind=1
    this.demo=n
    this.input=scenes[n].body
    this.invalidate('')
  }
  private chooseSource(k:number):void{
    if(k===this.kind||this.loading)return
    this.kind=k
    this.invalidate('')
    if(k===0){
      this.loadIndex(String(this.loadedIndex||1))
    }else if(k===1){
      this.loadExample(this.demo)
    }else{
      this.input=this.draft
    }
  }
  private editCopy():void{
    this.draft=this.input
    this.chooseSource(2)
  }
  private indexChanged(v:string):void{
    if(v===this.indexText||this.loading)return
    this.indexText=v
    this.invalidate('')
    this.indexError=''
  }
  private async loadIndex(raw:string):Promise<void>{
    if(this.loading||this.busy)return
    const value=raw.trim()
    this.indexText=value
    const n=Number(value)
    if(!/^[1-9][0-9]{0,3}$/.test(value)||n>8000){
      this.indexError='请输入 1–8000 的整数'
      this.invalidate('')
      return
    }
    this.kind=0
    this.indexError=''
    this.loading=true
    this.invalidate('')
    const formal=n<=5000
    const file=formal?'pii_bench_zh.jsonl':'pii_bench_zh_chat.jsonl'
    const offset=formal?n-1:n-5001
    try{
      if(this.cacheFile!==file){
        const buf=await this.ctx().resourceManager.getRawFileContent(file)
        const lines=util.TextDecoder.create('utf-8').decodeToString(buf).trim().split('\n')
        if(lines.length!==(formal?5000:3000))throw new Error('count')
        this.cacheLines=lines
        this.cacheFile=file
      }
      const item=JSON.parse(this.cacheLines[offset]) as Sample
      if(!item.id||typeof item.text!=='string')throw new Error('row')
      this.loadedIndex=n
      this.sampleId=item.id
      this.input=item.text
    }catch(err){
      this.indexError='读取失败，请重试'
      this.cacheFile=''
      this.cacheLines=[]
      this.loadedIndex=0
      this.sampleId=''
      this.input=''
    }finally{this.loading=false}
  }
  private sampleReady():boolean{
    return this.kind!==0||(!this.loading&&this.loadedIndex>0&&this.indexText===String(this.loadedIndex)&&!this.indexError)
  }
  private setStrict(v:boolean):void{
    if(v===this.strict)return
    this.strict=v
    this.invalidate('')
    this.clearResult()
  }
  private probe():void{
    if(this.loading||this.busy)return
    if(!this.sampleReady()){this.notifyUser('请先载入样本');return}
    if(!this.input.trim()){
      this.invalidate('请输入文本')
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
    if(!this.sampleReady())return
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
    this.status='';this.progress=0;this.saved=''
    this.metrics='';this.perClass='';this.wall='';this.expand=false;this.rows=[];this.ready=false
  }
  private switchMode(next:number):void{
    if(next<1||next>3||this.mode===next)return
    this.mode=next;this.bank=false;this.clearResult()
  }
  private scope(group:string):string[]{
    let supported=benchmarkLabels
    if(group==='zh')supported=ids(zh)
    if(group==='en')supported=ids(english)
    return ids(this.rules()).filter((k:string)=>supported.includes(k))
  }
  private labelList(group:string):string{
    return this.scope(group).map((k:string)=>title(k)).join('、')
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
    const label=gate?'Privacy Gate Gold · 按句':groupName(group)+' · '+scope.length+' 类'
    this.clearResult()
    this.busy=true;this.running=true;this.stopped=false
    this.rows=[gate?'id,source,mode,strict,elapsed_ms,gold_label,pred_any':summary.header()+',sample_index']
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
            const rowIndex=self?'':String((source==='chat'?5000:0)+j+1)
            this.rows.push(summary.record(d,hits,elapsed,source,this.mode,this.strict)+','+rowIndex)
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
    Button(scenes[n].name).fontSize(13).height(33).layoutWeight(1)
      .backgroundColor(this.demo===n?'#0B645B':'#E7F3F1').fontColor(this.demo===n?'#FFFFFF':'#145A56')
      .onClick(()=>{this.loadExample(n)})
  }
  @Builder
  hint(s:string){
    Text(s).width('100%').fontSize(13).fontColor('#4A6175').lineHeight(20)
  }
  @Builder
  sourceTab(label:string,k:number){
    Button(label).height(35).layoutWeight(1).fontSize(14)
      .backgroundColor(this.kind===k?'#245876':'#EAF1F4').fontColor(this.kind===k?'#FFFFFF':'#183D53')
      .enabled(!this.loading).onClick(()=>{this.chooseSource(k)})
  }
  @Builder
  filterControl(){
    Row(){
      Text('严格过滤').fontSize(15).fontWeight(FontWeight.Medium)
      Text(this.filterHelp?'收起':'查看条件').fontSize(13).fontColor('#006358').padding(9).layoutWeight(1)
        .onClick(()=>{this.filterHelp=!this.filterHelp})
      Toggle({type:ToggleType.Switch,isOn:this.strict}).enabled(!this.busy&&!this.loading)
        .onChange((v:boolean)=>{this.setStrict(v)})
    }.width('100%')
    this.hint(this.strict?'命中后再校验号码、金额单位和上下文，减少误报，也可能漏检。':'仅按关键词和正则匹配，不做二次校验。')
    if(this.filterHelp){
      Text(filterNotes).width('100%').fontSize(13).lineHeight(22).fontColor('#254966')
        .padding(12).backgroundColor('#F0F5F8').borderRadius(10)
    }
  }
  @Builder
  lookupPanel(){
    this.hint('wan9yu/pii-bench-zh  ·  正式 1–5000 / 聊天 5001–8000')
    Row({space:6}){
      TextInput({text:this.indexText,placeholder:'1–8000'}).type(InputType.Number).fontSize(16).layoutWeight(1).height(40)
        .enabled(!this.loading).onChange((v:string)=>{this.indexChanged(v)})
        .onSubmit(()=>{this.loadIndex(this.indexText)})
      Button('查看').fontSize(14).height(38).backgroundColor('#245876').enabled(!this.loading)
        .onClick(()=>{this.loadIndex(this.indexText)})
      Button('上一条').fontSize(13).height(38).backgroundColor('#E7F3F1').fontColor('#145A56')
        .enabled(this.sampleReady()&&this.loadedIndex>1).onClick(()=>{this.loadIndex(String(this.loadedIndex-1))})
      Button('下一条').fontSize(13).height(38).backgroundColor('#E7F3F1').fontColor('#145A56')
        .enabled(this.sampleReady()&&this.loadedIndex<8000).onClick(()=>{this.loadIndex(String(this.loadedIndex+1))})
    }.width('100%')
    if(this.indexError.length>0){
      Text(this.indexError).fontSize(14).fontColor('#9F351C').width('100%')
    }else if(this.loading){
      this.hint('读取中…')
    }else if(this.sampleReady()){
      this.hint('#'+this.loadedIndex+'  ·  '+(this.loadedIndex<=5000?'正式':'聊天')+'  ·  '+this.sampleId)
    }else{
      this.hint('输入编号后点「查看」')
    }
  }
  @Builder
  singlePanel(){
    Column({space:10}){
      Row({space:5}){
        this.sourceTab('数据集原文',0)
        this.sourceTab('自编示例',1)
        this.sourceTab('手动输入',2)
      }.width('100%')
      if(this.kind===0){
        this.lookupPanel()
      }else if(this.kind===1){
        Row({space:5}){this.sample(0);this.sample(1);this.sample(2)}.width('100%')
        Row({space:5}){this.sample(3);this.sample(4);this.sample(5)}.width('100%')
        Row({space:5}){this.sample(6);this.sample(7);this.sample(8)}.width('100%')
        Row({space:5}){this.sample(9);this.sample(10);this.sample(11)}.width('100%')
      }
      if(this.kind===2){
        TextArea({text:this.input,placeholder:'输入待测文本'}).height(118).fontSize(16).maxLength(2000)
          .onChange((v:string)=>{this.edited(v)})
        Text('清空').width('100%').textAlign(TextAlign.End).fontSize(14).fontColor('#0B645B')
          .onClick(()=>{this.edited('')})
      }else if(this.sampleReady()){
        Text(this.input).fontSize(16).lineHeight(25).width('100%').padding(12).backgroundColor('#F0F5F8').borderRadius(10)
        Text('编辑副本').width('100%').textAlign(TextAlign.End).fontSize(14).fontColor('#0B645B')
          .onClick(()=>{this.editCopy()})
      }
      Row({space:8}){
        Button('检测').fontSize(16).layoutWeight(1).backgroundColor('#0B645B').enabled(this.sampleReady())
          .onClick(()=>{this.probe()})
        Button(this.previewText.length?'收起预览':'预览打码').fontSize(15).layoutWeight(1).backgroundColor('#245876').enabled(this.sampleReady())
          .onClick(()=>{this.showMask()})
      }.width('100%')
      if(this.summaryText.length>0){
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
      }
      this.filterControl()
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
      this.hint('中文 26 类 · 英文 19 类')
      Row({space:6}){this.groupButton(0);this.groupButton(1)}.width('100%')
      Row({space:6}){this.groupButton(2);this.groupButton(3)}.width('100%')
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
      this.hint('组合规则在关键词前后各 50 字节内匹配。')
    }.width('100%').padding(16).borderRadius(18).backgroundColor(Color.White)
  }
  @Builder
  tab(captionText:string,n:number){
    Button(captionText).fontSize(13).height(36).layoutWeight(1)
      .backgroundColor(this.mode===n?'#225470':'#EAF1F4').fontColor(this.mode===n?'#FFFFFF':'#183D53')
      .enabled(!this.busy).onClick(()=>{this.switchMode(n)})
  }
  @Builder
  batch(captionText:string,g:string){
    Button(captionText).layoutWeight(1).fontSize(14).height(38).backgroundColor('#0B645B')
      .enabled(!this.busy).onClick(()=>{this.run(g)})
  }
  @Builder
  benchPanel(){
    Column({space:10}){
      Text('规则范围').width('100%').fontSize(17).fontWeight(FontWeight.Bold)
      Row({space:6}){this.tab('中英文',3);this.tab('中文',1);this.tab('英文',2)}.width('100%')
      this.filterControl()
      Row(){
        Text('仅测银行卡').layoutWeight(1).fontSize(15)
        Toggle({type:ToggleType.Switch,isOn:this.bank}).enabled(!this.busy)
          .onChange((v:boolean)=>{if(v!==this.bank){this.bank=v;this.clearResult()}})
      }.width('100%')
    }.width('100%').padding(16).borderRadius(18).backgroundColor(Color.White)
    Column({space:11}){
      if(this.mode!==2){
        Text('wan9yu/pii-bench-zh').width('100%').fontSize(17).fontWeight(FontWeight.Bold)
        this.hint('中文公开集 · 计分项为'+this.labelList('all'))
        Row({space:8}){this.batch('全量 8,000','all');this.batch('各前 20 条','smoke')}.width('100%')
        Row({space:8}){this.batch('正式 5,000','formal');this.batch('聊天 3,000','chat')}.width('100%')
        Divider().color('#DBE6E8')
      }
      if(this.mode!==1&&!this.bank){
        Text('Privacy Gate Gold').width('100%').fontSize(17).fontWeight(FontWeight.Bold)
        this.hint('英文公开集 · 95 条非敏感，111 条敏感')
        Row(){this.batch('整句评测 206','gate')}.width('100%')
        Divider().color('#DBE6E8')
      }
      Text('功能自检 · 项目自编').width('100%').fontSize(17).fontWeight(FontWeight.Bold)
      Row({space:8}){
        if(this.mode!==2){this.batch('中文 52','zh')}
        if(this.mode!==1){this.batch('英文 38','en')}
      }.width('100%')
      if(this.status.length>0){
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
        if(this.expand){this.hint('误报率 = 误报负例数 / 负例总数')}
      }
    }.width('100%').padding(16).borderRadius(18).backgroundColor(Color.White)
  }
  build(){
    Column({space:10}){
      Row(){
        Text('敏感文本检测').fontWeight(FontWeight.Bold).fontSize(21).fontColor('#17384C').layoutWeight(1)
        Text('本地模拟  ·  1.3').fontSize(13).fontColor('#375C66')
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
