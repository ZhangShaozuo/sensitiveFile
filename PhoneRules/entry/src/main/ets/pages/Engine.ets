import { common } from '@kit.AbilityKit'
import { Hit, Policy, local } from './Bench'
export const engine:string='ark_regex'
export const title:string='手机规则对照'
export const detail:string='本地正则 · 不调用 scanFile · 无需企业权限'
export class Engine {
  async init(ctx:common.UIAbilityContext):Promise<string> {
    return '使用应用内置规则，应用无联网权限。'
  }
  async existing(path:string,rules:Policy[]):Promise<Hit[]>{
    throw new Error('本地对照版不扫描外部文件')
  }
  async scan(text:string, rules:Policy[]):Promise<Hit[]> {
    return local(text,rules)
  }
}
