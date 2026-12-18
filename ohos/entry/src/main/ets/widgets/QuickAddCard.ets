const quickLocalStorage = new LocalStorage();
const QUICK_ABILITY_NAME = 'EntryAbility';

interface QuickAddAction {
  qh_form_action: string;
  qh_form_source: string;
}

@Entry(quickLocalStorage)
@Component
struct QuickAddCard {
  private openQuickAdd(): void {
    const params: QuickAddAction = {
      qh_form_action: 'quick_add',
      qh_form_source: 'quick_add'
    };
    postCardAction(this, {
      action: 'router',
      abilityName: QUICK_ABILITY_NAME,
      params: params
    });
  }

  build() {
    Column({ space: 6 }) {
      Text('+')
        .width(42)
        .height(42)
        .fontSize(27)
        .textAlign(TextAlign.Center)
        .fontColor($r('app.color.qh_form_on_primary'))
        .backgroundColor($r('app.color.qh_form_primary'))
        .borderRadius(21)
      Text('快速添加')
        .fontSize(14)
        .fontWeight(FontWeight.Bold)
        .fontColor($r('app.color.qh_form_ink'))
      Text('记录一件待办')
        .fontSize(11)
        .fontColor($r('app.color.qh_form_muted'))
    }
    .width('100%')
    .height('100%')
    .justifyContent(FlexAlign.Center)
    .borderRadius(16)
    .backgroundColor($r('app.color.qh_form_surface'))
    .accessibilityText('快速添加任务')
    .onClick(() => {
      this.openQuickAdd();
    })
  }
}
