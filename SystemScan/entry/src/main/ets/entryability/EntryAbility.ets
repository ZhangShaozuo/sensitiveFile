import { UIAbility } from '@kit.AbilityKit'
import { window } from '@kit.ArkUI'
export default class EntryAbility extends UIAbility {
  onWindowStageCreate(stage: window.WindowStage): void {
    try { stage.loadContent('pages/Index').catch(()=>{console.error('Page load failed')}) }
    catch (err) { console.error('Stage initialization failed') }
  }
}
