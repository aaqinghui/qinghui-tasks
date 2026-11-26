import { ChildNavigation } from './QhChildNavigation';
import { qhRole, qhRoleColors } from '../theme/AppearanceTheme';
import { QhRadius, QhSpacing, QhType, QhWeights, qhColors } from '../theme/QinghuiTheme';
import { QhIcon } from './QhIcon';
import { QhIconButton } from './QhPrimitives';

@ComponentV2
export struct ChoiceSheet {
  @Consumer('qhChildNavigation') childNavigation: ChildNavigation = new ChildNavigation();
  private closeLayer: () => void = () => { this.onClose(); };
  aboutToDisappear(): void { this.childNavigation.removeLayer(this.closeLayer); }
  aboutToAppear(): void { this.childNavigation.addLayer(this.closeLayer); }

  @Consumer('qhAppearancePage') appearancePage: string = '';
  @Param page: string = '';
  @Param title: string = '';
  @Param titleFocusId: string = '';
  @Param options: string[] = [];
  @Param selectedIndex: number = -1;
  @Param dark: boolean = false;
  @Event onSelect: (index: number) => void = (index: number) => {};
  @Event onClose: () => void = () => {};

  private scope(): string { return this.page || this.appearancePage; }

  build() {
    Stack({ alignContent: Alignment.Bottom }) {
      Column()
        .width('100%')
        .height('100%')
        .backgroundColor(qhColors(this.dark).scrim)
        .onClick(() => {
          this.onClose();
        })
      Column({ space: qhRole(this.scope(), 'sheet').gap }) {
        Row() {
          Row()
            .width(38)
            .height(4)
            .borderRadius(2)
            .backgroundColor(qhColors(this.dark).line)
          Blank()
          QhIconButton({
            icon: 'close', page: this.scope(),
            dark: this.dark,
            onTap: () => {
              this.onClose();
            }
          })
        }
        .width('100%')
        .height(48)
        .alignItems(VerticalAlign.Center)
        Text(this.title)
          .id(this.titleFocusId)
          .focusable(this.titleFocusId.length > 0)
          .width('100%')
          .fontSize(QhType.titleLargeSize)
          .fontWeight(QhWeights.semibold)
          .fontColor(qhColors(this.dark).ink)
        Scroll() {
          Column() {
            ForEach(this.options, (option: string, index: number) => {
              Row({ space: QhSpacing.xs }) {
                Text(option)
                  .layoutWeight(1)
                  .fontSize(QhType.bodyLargeSize)
                  .fontColor(qhColors(this.dark).ink)
                if (index === this.selectedIndex) {
                  QhIcon({ name: 'check', color: qhRoleColors(this.dark, this.scope(), 'row').primary, iconSize: 18 })
                }
              }
              .width('100%')
              .constraintSize({ minHeight: 52 })
              .padding({ left: QhSpacing.md, right: QhSpacing.md })
              .borderRadius(qhRole(this.scope(), 'row').radius)
              .backgroundColor(index === this.selectedIndex ? qhRoleColors(this.dark, this.scope(), 'row').primarySoft :
                qhColors(this.dark).transparent)
              .focusable(true)
              .onClick(() => {
                this.onSelect(index);
              })
              .accessibilityText(option)
            }, (option: string, index: number) => `${index}-${option}`)
          }
          .width('100%')
        }
        .width('100%')
        .constraintSize({ maxHeight: '60%' })
        .scrollBar(BarState.Auto)
        Row().height(QhSpacing.sm)
      }
      .width('100%')
      .padding({
        left: QhSpacing.lg,
        right: QhSpacing.lg,
        top: QhSpacing.xs,
        bottom: QhSpacing.sm
      })
      .backgroundColor(qhColors(this.dark).surface)
      .borderRadius({ topLeft: qhRole(this.scope(), 'sheet').radius,
      topRight: qhRole(this.scope(), 'sheet').radius })
    }
    .width('100%')
    .height('100%')
  }
}
