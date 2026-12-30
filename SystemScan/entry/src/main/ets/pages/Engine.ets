import { common, bundleManager, abilityAccessCtrl } from '@kit.AbilityKit'
import { osAccount } from '@kit.BasicServicesKit'
import { fileIo as fs } from '@kit.CoreFileKit'
import { identifySensitiveContent } from '@kit.DataProtectionKit'
import { Hit, Policy } from './Bench'
export const engine:string='system_scanFile'
export const title:string='系统文件扫描'
export const detail:string='scanFile · API 21 · 仅限已获授权的鸿蒙 PC'
export class Engine {
  private dir:string=''
  private physical:string=''
  private serial:number=0
  async init(ctx:common.UIAbilityContext):Promise<string>{
    try {
      const info=bundleManager.getBundleInfoForSelfSync(bundleManager.BundleFlag.GET_BUNDLE_INFO_WITH_APPLICATION)
      const granted=abilityAccessCtrl.createAtManager().checkAccessTokenSync(info.appInfo.accessTokenId,'ohos.permission.ENTERPRISE_DATA_IDENTIFY_FILE')===abilityAccessCtrl.GrantStatus.PERMISSION_GRANTED
      const supported=canIUse('SystemCapability.Security.DataLossPrevention')
      const uid=await osAccount.getAccountManager().getOsAccountLocalId()
      const base='/data/storage/el2/base/'
      if(!ctx.cacheDir.startsWith(base)) throw new Error('缓存目录不属于标准 EL2 沙箱，已停止')
      this.dir=ctx.cacheDir
      this.physical='/data/app/el2/'+uid+'/base/'+info.name+'/'+ctx.cacheDir.slice(base.length)
      return 'DLP 能力 '+(supported?'有':'无')+'  ·  权限 '+(granted?'已授予':'未授予')+'\n'+this.physical
    } catch(err) {throw err as Error}
  }
  async scan(text:string,rules:Policy[]):Promise<Hit[]>{
    const suffix='/bench_'+Date.now()+'_'+(this.serial++)+'.txt'
    const path=this.dir+suffix
    try{
      const f=fs.openSync(path,fs.OpenMode.CREATE|fs.OpenMode.WRITE_ONLY|fs.OpenMode.TRUNC)
      try{
        try { fs.writeSync(f.fd,text) } finally { fs.closeSync(f) }
        return await this.existing(this.physical+suffix,rules)
      } finally {fs.unlinkSync(path)}
    }catch(err){throw err as Error}
  }
  async existing(path:string,rules:Policy[]):Promise<Hit[]>{
    if(!path.startsWith('/')||!path.toLowerCase().endsWith('.txt')) throw new Error('请输入 TXT 文件的绝对物理路径')
    try{
      const list:identifySensitiveContent.Policy[]=[]
      for (const p of rules){
        list.push({sensitiveLabel:p.sensitiveLabel,keywords:p.keywords,regex:p.regex})
      }
      const result=await identifySensitiveContent.scanFile(path,list)
      const hits:Hit[]=[]
      for(const h of result) hits.push({sensitiveLabel:h.sensitiveLabel,matchContent:h.matchContent,matchNumber:h.matchNumber})
      return hits
    }catch(err){throw err as Error}
  }
}
